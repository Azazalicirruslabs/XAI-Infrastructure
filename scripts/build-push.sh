#!/bin/bash
# =============================================================================
# Build and push RAIA Docker images to ECR
#
# Usage:
#   ./scripts/build-push.sh [service|all] [tag]
#
# Examples:
#   ./scripts/build-push.sh all latest          # Build & push all services
#   ./scripts/build-push.sh api v1.0.0          # Build & push only API
#   ./scripts/build-push.sh frontend latest     # Build & push only frontend
# =============================================================================

set -euo pipefail

SERVICE=${1:-all}
TAG=${2:-latest}
REGION=ap-northeast-1

# Colors
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

log() { echo -e "${GREEN}[BUILD]${NC} $1"; }
warn() { echo -e "${YELLOW}[WARN]${NC} $1"; }
err() { echo -e "${RED}[ERROR]${NC} $1"; }

# Paths to your repos — UPDATE THESE if needed
BACKEND_REPO="/c/Users/Cirru/Desktop/XAI-Explainability"
FRONTEND_REPO="/c/Users/Cirru/Desktop/XAI-Frontend"

# Get Account ID
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
ECR_BASE="$ACCOUNT_ID.dkr.ecr.$REGION.amazonaws.com"

# Login to ECR
log "Logging in to ECR..."
aws ecr get-login-password --region $REGION | \
  docker login --username AWS --password-stdin $ECR_BASE

# Backend service name → Dockerfile path mapping
# Note: build context is always the repo root for backend
declare -A BACKEND_SERVICES=(
  ["api"]="services/API/Dockerfile"
  ["mainflow"]="services/mainflow/Dockerfile"
  ["agent-evaluation"]="services/agent_evaluation/Dockerfile"
  ["gateway"]="services/gateway/Dockerfile"
  ["classification"]="services/classification/Dockerfile"
  ["regression"]="services/regression/Dockerfile"
  ["fairness"]="services/fairness/Dockerfile"
  ["data-drift"]="services/data_drift/Dockerfile"
  ["what-if"]="services/what_if/Dockerfile"
)

build_backend() {
  local svc=$1
  local dockerfile=${BACKEND_SERVICES[$svc]}
  local image_name="raia-dev-$svc"
  local full_uri="$ECR_BASE/$image_name:$TAG"

  log "Building $svc → $dockerfile"
  docker build -t $image_name:$TAG \
    -f "$BACKEND_REPO/$dockerfile" \
    "$BACKEND_REPO"

  log "Pushing $svc → $full_uri"
  docker tag $image_name:$TAG $full_uri
  docker push $full_uri
  log "$svc ✅ done"
  echo ""
}

build_frontend() {
  local image_name="raia-dev-frontend"
  local full_uri="$ECR_BASE/$image_name:$TAG"

  # Get ALB URL for NEXT_PUBLIC_BASE_URL
  local ALB_URL=""
  if [ -d "$BACKEND_REPO/../XAI-Infrastructure/terraform/layers/04-compute" ]; then
    cd "$BACKEND_REPO/../XAI-Infrastructure/terraform/layers/04-compute"
    ALB_URL=$(terraform output -raw alb_dns_name 2>/dev/null || echo "")
    cd - > /dev/null
  fi

  if [ -z "$ALB_URL" ]; then
    warn "Could not get ALB URL. Set NEXT_PUBLIC_BASE_URL manually."
    ALB_URL="http://localhost"
  fi

  log "Building frontend (NEXT_PUBLIC_BASE_URL=http://$ALB_URL)"
  docker build -t $image_name:$TAG \
    --build-arg NEXT_PUBLIC_BASE_URL="http://$ALB_URL" \
    "$FRONTEND_REPO"

  log "Pushing frontend → $full_uri"
  docker tag $image_name:$TAG $full_uri
  docker push $full_uri
  log "frontend ✅ done"
  echo ""
}

force_deploy() {
  local svc=$1
  log "Force-deploying $svc on ECS..."
  aws ecs update-service --cluster raia-dev-cluster \
    --service raia-dev-$svc --force-new-deployment \
    --query 'service.serviceName' --output text > /dev/null 2>&1 || true
}

# Main
echo "======================================"
echo " RAIA Build & Push — Tag: $TAG"
echo "======================================"
echo ""

if [ "$SERVICE" = "all" ]; then
  # Build all backend services
  for svc in "${!BACKEND_SERVICES[@]}"; do
    build_backend "$svc"
  done

  # Build frontend
  build_frontend

  # Force deploy all
  log "Force-deploying all services on ECS..."
  for svc in "${!BACKEND_SERVICES[@]}"; do
    force_deploy "$svc"
  done
  force_deploy "frontend"

elif [ "$SERVICE" = "frontend" ]; then
  build_frontend
  force_deploy "frontend"

elif [[ -v BACKEND_SERVICES[$SERVICE] ]]; then
  build_backend "$SERVICE"
  force_deploy "$SERVICE"

else
  err "Unknown service: $SERVICE"
  echo "Available: all, frontend, api, mainflow, agent-evaluation, gateway, classification, regression, fairness, data-drift, what-if"
  exit 1
fi

log "🎉 All done! Services will update in ~2-3 minutes."
