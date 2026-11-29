#!/usr/bin/env bash
# Aurora with MinCapacity=0 auto-pauses. Bedrock calls fail with
# "resuming after being auto-paused" until it wakes. This waits until it answers.
set -euo pipefail

REGION="${AWS_REGION:-us-east-1}"
CLUSTER="${CLUSTER:-rds-assistant-kb}"
SECRET_NAME="${SECRET_NAME:-rds-assistant-kb-bedrock-user}"

CLUSTER_ARN=$(aws rds describe-db-clusters --region "$REGION" --db-cluster-identifier "$CLUSTER" \
  --query "DBClusters[0].DBClusterArn" --output text)
SECRET_ARN=$(aws secretsmanager describe-secret --region "$REGION" --secret-id "$SECRET_NAME" \
  --query ARN --output text)

for _ in $(seq 1 18); do
  if aws rds-data execute-statement --region "$REGION" \
       --resource-arn "$CLUSTER_ARN" --secret-arn "$SECRET_ARN" \
       --database postgres --sql "SELECT 1" > /dev/null 2>&1; then
    echo "Aurora is awake."
    exit 0
  fi
  echo "Aurora is resuming, waiting 10s..."
  sleep 10
done

echo "Aurora did not answer in 3 minutes. Run the SELECT 1 command manually to see the error." >&2
exit 1
