#!/bin/bash
# =============================================================================
# RAIA Infrastructure — Destroy Script
# Destroys all Terraform layers in REVERSE order for a given environment.
# Usage: ./scripts/destroy.sh <environment> [layer]
# Examples:
#   ./scripts/destroy.sh dev          # Destroy all layers (reverse order)
#   ./scripts/destroy.sh dev 04       # Destroy only Layer 04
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

log() { echo -e "${GREEN}[DESTROY]${NC} $1"; }
warn() { echo -e "${YELLOW}[WARN]${NC} $1"; }
error() { echo -e "${RED}[ERROR]${NC} $1"; exit 1; }

# Validate environment
if [[ ! -d "$ENVS_DIR" ]]; then
  error "Environment '$ENV' not found. Expected directory: $ENVS_DIR"
fi

# REVERSE order for destroy (dependencies last)
ORDERED_LAYERS=("05-monitoring" "04-compute" "03-ecr" "02-data" "01-foundation" "00-bootstrap")

destroy_layer() {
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
  log "Destroying Layer: $layer ($ENV)"
  log "=========================================="

  cd "$layer_dir"

  log "Running terraform init..."
  terraform init -input=false

  log "Running terraform destroy..."
  terraform destroy -var-file="$tfvars" -auto-approve

  log "Layer $layer destroyed successfully!"
  echo ""
}

# Safety confirmation
if [[ "$LAYER" == "all" ]]; then
  warn "This will DESTROY ALL infrastructure for environment: $ENV"
  warn "Layers will be destroyed in order: ${ORDERED_LAYERS[*]}"
  echo ""
  read -p "Are you sure? Type 'yes' to confirm: " CONFIRM
  if [[ "$CONFIRM" != "yes" ]]; then
    log "Aborted."
    exit 0
  fi

  echo ""
  for layer in "${ORDERED_LAYERS[@]}"; do
    destroy_layer "$layer"
  done
  log "All layers destroyed successfully!"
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

  warn "This will DESTROY Layer $MATCHED for environment: $ENV"
  read -p "Are you sure? Type 'yes' to confirm: " CONFIRM
  if [[ "$CONFIRM" != "yes" ]]; then
    log "Aborted."
    exit 0
  fi

  destroy_layer "$MATCHED"
fi
