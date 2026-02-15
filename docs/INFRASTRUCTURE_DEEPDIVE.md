# RAIA Infrastructure — Complete Deep Dive

> This document explains every piece of the Infrastructure, designed for someone new to Terraform and AWS. Read it top-to-bottom for the full picture, or jump to any section.

---

## Table of Contents

1. [The Big Picture](#1-the-big-picture)
2. [What Is Terraform?](#2-what-is-terraform)
3. [Project Structure Explained](#3-project-structure-explained)
4. [File Types in Every Layer](#4-file-types-in-every-layer)
5. [Layer 00: Bootstrap](#5-layer-00-bootstrap)
6. [Layer 01: Foundation](#6-layer-01-foundation)
7. [Layer 02: Data](#7-layer-02-data)
8. [Layer 03: ECR](#8-layer-03-ecr)
9. [Layer 04: Compute](#9-layer-04-compute-the-big-one)
10. [Layer 05: Monitoring](#10-layer-05-monitoring)
11. [Modules Explained](#11-modules-explained)
12. [Environments & Variables](#12-environments--variables)
13. [Scripts](#13-scripts)
14. [How Layers Talk to Each Other](#14-how-layers-talk-to-each-other)
15. [Security Design](#15-security-design)
16. [Cost Breakdown](#16-cost-breakdown)

---

## 1. The Big Picture

### What Are We Building?

The **RAIA platform** is an AI Explainability (XAI) web application. It has:
- **1 Frontend** (Next.js) — what users see in the browser
- **9 Backend Services** (Python/FastAPI) — each handles a specific AI functionality

We need to run all 10 services on AWS, with a database, load balancer, and monitoring.

### The Architecture (Simplified)

```
┌─────────────────────────────────────────────────────────────────────┐
│                           INTERNET                                  │
│                              │                                      │
│                     ┌────────▼────────┐                             │
│                     │   ALB (Public)  │  ← Load Balancer            │
│                     │   Port 80       │     Routes traffic by URL   │
│                     └───┬───────┬─────┘                             │
│                         │       │                                   │
│              ┌──────────▼──┐  ┌─▼──────────┐                       │
│              │ /api/*      │  │ /*         │                        │
│              │ /mainflow/* │  │ Frontend   │                        │
│              │ /gateway/*  │  │ (Next.js)  │                        │
│              │ etc...      │  │            │                        │
│              │             │  │            │                        │
│              │  9 Backend  │  │ 1 Frontend │                        │
│              │  Services   │  │ Service    │                        │
│              │  (ECS)      │  │ (ECS)      │   ← Private Subnets   │
│              └──────┬──────┘  └────────────┘                        │
│                     │                                               │
│              ┌──────▼──────┐                                        │
│              │     RDS     │  ← PostgreSQL Database                 │
│              │ (Private)   │                                        │
│              └─────────────┘                                        │
└─────────────────────────────────────────────────────────────────────┘
```

### Why Terraform?

Your senior built this infrastructure **manually** through the AWS Console — clicking through menus, filling forms. Terraform lets you define the **same infrastructure as code**:

| Manual (Console) | Terraform (Code) |
|------------------|-------------------|
| Click "Create VPC" → fill form | Write `module "vpc" { ... }` |
| Hard to replicate | Run `terraform apply` → identical copy |
| No history of changes | Git tracks every change |
| One environment at a time | `dev`, `uat`, `prod` from same code |
| Mistakes are permanent | Preview changes before applying |

---

## 2. What Is Terraform?

### Core Concepts

| Concept | What It Means | Analogy |
|---------|--------------|---------|
| **Provider** | AWS plugin that knows how to create AWS resources | A driver that speaks AWS's language |
| **Resource** | One AWS thing (a VPC, a subnet, a database) | A LEGO brick |
| **Module** | A reusable group of resources | A pre-built LEGO set |
| **State** | Terraform's memory of what exists | A checklist of what's built |
| **Plan** | Preview of what will change | A blueprint before construction |
| **Apply** | Actually create/update the resources | Build it! |
| **Variable** | A configurable input | "What color LEGO?" |
| **Output** | A value exported for other layers to use | "Here's the address of what I built" |

### The Terraform Workflow

```
terraform init    →  Download providers/modules
terraform plan    →  Show what WILL change (dry run)
terraform apply   →  Actually create/update resources
terraform destroy →  Delete everything in this layer
```

---

## 3. Project Structure Explained

```
XAI-Infrastructure/
│
├── README.md                     ← Project overview
├── SECURITY.md                   ← Security documentation
├── OPERATIONS.md                 ← Operations runbook
├── .gitignore                    ← Files Git should ignore
│
├── docs/                         ← Additional documentation
│   ├── CICD_AUDIT_REPORT.md      ← CI/CD workflow analysis
│   ├── DEPLOYMENT_RUNBOOK.md     ← Step-by-step deploy guide
│   └── INFRASTRUCTURE_DEEPDIVE.md ← THIS FILE
│
├── scripts/                      ← Helper scripts
│   ├── deploy.sh                 ← Deploy all layers automatically
│   ├── destroy.sh                ← Destroy all layers in reverse
│   ├── build-push.sh             ← Build & push Docker images to ECR
│   ├── run-migration.sh          ← Run database migrations
│   └── cleanup-task-revisions.sh ← Clean old ECS task definitions
│
└── terraform/
    ├── modules/                  ← REUSABLE building blocks (9 modules)
    │   ├── vpc/                  ← Network foundation
    │   ├── security-groups/      ← Firewall rules
    │   ├── vpc-endpoints/        ← Private AWS service access
    │   ├── rds/                  ← Database
    │   ├── ecr/                  ← Docker image storage
    │   ├── ecs-cluster/          ← Container orchestration cluster
    │   ├── ecs-service/          ← Individual service definition
    │   ├── alb/                  ← Load balancer
    │   └── monitoring/           ← Alarms & alerts
    │
    ├── layers/                   ← DEPLOY UNITS (6 layers, applied in order)
    │   ├── 00-bootstrap/         ← State storage (deployed FIRST)
    │   ├── 01-foundation/        ← Network + security
    │   ├── 02-data/              ← Database + file storage
    │   ├── 03-ecr/               ← Container registries
    │   ├── 04-compute/           ← ECS services + load balancer
    │   └── 05-monitoring/        ← Alarms + notifications
    │
    └── envs/                     ← ENVIRONMENT-SPECIFIC values
        ├── dev/                  ← Development values
        │   ├── 00-bootstrap.tfvars
        │   ├── 01-foundation.tfvars
        │   ├── 02-data.tfvars
        │   ├── 03-ecr.tfvars
        │   ├── 04-compute.tfvars
        │   └── 05-monitoring.tfvars
        ├── uat/                  ← UAT values (to be created)
        └── prod/                 ← Production values (to be created)
```

### Why Layers? Why Not One Big File?

**Analogy:** Imagine building a house. You wouldn't pour the foundation and paint the walls at the same time. You build in **layers**:

1. **Foundation** first (can't build walls without a floor)
2. **Plumbing** next (needs to go in before walls)
3. **Walls** on top
4. **Paint** last

Same with infrastructure. If you put everything in one file and the database config breaks, Terraform might try to delete your VPC while fixing it. Layers isolate the blast radius.

---

## 4. File Types in Every Layer

Each layer folder contains these files:

| File | Purpose | Analogy |
|------|---------|---------|
| `main.tf` | The actual resources to create | The recipe |
| `variables.tf` | Input parameters (what can be customized) | The ingredient list |
| `outputs.tf` | Values to share with other layers | The finished dish description |
| `../../envs/dev/XX-*.tfvars` | The actual values for `dev` environment | The shopping list |

### Example Flow

```
variables.tf says:     "I need a variable called rds_instance_class"
02-data.tfvars says:   rds_instance_class = "db.t3.micro"
main.tf uses it:       instance_class = var.rds_instance_class
outputs.tf exports:    output "db_endpoint" { value = module.rds.endpoint }
```

---

## 5. Layer 00: Bootstrap

### What It Does
Creates an **S3 bucket** to store Terraform's state files.

### Why It's Special
This is the **only layer that uses local state** (saved on your laptop). Every other layer saves its state to this S3 bucket. It's the chicken-and-egg of Terraform — you need a bucket to store state, but you can't use remote state until the bucket exists.

### What Gets Created

| Resource | Purpose |
|----------|---------|
| S3 Bucket | Stores `.tfstate` files for all other layers |
| Versioning | Every state change is versioned (you can roll back) |
| KMS Encryption | State files are encrypted at rest |
| Public Access Block | Nobody can accidentally make state files public |
| Lifecycle Rule | Old state versions auto-delete after 90 days |

### Key Config (`00-bootstrap.tfvars`)

```hcl
project_name      = "raia-dev"
environment       = "dev"
aws_region        = "ap-northeast-1"
state_bucket_name = "raia-terraform-state-dev-890082436612"
```

> **Note:** The bucket name includes the AWS account ID (`890082436612`) because S3 bucket names must be globally unique across ALL AWS accounts worldwide.

---

## 6. Layer 01: Foundation

### What It Does
Creates the **network** — like laying the roads and setting up traffic rules before building anything on them.

### What Gets Created

#### VPC (Virtual Private Cloud)
Think of it as your **private data center** in AWS.

```
VPC: 196.0.0.0/16 (65,536 IP addresses)
│
├── Public Subnet AZ-a:  196.0.1.0/24 (256 IPs) ← ALB lives here
├── Public Subnet AZ-c:  196.0.2.0/24 (256 IPs) ← ALB backup here
├── Private Subnet AZ-a: 196.0.3.0/24 (256 IPs) ← ECS + RDS live here
├── Private Subnet AZ-c: 196.0.4.0/24 (256 IPs) ← ECS + RDS backup here
│
├── Internet Gateway     ← Door to the internet (public subnets only)
├── Route Tables         ← Traffic rules
└── (No NAT Gateway)     ← We use VPC Endpoints instead (saves ~$32/month)
```

#### Security Groups (Firewall Rules)

| Security Group | Allows |
|---------------|--------|
| ALB SG | HTTP (80) from anywhere on the internet |
| ECS SG | Traffic from ALB only (not from internet directly) |
| RDS SG | PostgreSQL (5432) from ECS only |

**Key point:** The database is NEVER accessible from the internet. Only ECS services can reach it.

#### VPC Endpoints

Instead of paying for a NAT Gateway ($32/month), we use **VPC Endpoints** — private tunnels to AWS services:

| Endpoint | Type | Why Needed |
|----------|------|-----------|
| S3 | Gateway (free) | ECS pulls Docker images stored in ECR (which uses S3) |
| ECR API | Interface | ECS talks to ECR to get image metadata |
| ECR Docker | Interface | ECS downloads actual Docker image layers |
| CloudWatch Logs | Interface | ECS sends application logs |
| Secrets Manager | Interface | ECS retrieves database credentials |

---

## 7. Layer 02: Data

### What It Does
Creates the **database** and **file storage**.

### How It Reads Layer 01's Outputs

```hcl
data "terraform_remote_state" "foundation" {
  backend = "s3"
  config = {
    bucket = var.state_bucket_name
    key    = "layers/01-foundation/terraform.tfstate"
    region = var.aws_region
  }
}
```

This reads the state file that Layer 01 saved to S3. From it, Layer 02 gets:
- `private_subnet_ids` — where to put the database
- `rds_security_group_id` — which firewall rules to apply

### What Gets Created

| Resource | Details |
|----------|---------|
| RDS PostgreSQL | `db.t3.micro`, 20GB storage, private subnets |
| Secrets Manager Secret | Auto-generated password (never hardcoded) |
| DB Subnet Group | Database spread across 2 AZs for availability |
| S3 Bucket (file-storage) | For datasets, analysis results, uploads |

### Key Config (`02-data.tfvars`)

```hcl
rds_instance_class    = "db.t3.micro"     # Smallest (dev only)
rds_allocated_storage = 20                # 20 GB
rds_multi_az          = false             # Single AZ (dev only, prod = true)
db_name               = "raia"
db_username           = "raiaadmin"
```

---

## 8. Layer 03: ECR

### What It Does
Creates **10 Docker image repositories** — one per service. Think of ECR like a private Docker Hub.

### What Gets Created

```
ECR Repositories:
├── raia-dev-api
├── raia-dev-gateway
├── raia-dev-mainflow
├── raia-dev-classification
├── raia-dev-regression
├── raia-dev-fairness
├── raia-dev-data-drift
├── raia-dev-what-if
├── raia-dev-agent-evaluation
└── raia-dev-frontend
```

Each repo has a **lifecycle policy**: keep only the latest 30 images, auto-delete older ones.

### Key Config (`03-ecr.tfvars`)

```hcl
service_names = [
  "api", "gateway", "mainflow", "classification",
  "regression", "fairness", "data-drift",
  "what-if", "agent-evaluation", "frontend"
]
image_retention_count = 30
```

---

## 9. Layer 04: Compute (The Big One)

### What It Does
This is the **heart of the infrastructure**. It creates:
1. ECS Fargate Cluster
2. Application Load Balancer (ALB)
3. 10 ECS Services (9 backend + 1 frontend)
4. Migration Task Definition

### ECS Fargate — What Is It?

**ECS** = Elastic Container Service (runs Docker containers)
**Fargate** = Serverless mode (AWS manages the servers, you just define CPU/memory)

You don't manage any EC2 instances. You say "I need 256 CPU and 512 MB RAM" and AWS runs your container somewhere.

### Service Definitions (in `locals` block)

```hcl
services = {
  api = {
    cpu               = 256          # 0.25 vCPU
    memory            = 512          # 512 MB RAM
    container_port    = 8000         # App listens on this port
    health_check_path = "/api/health"
    path_pattern      = "/api/*"     # ALB routes /api/* here
    priority          = 100          # Rule evaluation order
  }
  # ... 8 more backend services ...
  frontend = {
    cpu               = 256
    memory            = 512
    container_port    = 3000
    health_check_path = "/api-ui/health"
    path_pattern      = "/*"         # Everything else goes to frontend
    priority          = 999          # Lowest priority (default/catch-all)
  }
}
```

### ALB — How Traffic Gets Routed

The ALB is the **single entry point**. It looks at the URL path and sends traffic to the right service:

```
User visits: http://alb-url/api/health      → goes to API service
User visits: http://alb-url/mainflow/start  → goes to Mainflow service
User visits: http://alb-url/classification  → goes to Classification service
User visits: http://alb-url/login           → goes to Frontend (default)
```

**Rule Priority** matters: lower number = checked first. Frontend has priority 999 (checked last, catches everything not matched by other rules).

### Backend vs Frontend Services

```hcl
# Backend services get DB credentials + JWT config
module "backend_services" {
  for_each = { for k, v in local.services : k => v if k != "frontend" }
  
  environment_variables = local.common_env_vars  # DB_HOST, SECRET_KEY, etc.
  secrets              = local.db_secrets         # DB_USERNAME, DB_PASSWORD
}

# Frontend gets NO database access
module "frontend_service" {
  environment_variables = []  # No env vars needed
  secrets              = []   # No secrets needed
}
```

### Common Environment Variables

Every backend service gets these:

| Variable | Value | Purpose |
|----------|-------|---------|
| `DB_HOST` | RDS endpoint | Where the database is |
| `DB_PORT` | 5432 | PostgreSQL port |
| `DB_NAME` | raia | Database name |
| `SECRET_KEY` | Random string | JWT token signing key |
| `ALGORITHM` | HS256 | JWT algorithm |
| `ACCESS_TOKEN_EXPIRE_MINUTES` | 240 | Token lifetime |

`DB_USERNAME` and `DB_PASSWORD` are pulled from **Secrets Manager** at runtime (not hardcoded).

### Migration Task Definition

A special one-off task that:
1. Creates all database tables
2. Seeds the `plans` and `tenants` tables with default data
3. Stamps Alembic to `head` (migration tracking)

This runs once after initial deployment, not as a continuously running service.

---

## 10. Layer 05: Monitoring

### What It Does
Creates **CloudWatch alarms** and **SNS notifications** so you get emailed when something goes wrong.

### What Gets Created

For **each of the 10 services**:
- CPU utilization alarm (triggers at >80%)
- Memory utilization alarm (triggers at >80%)

Plus:
- ALB 5xx errors alarm (triggers at >10 errors in 5 minutes)
- SNS Topic (sends emails to your configured address)

### Key Config (`05-monitoring.tfvars`)

```hcl
alert_email       = "azazali1706@gmail.com"
cpu_threshold     = 80
memory_threshold  = 80
alb_5xx_threshold = 10
```

---

## 11. Modules Explained

Modules are **reusable blueprints**. Think of them like functions in programming.

| Module | What It Creates | Used By |
|--------|-----------------|---------|
| `vpc` | VPC, subnets, IGW, route tables | Layer 01 |
| `security-groups` | ALB, ECS, RDS security groups | Layer 01 |
| `vpc-endpoints` | 5 VPC endpoints (S3, ECR, CW, SM) | Layer 01 |
| `rds` | PostgreSQL instance + Secrets Manager | Layer 02 |
| `ecr` | Docker image repositories | Layer 03 |
| `ecs-cluster` | Fargate cluster with capacity providers | Layer 04 |
| `ecs-service` | Task definition + ECS service + IAM roles | Layer 04 (×10) |
| `alb` | Load balancer + target groups + rules | Layer 04 |
| `monitoring` | CloudWatch alarms + SNS topic | Layer 05 |

### How `ecs-service` Module Works (Most Important)

This module is called **10 times** (once per service) with different parameters:

```
for_each = local.services
```

For each service, it creates:

```
ECS Service Module creates:
├── Task Definition          ← "Run this Docker image with these settings"
│   ├── Container definition ← Image, port, CPU, memory, env vars
│   └── Log configuration   ← Send logs to CloudWatch
├── ECS Service              ← "Keep 1 copy of this task running at all times"
├── IAM Execution Role       ← "Permission to pull images and read secrets"
├── IAM Task Role            ← "Permission for the app itself (e.g., read S3)"
└── CloudWatch Log Group     ← Where logs go
```

---

## 12. Environments & Variables

### How One Codebase Serves Multiple Environments

The **same Terraform modules and layers** create `dev`, `uat`, and `prod`. The only difference is the `.tfvars` files:

```
terraform apply -var-file="../../envs/dev/04-compute.tfvars"   ← Dev
terraform apply -var-file="../../envs/uat/04-compute.tfvars"   ← UAT
terraform apply -var-file="../../envs/prod/04-compute.tfvars"  ← Prod
```

### What Changes Per Environment

| Setting | Dev | UAT | Prod |
|---------|-----|-----|------|
| Project name | `raia-dev` | `raia-uat` | `raia-prod` |
| RDS size | `db.t3.micro` | `db.t3.small` | `db.r6g.large` |
| Multi-AZ | No | No | **Yes** |
| ECS CPU/Memory | 256/512 | 512/1024 | 1024/2048 |
| Desired count | 1 | 1 | 2+ |
| Backup retention | 7 days | 7 days | 30 days |

---

## 13. Scripts

### `deploy.sh`
Deploys all 6 layers in order. Usage: `./scripts/deploy.sh dev`

### `destroy.sh`
Destroys layers in **reverse order** (layer 05 first, then 04, etc.). Usage: `./scripts/destroy.sh dev`

### `build-push.sh`
Logs into ECR, builds all 10 Docker images, pushes them. Usage: `./scripts/build-push.sh dev`

### `run-migration.sh`
Runs the database migration task on ECS Fargate. Usage: `./scripts/run-migration.sh dev`

### `cleanup-task-revisions.sh`
Removes old ECS task definition revisions, keeping the latest 10.

---

## 14. How Layers Talk to Each Other

Layers don't directly import each other. Instead, they use **remote state**:

```
Layer 01 creates VPC
    ↓ saves outputs to S3 state
Layer 02 reads Layer 01's state
    ↓ gets subnet IDs to place RDS in
Layer 04 reads Layer 01 AND 02 AND 03 state
    ↓ gets VPC, DB endpoint, ECR URLs
Layer 05 reads Layer 04's state
    ↓ gets cluster name, ALB ARN for alarms
```

This is done via `data "terraform_remote_state"` blocks:

```hcl
# In Layer 04, reading Layer 01's outputs:
data "terraform_remote_state" "foundation" {
  backend = "s3"
  config = {
    bucket = var.state_bucket_name
    key    = "layers/01-foundation/terraform.tfstate"
    region = var.aws_region
  }
}

# Then using the value:
subnet_ids = data.terraform_remote_state.foundation.outputs.private_subnet_ids
```

---

## 15. Security Design

### Principle of Least Privilege

```
Internet ──► ALB (port 80 only)
               │
               ▼
             ECS (only accepts traffic from ALB)
               │
               ▼
             RDS (only accepts traffic from ECS, port 5432)
```

Nobody on the internet can reach ECS or RDS directly.

### Secrets Management

- DB password → **auto-generated**, stored in **Secrets Manager**, injected at runtime
- JWT secret → stored as Terraform variable, passed as env var
- No secrets in code, no secrets in Docker images

### Encryption

- S3 buckets → KMS encryption at rest
- RDS → encrypted storage
- Terraform state → KMS encrypted in S3
- All traffic within VPC → private (no public internet)

---

## 16. Cost Breakdown (Estimated Monthly)

| Service | Dev Cost | Notes |
|---------|----------|-------|
| ECS Fargate (10 services) | ~$35 | 256 CPU / 512 MB each |
| RDS (db.t3.micro) | ~$15 | Single-AZ |
| ALB | ~$22 | Base cost + LCU |
| VPC Endpoints (4 interface) | ~$29 | $7.30 each |
| S3 | ~$1 | State + file storage |
| CloudWatch | ~$3 | Logs + alarms |
| ECR | ~$1 | Image storage |
| **Total** | **~$106/month** | |

> **Note:** No NAT Gateway saves ~$32/month. VPC Endpoints cost ~$29 but are more secure.

---

## Quick Reference: Deployment Sequence

```bash
# 1. Deploy infrastructure
./scripts/deploy.sh dev

# 2. Build & push Docker images
./scripts/build-push.sh dev

# 3. Run database migrations
./scripts/run-migration.sh dev

# 4. Get your application URL
cd terraform/layers/04-compute && terraform output alb_dns_name

# 5. Test it!
curl http://<alb-url>/api/health
```

That's your entire infrastructure in one page. 🎉
