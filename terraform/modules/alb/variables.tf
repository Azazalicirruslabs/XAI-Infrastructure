variable "project_name" {
  description = "Project name"
  type        = string
}

variable "environment" {
  description = "Environment (dev, uat, prod)"
  type        = string
}

variable "vpc_id" {
  description = "VPC ID"
  type        = string
}

variable "public_subnet_ids" {
  description = "Public subnet IDs for ALB"
  type        = list(string)
}

variable "alb_security_group_id" {
  description = "Security group ID for ALB"
  type        = string
}

variable "default_service" {
  description = "Service name for the default listener action (usually frontend)"
  type        = string
  default     = "frontend"
}

variable "services" {
  description = "Map of service configurations for target groups and routing"
  type = map(object({
    container_port    = number
    health_check_path = string
    path_pattern      = string
    priority          = number
  }))
}
