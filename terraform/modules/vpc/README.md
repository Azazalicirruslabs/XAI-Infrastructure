# Module: VPC

Creates a VPC with public and private subnets, Internet Gateway, and route tables. **No NAT Gateway** — VPC endpoints handle AWS service access from private subnets.

## Resources Created

- `aws_vpc` — Main VPC with DNS support and DNS hostnames enabled
- `aws_internet_gateway` — For public subnet internet access
- `aws_subnet` (public) — One per AZ, `map_public_ip_on_launch = true`
- `aws_subnet` (private) — One per AZ, for ECS tasks and RDS
- `aws_route_table` (public) — Routes `0.0.0.0/0` to IGW
- `aws_route_table` (private) — No internet route
- `aws_flow_log` — Optional VPC flow logs to CloudWatch

## Usage

```hcl
module "vpc" {
  source = "../../modules/vpc"

  project_name         = "raia-dev"
  vpc_cidr             = "196.0.0.0/16"
  availability_zones   = ["ap-northeast-1a", "ap-northeast-1c"]
  public_subnet_cidrs  = ["196.0.1.0/24", "196.0.2.0/24"]
  private_subnet_cidrs = ["196.0.10.0/24", "196.0.11.0/24"]
  enable_flow_logs     = false
}
```

## Inputs

| Name | Type | Default | Description |
|------|------|---------|-------------|
| `project_name` | string | — | Project name for resource naming |
| `vpc_cidr` | string | — | VPC CIDR block |
| `availability_zones` | list(string) | — | AZs to use |
| `public_subnet_cidrs` | list(string) | — | Public subnet CIDRs |
| `private_subnet_cidrs` | list(string) | — | Private subnet CIDRs |
| `enable_flow_logs` | bool | `false` | Enable VPC flow logs |
| `flow_logs_retention_days` | number | `14` | Flow log retention |

## Outputs

| Name | Description |
|------|-------------|
| `vpc_id` | VPC ID |
| `vpc_cidr` | VPC CIDR block |
| `public_subnet_ids` | Public subnet IDs |
| `private_subnet_ids` | Private subnet IDs |
| `private_route_table_id` | Private route table ID (for S3 gateway endpoint) |
| `public_route_table_id` | Public route table ID |
