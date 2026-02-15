variable "aws_region" {
  description = "AWS region for the state bucket"
  type        = string
}

variable "project_name" {
  description = "Project name used in tags"
  type        = string
}

variable "environment" {
  description = "Environment name (dev, uat, prod)"
  type        = string
}

variable "state_bucket_name" {
  description = "Name of the S3 bucket for Terraform state"
  type        = string
}
