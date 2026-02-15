output "alb_dns_name" {
  description = "ALB DNS name — use this to access the application"
  value       = module.alb.alb_dns_name
}

output "alb_arn" {
  description = "ALB ARN"
  value       = module.alb.alb_arn
}

output "alb_arn_suffix" {
  description = "ALB ARN suffix for monitoring"
  value       = module.alb.alb_arn_suffix
}

output "cluster_name" {
  description = "ECS cluster name"
  value       = module.ecs_cluster.cluster_name
}

output "cluster_arn" {
  description = "ECS cluster ARN"
  value       = module.ecs_cluster.cluster_arn
}

output "backend_service_names" {
  description = "Map of backend service names"
  value       = { for k, v in module.backend_services : k => v.service_name }
}

output "frontend_service_name" {
  description = "Frontend ECS service name"
  value       = module.frontend_service.service_name
}
