# Module: RDS

PostgreSQL RDS instance in private subnets with auto-generated credentials stored in Secrets Manager.

## Resources Created

- `aws_db_instance` — PostgreSQL 16 with gp3 storage, encrypted
- `aws_db_subnet_group` — Private subnets
- `aws_db_parameter_group` — Logging enabled
- `aws_secretsmanager_secret` + version — DB credentials (username, password, host, port, dbname)
- `random_password` — 32-char master password

## Environment-Aware Defaults

| Setting | Dev | UAT/Prod |
|---------|-----|----------|
| `skip_final_snapshot` | true | false |
| `deletion_protection` | false | true |
| `performance_insights` | disabled | enabled |
| `secret recovery_window` | 0 days | 30 days |

## Usage

```hcl
module "rds" {
  source = "../../modules/rds"

  project_name          = "raia-dev"
  environment           = "dev"
  private_subnet_ids    = module.vpc.private_subnet_ids
  rds_security_group_id = module.security_groups.rds_security_group_id
}
```

## Inputs

| Name | Type | Default | Description |
|------|------|---------|-------------|
| `project_name` | string | — | Project name |
| `environment` | string | — | Environment (dev/uat/prod) |
| `private_subnet_ids` | list(string) | — | Private subnet IDs |
| `rds_security_group_id` | string | — | RDS security group ID |
| `instance_class` | string | `db.t4g.micro` | Instance class |
| `allocated_storage` | number | `20` | Storage in GB |
| `db_name` | string | `raia` | Database name |
| `db_username` | string | `raia_admin` | Master username |
| `multi_az` | bool | `false` | Multi-AZ deployment |

## Outputs

| Name | Description |
|------|-------------|
| `db_instance_endpoint` | RDS endpoint (host:port) |
| `db_instance_address` | RDS hostname |
| `db_credentials_secret_arn` | Secrets Manager ARN |
