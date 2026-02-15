#!/bin/bash
# =============================================================================
# Cleanup old ECS task definition revisions
# Keeps the last N revisions per task definition family, deregisters the rest.
#
# Usage: ./scripts/cleanup-task-revisions.sh [keep_count] [region]
# Examples:
#   ./scripts/cleanup-task-revisions.sh           # Keep 4, default region
#   ./scripts/cleanup-task-revisions.sh 4 ap-northeast-1
# =============================================================================

set -euo pipefail

KEEP=${1:-4}
REGION=${2:-ap-northeast-1}

# Colors
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

log() { echo -e "${GREEN}[CLEANUP]${NC} $1"; }
warn() { echo -e "${YELLOW}[WARN]${NC} $1"; }

log "Region: $REGION | Keeping last $KEEP revisions per family"
echo ""

# Get all task definition families matching our project
FAMILIES=$(aws ecs list-task-definition-families \
  --region "$REGION" \
  --status ACTIVE \
  --family-prefix "raia" \
  --query 'families[]' \
  --output text)

if [[ -z "$FAMILIES" ]]; then
  log "No task definition families found with prefix 'raia'"
  exit 0
fi

TOTAL_DEREGISTERED=0
TOTAL_DELETED=0

for FAMILY in $FAMILIES; do
  # Get all ACTIVE revisions for this family (newest first)
  REVISIONS=$(aws ecs list-task-definitions \
    --region "$REGION" \
    --family-prefix "$FAMILY" \
    --status ACTIVE \
    --sort DESC \
    --query 'taskDefinitionArns[]' \
    --output text)

  # Count revisions
  REV_COUNT=$(echo "$REVISIONS" | wc -w)

  if [[ $REV_COUNT -le $KEEP ]]; then
    log "$FAMILY: $REV_COUNT revisions (within limit of $KEEP, skipping)"
    continue
  fi

  TO_REMOVE=$((REV_COUNT - KEEP))
  log "$FAMILY: $REV_COUNT revisions — removing $TO_REMOVE old ones"

  # Skip the first $KEEP, deregister the rest
  COUNTER=0
  for ARN in $REVISIONS; do
    COUNTER=$((COUNTER + 1))
    if [[ $COUNTER -le $KEEP ]]; then
      continue
    fi

    REV=$(echo "$ARN" | grep -oP ':\K[0-9]+$')
    echo -n "  Deregistering $FAMILY:$REV... "

    # Deregister (marks as INACTIVE)
    aws ecs deregister-task-definition \
      --region "$REGION" \
      --task-definition "$ARN" \
      --query 'taskDefinition.taskDefinitionArn' \
      --output text > /dev/null 2>&1

    echo "done"
    TOTAL_DEREGISTERED=$((TOTAL_DEREGISTERED + 1))
  done

  # Delete the INACTIVE revisions permanently
  INACTIVE_ARNS=$(aws ecs list-task-definitions \
    --region "$REGION" \
    --family-prefix "$FAMILY" \
    --status INACTIVE \
    --query 'taskDefinitionArns[]' \
    --output text 2>/dev/null || true)

  if [[ -n "$INACTIVE_ARNS" ]]; then
    for INACTIVE_ARN in $INACTIVE_ARNS; do
      aws ecs delete-task-definitions \
        --region "$REGION" \
        --task-definitions "$INACTIVE_ARN" > /dev/null 2>&1 || true
      TOTAL_DELETED=$((TOTAL_DELETED + 1))
    done
  fi

  echo ""
done

log "Done! Deregistered: $TOTAL_DEREGISTERED | Deleted: $TOTAL_DELETED"
