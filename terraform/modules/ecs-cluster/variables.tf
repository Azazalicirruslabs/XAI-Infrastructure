variable "project_name" {
  description = "Project name"
  type        = string
}

variable "enable_container_insights" {
  description = "Enable Container Insights"
  type        = bool
  default     = true
}

variable "use_spot" {
  description = "Use Fargate Spot as default capacity provider"
  type        = bool
  default     = false
}

variable "log_retention_days" {
  description = "ECS Exec log retention in days"
  type        = number
  default     = 14
}
