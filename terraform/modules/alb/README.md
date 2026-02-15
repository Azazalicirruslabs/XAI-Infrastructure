# Module: ALB

Application Load Balancer with per-service target groups and path-based routing.

## Architecture

```
Internet → ALB:80 → Listener Rules:
  /api/*            → API target group            → ECS api:8000
  /mainflow/*       → Mainflow target group       → ECS mainflow:8000
  /classification/* → Classification target group → ECS classification:8000
  ...
  /* (default)      → Frontend target group       → ECS frontend:3000
```

## Resources Created

- `aws_lb` — ALB in public subnets
- `aws_lb_target_group` — One per service (IP target type for Fargate)
- `aws_lb_listener` — HTTP port 80, default action → frontend
- `aws_lb_listener_rule` — Path-based rules for each backend service

## Usage

```hcl
module "alb" {
  source = "../../modules/alb"

  project_name          = "raia-dev"
  environment           = "dev"
  vpc_id                = module.vpc.vpc_id
  public_subnet_ids     = module.vpc.public_subnet_ids
  alb_security_group_id = module.security_groups.alb_security_group_id
  default_service       = "frontend"

  services = {
    api      = { container_port = 8000, health_check_path = "/api/health",  path_pattern = "/api/*",  priority = 100 }
    frontend = { container_port = 3000, health_check_path = "/api-ui/health", path_pattern = "/*", priority = 999 }
  }
}
```

## Inputs

| Name | Type | Description |
|------|------|-------------|
| `project_name` | string | Project name |
| `environment` | string | Environment |
| `vpc_id` | string | VPC ID |
| `public_subnet_ids` | list(string) | Public subnets |
| `alb_security_group_id` | string | ALB SG ID |
| `default_service` | string | Default service for listener (frontend) |
| `services` | map(object) | Service configs: container_port, health_check_path, path_pattern, priority |

## Outputs

| Name | Description |
|------|-------------|
| `alb_arn` | ALB ARN |
| `alb_dns_name` | ALB DNS name (application URL) |
| `alb_zone_id` | ALB hosted zone ID (for Route 53) |
| `alb_arn_suffix` | ARN suffix (for CloudWatch dimensions) |
| `target_group_arns` | Map of service → target group ARN |
| `http_listener_arn` | HTTP listener ARN |

## Notes

- Target group names are truncated to 32 characters (AWS limit)
- Deletion protection enabled in prod
