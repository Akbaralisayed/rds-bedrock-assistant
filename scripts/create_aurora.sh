#!/usr/bin/env bash
# Creates a small Aurora PostgreSQL Serverless v2 cluster (0-2 ACU, auto-pause)
# with the RDS Data API enabled. Not publicly accessible.
#
# Usage:
#   ENGINE_VERSION=<version> ./scripts/create_aurora.sh
# Find a version whose Serverless v2 MinCapacity is 0.0:
#   aws rds describe-db-engine-versions --engine aurora-postgresql \
#     --query "DBEngineVersions[?starts_with(EngineVersion,'16') || starts_with(EngineVersion,'17')].[EngineVersion, ServerlessV2FeaturesSupport.MinCapacity]" \
#     --output table
set -euo pipefail

REGION="${AWS_REGION:-us-east-1}"
CLUSTER="${CLUSTER:-rds-assistant-kb}"
ENGINE_VERSION="${ENGINE_VERSION:?Set ENGINE_VERSION first (see comment at top of script)}"

# Read the master password without echoing it or saving it in shell history
read -r -s -p "Master password for user 'postgres': " MASTER_PW
echo

aws rds create-db-cluster \
  --region "$REGION" \
  --db-cluster-identifier "$CLUSTER" \
  --engine aurora-postgresql \
  --engine-version "$ENGINE_VERSION" \
  --master-username postgres \
  --master-user-password "$MASTER_PW" \
  --serverless-v2-scaling-configuration MinCapacity=0,MaxCapacity=2,SecondsUntilAutoPause=300 \
  --enable-http-endpoint \
  --storage-encrypted \
  --backup-retention-period 1 \
  --tags Key=project,Value=rds-assistant \
  --query "DBCluster.[DBClusterIdentifier,Status]" --output text

unset MASTER_PW

aws rds create-db-instance \
  --region "$REGION" \
  --db-instance-identifier "${CLUSTER}-instance-1" \
  --db-cluster-identifier "$CLUSTER" \
  --engine aurora-postgresql \
  --db-instance-class db.serverless \
  --no-publicly-accessible \
  --tags Key=project,Value=rds-assistant \
  --query "DBInstance.[DBInstanceIdentifier,DBInstanceStatus]" --output text

echo "Waiting for cluster and instance (10-15 min)..."
aws rds wait db-cluster-available  --region "$REGION" --db-cluster-identifier "$CLUSTER"
aws rds wait db-instance-available --region "$REGION" --db-instance-identifier "${CLUSTER}-instance-1"

aws rds describe-db-clusters --region "$REGION" --db-cluster-identifier "$CLUSTER" \
  --query "DBClusters[0].{Status:Status,Engine:EngineVersion,DataAPI:HttpEndpointEnabled,Min:ServerlessV2ScalingConfiguration.MinCapacity,Max:ServerlessV2ScalingConfiguration.MaxCapacity,Encrypted:StorageEncrypted}" \
  --output table

echo "Cluster ready."
