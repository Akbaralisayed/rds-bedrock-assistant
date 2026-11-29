#!/usr/bin/env bash
# Creates: IAM service role -> Bedrock Knowledge Base (Aurora pgvector) -> S3 data source.
# Prerequisites: create_aurora.sh, create_bedrock_user_secret.sh, sql/pgvector_setup.sql done.
#
# Usage:
#   BUCKET=<your-docs-bucket> ./scripts/create_knowledge_base.sh
set -euo pipefail

REGION="${AWS_REGION:-us-east-1}"
CLUSTER="${CLUSTER:-rds-assistant-kb}"
SECRET_NAME="${SECRET_NAME:-rds-assistant-kb-bedrock-user}"
KB_NAME="${KB_NAME:-rds-assistant-kb}"
ROLE_NAME="${ROLE_NAME:-AmazonBedrockExecutionRoleForKB-rds-assistant}"
BUCKET="${BUCKET:?Set BUCKET to your S3 docs bucket name}"

ACCOUNT=$(aws sts get-caller-identity --query Account --output text)
CLUSTER_ARN=$(aws rds describe-db-clusters --region "$REGION" --db-cluster-identifier "$CLUSTER" \
  --query "DBClusters[0].DBClusterArn" --output text)
SECRET_ARN=$(aws secretsmanager describe-secret --region "$REGION" --secret-id "$SECRET_NAME" \
  --query ARN --output text)
EMBED_ARN="arn:aws:bedrock:${REGION}::foundation-model/amazon.titan-embed-text-v2:0"

# Generated JSON files contain ARNs, so keep them in a temp folder and delete on exit
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

# ---------- 1. IAM role ----------
cat > "$TMP/trust.json" <<EOF
{
  "Version": "2012-10-17",
  "Statement": [{
    "Effect": "Allow",
    "Principal": { "Service": "bedrock.amazonaws.com" },
    "Action": "sts:AssumeRole",
    "Condition": {
      "StringEquals": { "aws:SourceAccount": "${ACCOUNT}" },
      "ArnLike": { "aws:SourceArn": "arn:aws:bedrock:${REGION}:${ACCOUNT}:knowledge-base/*" }
    }
  }]
}
EOF

cat > "$TMP/permissions.json" <<EOF
{
  "Version": "2012-10-17",
  "Statement": [
    { "Sid": "TitanEmbeddings", "Effect": "Allow",
      "Action": "bedrock:InvokeModel", "Resource": "${EMBED_ARN}" },
    { "Sid": "ReadDocsBucket", "Effect": "Allow",
      "Action": ["s3:ListBucket", "s3:GetObject"],
      "Resource": ["arn:aws:s3:::${BUCKET}", "arn:aws:s3:::${BUCKET}/*"],
      "Condition": { "StringEquals": { "aws:ResourceAccount": "${ACCOUNT}" } } },
    { "Sid": "AuroraDataApi", "Effect": "Allow",
      "Action": ["rds:DescribeDBClusters", "rds-data:ExecuteStatement", "rds-data:BatchExecuteStatement"],
      "Resource": "${CLUSTER_ARN}" },
    { "Sid": "ReadDbSecret", "Effect": "Allow",
      "Action": "secretsmanager:GetSecretValue", "Resource": "${SECRET_ARN}" }
  ]
}
EOF

if ! aws iam get-role --role-name "$ROLE_NAME" > /dev/null 2>&1; then
  aws iam create-role --role-name "$ROLE_NAME" \
    --assume-role-policy-document "file://$TMP/trust.json" > /dev/null
  echo "Created role $ROLE_NAME"
fi
aws iam put-role-policy --role-name "$ROLE_NAME" --policy-name kb-access \
  --policy-document "file://$TMP/permissions.json"
ROLE_ARN=$(aws iam get-role --role-name "$ROLE_NAME" --query Role.Arn --output text)
echo "Waiting 15s for IAM role propagation..."
sleep 15

# ---------- 2. Knowledge Base ----------
cat > "$TMP/kb-config.json" <<EOF
{
  "type": "VECTOR",
  "vectorKnowledgeBaseConfiguration": {
    "embeddingModelArn": "${EMBED_ARN}",
    "embeddingModelConfiguration": {
      "bedrockEmbeddingModelConfiguration": { "dimensions": 1024, "embeddingDataType": "FLOAT32" }
    }
  }
}
EOF

cat > "$TMP/kb-storage.json" <<EOF
{
  "type": "RDS",
  "rdsConfiguration": {
    "resourceArn": "${CLUSTER_ARN}",
    "credentialsSecretArn": "${SECRET_ARN}",
    "databaseName": "postgres",
    "tableName": "bedrock_integration.bedrock_kb",
    "fieldMapping": {
      "primaryKeyField": "id",
      "vectorField": "embedding",
      "textField": "chunks",
      "metadataField": "metadata",
      "customMetadataField": "custom_metadata"
    }
  }
}
EOF

# Bedrock validates the table on create, so Aurora must be awake
"$(dirname "$0")/wake_aurora.sh"

KB_ID=$(aws bedrock-agent create-knowledge-base --region "$REGION" \
  --name "$KB_NAME" --role-arn "$ROLE_ARN" \
  --knowledge-base-configuration "file://$TMP/kb-config.json" \
  --storage-configuration "file://$TMP/kb-storage.json" \
  --query "knowledgeBase.knowledgeBaseId" --output text)

for _ in $(seq 1 30); do
  STATUS=$(aws bedrock-agent get-knowledge-base --region "$REGION" --knowledge-base-id "$KB_ID" \
    --query "knowledgeBase.status" --output text)
  [ "$STATUS" = "ACTIVE" ] && break
  [ "$STATUS" = "FAILED" ] && { echo "Knowledge Base FAILED"; exit 1; }
  sleep 5
done
echo "Knowledge Base status: $STATUS"

# ---------- 3. S3 data source (fixed-size chunking: 300 tokens, 20% overlap) ----------
DS_ID=$(aws bedrock-agent create-data-source --region "$REGION" \
  --knowledge-base-id "$KB_ID" --name rds-docs-s3 \
  --data-source-configuration "{\"type\":\"S3\",\"s3Configuration\":{\"bucketArn\":\"arn:aws:s3:::${BUCKET}\"}}" \
  --vector-ingestion-configuration '{"chunkingConfiguration":{"chunkingStrategy":"FIXED_SIZE","fixedSizeChunkingConfiguration":{"maxTokens":300,"overlapPercentage":20}}}' \
  --query "dataSource.dataSourceId" --output text)

echo
echo "Done."
echo "  KB_ID = $KB_ID"
echo "  DS_ID = $DS_ID"
echo "Next: export KB_ID=$KB_ID && ./scripts/sync_kb.sh"
