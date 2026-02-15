# Module: ECR

Creates ECR repositories for all services with image scanning and lifecycle policies.

## Features

- Scan on push (vulnerability scanning)
- AES-256 encryption
- Lifecycle policy: keeps last N images, expires older ones
- `force_delete` enabled in non-prod (safe teardown)

## Usage

```hcl
module "ecr" {
  source = "../../modules/ecr"

  project_name  = "raia-dev"
  environment   = "dev"
  service_names = ["api", "mainflow", "frontend"]
}
```

## Inputs

| Name | Type | Default | Description |
|------|------|---------|-------------|
| `project_name` | string | — | Project name |
| `environment` | string | — | Environment |
| `service_names` | list(string) | — | Service names for repos |
| `image_retention_count` | number | `10` | Images to keep |

## Outputs

| Name | Description |
|------|-------------|
| `repository_urls` | Map of service → ECR URL |
| `repository_arns` | Map of service → ECR ARN |
