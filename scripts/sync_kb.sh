#!/usr/bin/env bash
# Runs an ingestion job (Sync): S3 docs -> chunks -> Titan embeddings -> Aurora.
# Run again whenever you add or change docs in S3.
#
# Usage:  KB_ID=<id> ./scripts/sync_kb.sh
set -euo pipefail

REGION="${AWS_REGION:-us-east-1}"
KB_ID="${KB_ID:?Set KB_ID}"

DS_ID=$(aws bedrock-agent list-data-sources --region "$REGION" --knowledge-base-id "$KB_ID" \
  --query "dataSourceSummaries[0].dataSourceId" --output text)

"$(dirname "$0")/wake_aurora.sh"

JOB_ID=$(aws bedrock-agent start-ingestion-job --region "$REGION" \
  --knowledge-base-id "$KB_ID" --data-source-id "$DS_ID" \
  --query "ingestionJob.ingestionJobId" --output text)
echo "Ingestion job started: $JOB_ID"

while true; do
  STATUS=$(aws bedrock-agent get-ingestion-job --region "$REGION" \
    --knowledge-base-id "$KB_ID" --data-source-id "$DS_ID" --ingestion-job-id "$JOB_ID" \
    --query "ingestionJob.status" --output text)
  echo "Status: $STATUS"
  case "$STATUS" in COMPLETE|FAILED|STOPPED) break ;; esac
  sleep 20
done

aws bedrock-agent get-ingestion-job --region "$REGION" \
  --knowledge-base-id "$KB_ID" --data-source-id "$DS_ID" --ingestion-job-id "$JOB_ID" \
  --query "ingestionJob.{Status:status,Stats:statistics,Failures:failureReasons}" --output json
