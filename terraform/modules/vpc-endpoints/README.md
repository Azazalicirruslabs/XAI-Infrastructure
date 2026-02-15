# Module: VPC Endpoints

Provides AWS service access from private subnets without NAT Gateway. Uses S3 Gateway endpoint (free) and 4 interface endpoints (PrivateLink).

## Endpoints Created

| Endpoint | Type | Service | Cost |
|----------|------|---------|------|
| S3 | Gateway | `com.amazonaws.{region}.s3` | Free |
| ECR API | Interface | `com.amazonaws.{region}.ecr.api` | ~$7.20/mo |
| ECR DKR | Interface | `com.amazonaws.{region}.ecr.dkr` | ~$7.20/mo |
| CloudWatch Logs | Interface | `com.amazonaws.{region}.logs` | ~$7.20/mo |
| Secrets Manager | Interface | `com.amazonaws.{region}.secretsmanager` | ~$7.20/mo |

Also creates a security group for interface endpoints (HTTPS/443 from VPC CIDR).

## Usage

```hcl
module "vpc_endpoints" {
  source = "../../modules/vpc-endpoints"

  project_name           = "raia-dev"
  aws_region             = "ap-northeast-1"
  vpc_id                 = module.vpc.vpc_id
  vpc_cidr               = "196.0.0.0/16"
  private_subnet_ids     = module.vpc.private_subnet_ids
  private_route_table_id = module.vpc.private_route_table_id
}
```

## Inputs

| Name | Type | Description |
|------|------|-------------|
| `project_name` | string | Project name |
| `aws_region` | string | AWS region |
| `vpc_id` | string | VPC ID |
| `vpc_cidr` | string | VPC CIDR (for SG rules) |
| `private_subnet_ids` | list(string) | Private subnets for interface endpoints |
| `private_route_table_id` | string | Route table ID for S3 gateway endpoint |

## Outputs

| Name | Description |
|------|-------------|
| `s3_endpoint_id` | S3 gateway endpoint ID |
| `interface_endpoint_ids` | Map of interface endpoint IDs |
| `endpoints_security_group_id` | SG ID for endpoints |
