#!/usr/bin/env bash
# DELETES everything this project created. Data cannot be recovered.
#
# Usage:  KB_ID=<id> BUCKET=<bucket> ./scripts/cleanup.sh
set -euo pipefail

REGION="${AWS_REGION:-us-east-1}"
CLUSTER="${CLUSTER:-rds-assistant-kb}"
SECRET_NAME="${SECRET_NAME:-rds-assistant-kb-bedrock-user}"
ROLE_NAME="${ROLE_NAME:-AmazonBedrockExecutionRoleForKB-rds-assistant}"
KB_ID="${KB_ID:?Set KB_ID}"
BUCKET="${BUCKET:?Set BUCKET}"

echo "This will delete: Knowledge Base $KB_ID, IAM role $ROLE_NAME,"
echo "Aurora cluster $CLUSTER (no final snapshot), secret $SECRET_NAME, bucket $BUCKET."
read -r -p "Type DELETE to continue: " CONFIRM
[ "$CONFIRM" = "DELETE" ] || { echo "Cancelled."; exit 1; }

for DS in $(aws bedrock-agent list-data-sources --region "$REGION" --knowledge-base-id "$KB_ID" \
              --query "dataSourceSummaries[].dataSourceId" --output text); do
  aws bedrock-agent delete-data-source --region "$REGION" --knowledge-base-id "$KB_ID" --data-source-id "$DS"
done
aws bedrock-agent delete-knowledge-base --region "$REGION" --knowledge-base-id "$KB_ID"

aws iam delete-role-policy --role-name "$ROLE_NAME" --policy-name kb-access
aws iam delete-role --role-name "$ROLE_NAME"

aws rds delete-db-instance --region "$REGION" --db-instance-identifier "${CLUSTER}-instance-1" > /dev/null
aws rds wait db-instance-deleted --region "$REGION" --db-instance-identifier "${CLUSTER}-instance-1"
aws rds delete-db-cluster --region "$REGION" --db-cluster-identifier "$CLUSTER" --skip-final-snapshot > /dev/null

aws secretsmanager delete-secret --region "$REGION" --secret-id "$SECRET_NAME" > /dev/null

aws s3 rm "s3://$BUCKET" --recursive
aws s3 rb "s3://$BUCKET"

echo "Cleanup finished. Also delete any extra Query Editor secrets in Secrets Manager."
