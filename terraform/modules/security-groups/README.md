# Module: Security Groups

Creates security groups for ALB, ECS tasks, and RDS. Uses standalone SG rules (AWS provider v6.x best practice, not inline rules).

## Security Groups

| SG | Inbound | Outbound |
|----|---------|----------|
| **ALB** | HTTP (80), HTTPS (443) from internet | All TCP to ECS SG |
| **ECS** | All TCP from ALB SG | All (endpoints, RDS, inter-service) |
| **RDS** | PostgreSQL (5432) from ECS SG | All |

## Usage

```hcl
module "security_groups" {
  source = "../../modules/security-groups"

  project_name = "raia-dev"
  vpc_id       = module.vpc.vpc_id
}
```

## Inputs

| Name | Type | Description |
|------|------|-------------|
| `project_name` | string | Project name |
| `vpc_id` | string | VPC ID |

## Outputs

| Name | Description |
|------|-------------|
| `alb_security_group_id` | ALB SG ID |
| `ecs_security_group_id` | ECS tasks SG ID |
| `rds_security_group_id` | RDS SG ID |
