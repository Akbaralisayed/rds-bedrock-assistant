#!/usr/bin/env bash
# Stores bedrock_user's password in Secrets Manager. Bedrock Knowledge Base only
# accepts a secret ARN (no plain password), so this secret is required.
#
# Generate a password first:  openssl rand -base64 24 | tr -d '/+='
# Use the SAME password in sql/pgvector_setup.sql (CREATE ROLE bedrock_user ...).
set -euo pipefail

REGION="${AWS_REGION:-us-east-1}"
CLUSTER="${CLUSTER:-rds-assistant-kb}"
SECRET_NAME="${SECRET_NAME:-rds-assistant-kb-bedrock-user}"

read -r -s -p "Password for bedrock_user (letters/numbers only): " PW
echo

ENDPOINT=$(aws rds describe-db-clusters --region "$REGION" --db-cluster-identifier "$CLUSTER" \
  --query "DBClusters[0].Endpoint" --output text)

# Pass the secret through stdin so it does not appear in the process list
printf '{"username":"bedrock_user","password":"%s","engine":"postgres","host":"%s","port":5432,"dbClusterIdentifier":"%s"}' \
  "$PW" "$ENDPOINT" "$CLUSTER" |
aws secretsmanager create-secret --region "$REGION" \
  --name "$SECRET_NAME" \
  --description "bedrock_user for RDS assistant Knowledge Base" \
  --secret-string file:///dev/stdin \
  --tags Key=project,Value=rds-assistant \
  --query Name --output text

unset PW
echo "Secret created."
