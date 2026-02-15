# Module: ECS Cluster

Creates an ECS cluster with Fargate and Fargate Spot capacity providers.

## Features

- Container Insights (configurable)
- ECS Exec support with CloudWatch logging
- Fargate + Fargate Spot capacity providers
- Default strategy configurable (Spot for dev cost savings)

## Usage

```hcl
module "ecs_cluster" {
  source = "../../modules/ecs-cluster"

  project_name              = "raia-dev"
  enable_container_insights = true
  use_spot                  = true  # Fargate Spot for dev
}
```

## Inputs

| Name | Type | Default | Description |
|------|------|---------|-------------|
| `project_name` | string | — | Project name |
| `enable_container_insights` | bool | `true` | Container Insights |
| `use_spot` | bool | `false` | Use Fargate Spot as default |
| `log_retention_days` | number | `14` | ECS Exec log retention |

## Outputs

| Name | Description |
|------|-------------|
| `cluster_id` | ECS cluster ID |
| `cluster_arn` | ECS cluster ARN |
| `cluster_name` | ECS cluster name |
