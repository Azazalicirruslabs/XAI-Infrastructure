# Module: Monitoring

CloudWatch alarms and SNS notifications for ECS services and ALB.

## Alarms Created

| Alarm | Metric | Threshold | Periods |
|-------|--------|-----------|---------|
| `{project}-{service}-cpu-high` | CPUUtilization | 80% | 2 × 5min |
| `{project}-{service}-memory-high` | MemoryUtilization | 80% | 2 × 5min |
| `{project}-alb-5xx-high` | HTTPCode_Target_5XX_Count | 10 | 1 × 5min |

All alarms trigger to an SNS topic with optional email subscription.

## Usage

```hcl
module "monitoring" {
  source = "../../modules/monitoring"

  project_name   = "raia-dev"
  cluster_name   = module.ecs_cluster.cluster_name
  alb_arn_suffix = module.alb.alb_arn_suffix
  alert_email    = "ops@example.com"
  service_names  = toset(["api", "frontend"])
}
```

## Inputs

| Name | Type | Default | Description |
|------|------|---------|-------------|
| `project_name` | string | — | Project name |
| `cluster_name` | string | — | ECS cluster name |
| `alb_arn_suffix` | string | — | ALB ARN suffix |
| `alert_email` | string | `""` | Email for notifications |
| `service_names` | set(string) | — | Services to monitor |
| `cpu_threshold` | number | `80` | CPU alarm threshold (%) |
| `memory_threshold` | number | `80` | Memory alarm threshold (%) |
| `alb_5xx_threshold` | number | `10` | 5xx error count threshold |

## Outputs

| Name | Description |
|------|-------------|
| `sns_topic_arn` | SNS topic ARN |
