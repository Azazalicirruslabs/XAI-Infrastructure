#!/bin/bash
# =============================================================================
# RAIA Infrastructure — Deploy Script
# Deploys all Terraform layers in order for a given environment.
# Usage: ./scripts/deploy.sh <environment> [layer]
# Examples:
#   ./scripts/deploy.sh dev          # Deploy all layers
#   ./scripts/deploy.sh dev 01       # Deploy only Layer 01
# =============================================================================

set -euo pipefail

ENV="${1:?Usage: $0 <environment> [layer]}"
LAYER="${2:-all}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(dirname "$SCRIPT_DIR")"
LAYERS_DIR="$ROOT_DIR/terraform/layers"
ENVS_DIR="$ROOT_DIR/terraform/envs/$ENV"

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

log() { echo -e "${GREEN}[DEPLOY]${NC} $1"; }
warn() { echo -e "${YELLOW}[WARN]${NC} $1"; }
error() { echo -e "${RED}[ERROR]${NC} $1"; exit 1; }

# Validate environment
if [[ ! -d "$ENVS_DIR" ]]; then
  error "Environment '$ENV' not found. Expected directory: $ENVS_DIR"
fi

# Ordered list of layers
ORDERED_LAYERS=("00-bootstrap" "01-foundation" "02-data" "03-ecr" "04-compute" "05-monitoring")

deploy_layer() {
  local layer=$1
  local layer_dir="$LAYERS_DIR/$layer"
  local tfvars="$ENVS_DIR/$layer.tfvars"

  if [[ ! -d "$layer_dir" ]]; then
    error "Layer directory not found: $layer_dir"
  fi

  if [[ ! -f "$tfvars" ]]; then
    warn "No tfvars found for $layer, skipping: $tfvars"
    return
  fi

  log "=========================================="
  log "Deploying Layer: $layer ($ENV)"
  log "=========================================="

  cd "$layer_dir"

  log "Running terraform init..."
  terraform init -input=false

  log "Running terraform plan..."
  terraform plan -var-file="$tfvars" -out=tfplan

  log "Running terraform apply..."
  terraform apply -input=false tfplan

  # Cleanup plan file
  rm -f tfplan

  log "Layer $layer deployed successfully!"
  echo ""
}

# Deploy
if [[ "$LAYER" == "all" ]]; then
  log "Deploying ALL layers for environment: $ENV"
  echo ""
  for layer in "${ORDERED_LAYERS[@]}"; do
    deploy_layer "$layer"
  done
  log "All layers deployed successfully!"
else
  # Find matching layer
  MATCHED=""
  for layer in "${ORDERED_LAYERS[@]}"; do
    if [[ "$layer" == *"$LAYER"* ]]; then
      MATCHED="$layer"
      break
    fi
  done

  if [[ -z "$MATCHED" ]]; then
    error "Layer '$LAYER' not found. Available: ${ORDERED_LAYERS[*]}"
  fi

  deploy_layer "$MATCHED"
fi
