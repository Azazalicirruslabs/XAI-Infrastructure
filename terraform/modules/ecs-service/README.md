# Module: ECS Service (Reusable)

The core building block — called once per service. Creates a complete ECS Fargate service with task definition, IAM roles, log group, and health checks.

## Resources Created

- `aws_ecs_service` — ECS service with circuit breaker and rolling deployment
- `aws_ecs_task_definition` — Fargate task with container health check
- `aws_iam_role` (execution) — Pull images, push logs, read secrets
- `aws_iam_role` (task) — Application permissions (S3 access)
- `aws_cloudwatch_log_group` — Per-service log group
- `aws_iam_role_policy` — Secrets Manager and S3 (conditional)

## Features

- **Circuit breaker** with automatic rollback on failed deployments
- **Health checks** via `CMD-SHELL curl` on configurable path
- **Secrets injection** from Secrets Manager (optional)
- **S3 access** policy (optional)
- **Lifecycle ignores** on `desired_count` and `task_definition` (for autoscaling and CI/CD)

## Usage

```hcl
module "api_service" {
  source = "../../modules/ecs-service"

  project_name          = "raia-dev"
  aws_region            = "ap-northeast-1"
  service_name          = "api"
  cluster_arn           = module.ecs_cluster.cluster_arn
  container_image       = "123456789.dkr.ecr.ap-northeast-1.amazonaws.com/raia-dev-api:latest"
  container_port        = 8000
  cpu                   = 256
  memory                = 512
  desired_count         = 1
  health_check_path     = "/api/health"
  private_subnet_ids    = data.terraform_remote_state.foundation.outputs.private_subnet_ids
  ecs_security_group_id = data.terraform_remote_state.foundation.outputs.ecs_security_group_id
  target_group_arn      = module.alb.target_group_arns["api"]
  environment_variables = [{ name = "ENV", value = "dev" }]
  secrets               = [{ name = "DB_PASSWORD", valueFrom = "arn:aws:secretsmanager:..." }]
  secret_arns           = ["arn:aws:secretsmanager:..."]
  s3_bucket_arn         = "arn:aws:s3:::my-bucket"
}
```

## Inputs

| Name | Type | Default | Description |
|------|------|---------|-------------|
| `project_name` | string | — | Project name |
| `aws_region` | string | — | AWS region |
| `service_name` | string | — | Service identifier |
| `cluster_arn` | string | — | ECS cluster ARN |
| `container_image` | string | — | Full ECR image URI |
| `container_port` | number | — | Container port |
| `cpu` | number | `256` | CPU units (256 = 0.25 vCPU) |
| `memory` | number | `512` | Memory in MB |
| `desired_count` | number | `1` | Task count |
| `health_check_path` | string | `/health` | Health check endpoint |
| `private_subnet_ids` | list(string) | — | Private subnets |
| `ecs_security_group_id` | string | — | ECS SG ID |
| `target_group_arn` | string | — | ALB target group ARN |
| `environment_variables` | list(object) | `[]` | Env vars |
| `secrets` | list(object) | `[]` | Secrets Manager refs |
| `secret_arns` | list(string) | `[]` | Secret ARNs for IAM |
| `s3_bucket_arn` | string | `""` | S3 bucket ARN for task |
| `log_retention_days` | number | `30` | Log retention |

## Outputs

| Name | Description |
|------|-------------|
| `service_id` | ECS service ID |
| `service_name` | ECS service name |
| `task_definition_arn` | Task definition ARN |
| `task_execution_role_arn` | Execution role ARN |
| `task_role_arn` | Task role ARN |
| `log_group_name` | CloudWatch log group |
