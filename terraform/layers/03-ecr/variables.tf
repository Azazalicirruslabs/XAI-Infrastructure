variable "aws_region" {
  description = "AWS region"
  type        = string
}

variable "project_name" {
  description = "Project name"
  type        = string
}

variable "environment" {
  description = "Environment"
  type        = string
}

variable "service_names" {
  description = "List of service names for ECR repos"
  type        = list(string)
}

variable "image_retention_count" {
  description = "Number of images to retain"
  type        = number
  default     = 10
}
