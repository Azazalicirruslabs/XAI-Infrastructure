#!/bin/bash
# =============================================================================
# Run database migrations via ECS Fargate one-off task
#
# This script triggers the migration task definition as a standalone ECS task.
# It runs inside the VPC (can reach private RDS), executes Alembic migrations,
# and exits. Logs are streamed to CloudWatch.
#
# Usage:
#   ./scripts/run-migration.sh
# =============================================================================

set -euo pipefail

REGION=ap-northeast-1
CLUSTER=raia-dev-cluster
TASK_FAMILY=raia-dev-migration

# Colors
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

log() { echo -e "${GREEN}[MIGRATE]${NC} $1"; }
warn() { echo -e "${YELLOW}[WARN]${NC} $1"; }
err() { echo -e "${RED}[ERROR]${NC} $1"; }

# Get networking config from foundation layer state
log "Reading network configuration from Terraform state..."
COMPUTE_DIR="$(cd "$(dirname "$0")/../terraform/layers/04-compute" && pwd)"
FOUNDATION_DIR="$(cd "$(dirname "$0")/../terraform/layers/01-foundation" && pwd)"

# Get private subnets and security group
PRIVATE_SUBNETS=$(cd "$FOUNDATION_DIR" && terraform output -json private_subnet_ids 2>/dev/null | tr -d '[]" \n' | sed 's/,/" --subnets "/g')
ECS_SG=$(cd "$FOUNDATION_DIR" && terraform output -raw ecs_security_group_id 2>/dev/null)

if [ -z "$PRIVATE_SUBNETS" ] || [ -z "$ECS_SG" ]; then
  err "Could not read Terraform outputs. Make sure infrastructure is deployed."
  exit 1
fi

# Get the latest migration task definition ARN
TASK_DEF_ARN=$(aws ecs describe-task-definition \
  --task-definition "$TASK_FAMILY" \
  --query 'taskDefinition.taskDefinitionArn' \
  --output text 2>/dev/null)

if [ -z "$TASK_DEF_ARN" ] || [ "$TASK_DEF_ARN" = "None" ]; then
  err "Migration task definition not found. Run 'terraform apply' on layer 04-compute first."
  exit 1
fi

log "Task definition: $TASK_DEF_ARN"
log "Starting migration task..."

# Run the migration as a one-off task
TASK_ARN=$(aws ecs run-task \
  --cluster "$CLUSTER" \
  --task-definition "$TASK_FAMILY" \
  --launch-type FARGATE \
  --network-configuration "awsvpcConfiguration={subnets=[$(cd "$FOUNDATION_DIR" && terraform output -json private_subnet_ids 2>/dev/null | tr -d '[]" \n')],securityGroups=[$ECS_SG],assignPublicIp=DISABLED}" \
  --query 'tasks[0].taskArn' \
  --output text)

if [ -z "$TASK_ARN" ] || [ "$TASK_ARN" = "None" ]; then
  err "Failed to start migration task"
  exit 1
fi

TASK_ID=$(echo "$TASK_ARN" | awk -F'/' '{print $NF}')
log "Migration task started: $TASK_ID"
log "Waiting for task to complete..."

# Wait for the task to stop
aws ecs wait tasks-stopped --cluster "$CLUSTER" --tasks "$TASK_ARN"

# Check the exit code
EXIT_CODE=$(aws ecs describe-tasks \
  --cluster "$CLUSTER" \
  --tasks "$TASK_ARN" \
  --query 'tasks[0].containers[0].exitCode' \
  --output text)

# Get the stop reason
STOP_REASON=$(aws ecs describe-tasks \
  --cluster "$CLUSTER" \
  --tasks "$TASK_ARN" \
  --query 'tasks[0].stoppedReason' \
  --output text)

if [ "$EXIT_CODE" = "0" ]; then
  log "✅ Migration completed successfully!"
else
  err "Migration failed with exit code: $EXIT_CODE"
  err "Stop reason: $STOP_REASON"
  echo ""
  warn "Check logs for details:"
  echo "  aws logs get-log-events \\"
  echo "    --log-group-name /aws/ecs/raia-dev/migration \\"
  echo "    --log-stream-name migration/raia-dev-migration/$TASK_ID \\"
  echo "    --query 'events[*].message' --output text"
  exit 1
fi

# Show recent logs
log "Migration logs:"
echo "---"
aws logs get-log-events \
  --log-group-name "/aws/ecs/raia-dev/migration" \
  --log-stream-name "migration/raia-dev-migration/$TASK_ID" \
  --query 'events[*].message' \
  --output text 2>/dev/null | tail -20 || warn "Could not fetch logs"
echo "---"
