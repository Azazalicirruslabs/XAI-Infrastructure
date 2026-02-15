variable "project_name" {
  description = "Project name used for resource naming"
  type        = string
}

variable "aws_region" {
  description = "AWS region"
  type        = string
}

variable "vpc_id" {
  description = "VPC ID to create endpoints in"
  type        = string
}

variable "vpc_cidr" {
  description = "VPC CIDR block (for endpoint security group)"
  type        = string
}

variable "private_subnet_ids" {
  description = "Private subnet IDs for interface endpoints"
  type        = list(string)
}

variable "private_route_table_id" {
  description = "Private route table ID for S3 gateway endpoint"
  type        = string
}
