# =============================================================================
# Layer 02: Data — RDS PostgreSQL + S3 File Storage
# =============================================================================

terraform {
  required_version = ">= 1.14.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }

  backend "s3" {
    bucket       = "raia-terraform-state-dev-890082436612"
    key          = "layers/02-data/terraform.tfstate"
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
      Layer       = "02-data"
    }
  }
}

# -----------------------------------------------------------------------------
# Read foundation state for VPC/subnet/SG IDs
# -----------------------------------------------------------------------------
data "terraform_remote_state" "foundation" {
  backend = "s3"
  config = {
    bucket = var.state_bucket_name
    key    = "layers/01-foundation/terraform.tfstate"
    region = var.aws_region
  }
}

# -----------------------------------------------------------------------------
# RDS PostgreSQL
# -----------------------------------------------------------------------------
module "rds" {
  source = "../../modules/rds"

  project_name          = var.project_name
  environment           = var.environment
  private_subnet_ids    = data.terraform_remote_state.foundation.outputs.private_subnet_ids
  rds_security_group_id = data.terraform_remote_state.foundation.outputs.rds_security_group_id
  instance_class        = var.rds_instance_class
  allocated_storage     = var.rds_allocated_storage
  max_allocated_storage = var.rds_max_allocated_storage
  db_name               = var.db_name
  db_username           = var.db_username
  multi_az              = var.rds_multi_az
  backup_retention_period = var.rds_backup_retention
}

# -----------------------------------------------------------------------------
# S3 Bucket for file storage (datasets, analysis results)
# -----------------------------------------------------------------------------
resource "aws_s3_bucket" "file_storage" {
  bucket = "${var.project_name}-file-storage"

  tags = {
    Name = "${var.project_name}-file-storage"
  }
}

resource "aws_s3_bucket_versioning" "file_storage" {
  bucket = aws_s3_bucket.file_storage.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "file_storage" {
  bucket = aws_s3_bucket.file_storage.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "aws:kms"
    }
    bucket_key_enabled = true
  }
}

resource "aws_s3_bucket_public_access_block" "file_storage" {
  bucket = aws_s3_bucket.file_storage.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}
