# RAIA Infrastructure — Terraform

Production-grade AWS infrastructure for the RAIA platform (XAI-Frontend + XAI-Explainability) using Terraform.

> **Version Verification — February 14, 2026**
> - Terraform CLI: **v1.14.5** (released Feb 11, 2026)
> - AWS Provider: **v6.32.0** (released Feb 11, 2026)
> - Random Provider: **~> 3.6**
> - S3 Native Locking: `use_lockfile = true` (stable since Terraform 1.12)
> - Sources: [github.com/hashicorp/terraform](https://github.com/hashicorp/terraform), [registry.terraform.io](https://registry.terraform.io)

📄 **[SECURITY.md](SECURITY.md)** — Encryption, IAM, networking, secrets, incident response
📄 **[OPERATIONS.md](OPERATIONS.md)** — Deployment, troubleshooting, rollback, monitoring, cost estimation
📄 **[CI/CD Audit Report](docs/CICD_AUDIT_REPORT.md)** — Workflow issues, GitHub variables, deployment config
📄 **[Deployment Runbook](docs/DEPLOYMENT_RUNBOOK.md)** — Step-by-step deploy guide with known issues & fixes
📄 **[Infrastructure Deep Dive](docs/INFRASTRUCTURE_DEEPDIVE.md)** — Complete beginner-friendly explanation of every component

## Architecture

```
Internet → ALB (public subnets) → ECS Fargate (private subnets) → RDS PostgreSQL
                                       ↕ VPC Endpoints (no NAT)
                                  ECR / S3 / CloudWatch / Secrets Manager
```

**Region:** `ap-northeast-1` (Tokyo)  
**Services:** 10 (9 backend + 1 frontend) on ECS Fargate  
**Networking:** VPC `196.0.0.0/16` with `/24` subnets (~250 IPs each)  
**No NAT Gateway** — uses VPC endpoints instead

## Directory Structure

```
terraform/
├── modules/          # 9 reusable modules
│   ├── vpc/          # VPC, subnets, IGW, routes
│   ├── vpc-endpoints/# S3 gateway + 4 interface endpoints
│   ├── security-groups/
│   ├── rds/          # PostgreSQL + Secrets Manager
│   ├── ecr/          # Container registries
│   ├── ecs-cluster/  # Fargate cluster
│   ├── ecs-service/  # Reusable per-service module
│   ├── alb/          # Load balancer + routing
│   └── monitoring/   # CloudWatch alarms + SNS
├── layers/           # 6 deployment layers (apply in order)
│   ├── 00-bootstrap/ # S3 state bucket
│   ├── 01-foundation/# VPC + SGs + endpoints
│   ├── 02-data/      # RDS + S3 storage
│   ├── 03-ecr/       # 10 ECR repos
│   ├── 04-compute/   # ECS + ALB + 10 services
│   └── 05-monitoring/# Alarms + alerts
└── envs/             # Per-environment configs
    ├── dev/
    ├── uat/
    └── prod/
```

## Prerequisites

- [Terraform](https://www.terraform.io/downloads) v1.14.0+
- [AWS CLI](https://aws.amazon.com/cli/) configured with credentials
- AWS account with sufficient permissions

## Quick Start

### 1. Deploy Bootstrap (creates state bucket — uses local state)

```bash
cd terraform/layers/00-bootstrap
terraform init
terraform apply -var-file="../../envs/dev/00-bootstrap.tfvars"
```

### 2. Deploy All Layers (in order)

```bash
# Using the deploy script:
./scripts/deploy.sh dev

# Or manually, layer by layer:
cd terraform/layers/01-foundation
terraform init
terraform apply -var-file="../../envs/dev/01-foundation.tfvars"
# Repeat for 02-data, 03-ecr, 04-compute, 05-monitoring
```

### 3. Get the Application URL

```bash
cd terraform/layers/04-compute
terraform output alb_dns_name
```

### 4. Push Docker Images to ECR

```bash
# Login to ECR
aws ecr get-login-password --region ap-northeast-1 | docker login --username AWS --password-stdin <account-id>.dkr.ecr.ap-northeast-1.amazonaws.com

# Build and push (example for API service)
docker build -t raia-dev-api -f services/API/Dockerfile .
docker tag raia-dev-api:latest <account-id>.dkr.ecr.ap-northeast-1.amazonaws.com/raia-dev-api:latest
docker push <account-id>.dkr.ecr.ap-northeast-1.amazonaws.com/raia-dev-api:latest
```

## ALB Routing

| Path | Service | Port |
|------|---------|------|
| `/api/*` | API | 8000 |
| `/mainflow/*` | Mainflow | 8000 |
| `/agentic/*` | Agent Evaluation | 8000 |
| `/gateway/*` | Gateway | 8000 |
| `/classification/*` | Classification | 8000 |
| `/regression/*` | Regression | 8000 |
| `/fairness/*` | Fairness | 8000 |
| `/data_drift/*` | Data Drift | 8000 |
| `/what_if/*` | What-If | 8000 |
| `/*` (default) | Frontend | 3000 |

## Destroying Infrastructure

```bash
# Destroy all layers in reverse order:
./scripts/destroy.sh dev

# Or destroy a single layer:
./scripts/destroy.sh dev 04
```

## Environments

- **dev** — Development (`raia-dev-*`)
- **uat** — User Acceptance Testing (`raia-uat-*`)
- **prod** — Production (`raia-prod-*`)

To add a new environment, copy `envs/dev/` to `envs/<env>/` and update the values.
