# =============================================================================
# Layer 05: Monitoring — CloudWatch Alarms + SNS
# =============================================================================

terraform {
  required_version = ">= 1.14.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  backend "s3" {
    bucket       = "raia-terraform-state-dev-890082436612"
    key          = "layers/05-monitoring/terraform.tfstate"
    region       = "ap-northeast-1"
    encrypt      = true
    use_lockfile = true
  }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project     = var.project_name
      Environment = var.environment
      ManagedBy   = "terraform"
      Layer       = "05-monitoring"
    }
  }
}

# -----------------------------------------------------------------------------
# Remote State — read compute layer outputs
# -----------------------------------------------------------------------------
data "terraform_remote_state" "compute" {
  backend = "s3"
  config = {
    bucket = var.state_bucket_name
    key    = "layers/04-compute/terraform.tfstate"
    region = var.aws_region
  }
}

# -----------------------------------------------------------------------------
# Monitoring
# -----------------------------------------------------------------------------
module "monitoring" {
  source = "../../modules/monitoring"

  project_name   = var.project_name
  cluster_name   = data.terraform_remote_state.compute.outputs.cluster_name
  alb_arn_suffix = data.terraform_remote_state.compute.outputs.alb_arn_suffix
  alert_email    = var.alert_email

  service_names = toset([
    "api",
    "mainflow",
    "agent-evaluation",
    "gateway",
    "classification",
    "regression",
    "fairness",
    "data-drift",
    "what-if",
    "frontend"
  ])

  cpu_threshold     = var.cpu_threshold
  memory_threshold  = var.memory_threshold
  alb_5xx_threshold = var.alb_5xx_threshold
}
