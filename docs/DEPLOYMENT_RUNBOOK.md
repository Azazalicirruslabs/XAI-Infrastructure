# Deployment Runbook — RAIA Platform

This document captures the real-world deployment sequence and every fix applied during the initial deployment to the `dev` environment. Follow this runbook to replicate the deployment in `uat` or `prod`.

---

## Pre-requisites

- Terraform v1.14+
- AWS CLI configured with admin access
- Docker installed locally (for initial image pushes)
- Access to `XAI-Explainability` and `XAI-Frontend` source code

## Step 1: Deploy Terraform Layers (In Order)

```bash
./scripts/deploy.sh dev
```

This deploys layers 00 → 05 sequentially. If a layer fails, fix the issue and re-run — Terraform is idempotent.

### Known Issue: S3 State Bucket Name

The bootstrap layer creates an S3 bucket for Terraform state. S3 bucket names are **globally unique**. If you get a `BucketAlreadyExists` error:

```hcl
# In envs/<env>/00-bootstrap.tfvars, change:
state_bucket_name = "raia-terraform-state-<env>-<your-account-id>"
```

## Step 2: Build & Push Docker Images

All 10 services need an initial Docker image in ECR before ECS can start them.

```bash
./scripts/build-push.sh dev
```

> **Note:** Backend services are built from the repo root (they reference `shared_migrations/`). Frontend is built from its own repo root.

## Step 3: Run Database Migrations

A dedicated ECS Fargate task handles migrations:

```bash
./scripts/run-migration.sh dev
```

### What the Migration Task Does

1. Creates all database tables (`Base.metadata.create_all()`)
2. Seeds `plans` table with default entry (id=1)
3. Seeds `tenants` table with default entry (id=1)
4. Stamps Alembic to `head`

### Known Issue: Special Characters in DB Password

The RDS password is auto-generated and may contain `%`, `@`, or other URL-unsafe characters. The migration task handles this using:

- `urllib.parse.quote_plus()` for the SQLAlchemy connection URL
- `url.replace('%', '%%')` for the Alembic config (Python's `configparser` interprets `%` as format strings)

## Step 4: Verify Services Are Healthy

```bash
# Check all ECS services are RUNNING
aws ecs list-services --cluster raia-dev-cluster --query 'serviceArns[*]' --output table

# Check a specific service
aws ecs describe-services --cluster raia-dev-cluster \
  --services raia-dev-api \
  --query 'services[0].{status:status,running:runningCount,desired:desiredCount}'
```

## Step 5: Test the Application

```bash
# Get ALB URL
cd terraform/layers/04-compute
terraform output alb_dns_name

# Test health endpoints
curl http://<alb-url>/api/health
curl http://<alb-url>/gateway/health
curl http://<alb-url>/mainflow/health
```

---

## Issues Encountered & Fixes Applied

### Fix 1: Missing IAM Permissions for Secrets Manager

**Symptom:** Signup returns 500 — ECS logs show `AccessDeniedException` on `GetSecretValue`  
**Fix:** Attach `SecretsManagerReadWrite` policy to the ECS task role  
**Applied in:** `04-compute/main.tf` — task role policy attachments

### Fix 2: Missing Database Tables

**Symptom:** Signup returns 500 — logs show `relation "users" does not exist`  
**Root Cause:** Alembic migrations weren't run; tables didn't exist  
**Fix:** Created migration ECS task with `create_all()` + seed data  
**Applied in:** `04-compute/main.tf` — `aws_ecs_task_definition.migration`

### Fix 3: Login Fails — `Algorithm None not supported`

**Symptom:** Login returns 500 — logs show `jose.exceptions.JWSError: Algorithm None not supported`  
**Root Cause:** `SECRET_KEY`, `ALGORITHM`, `ACCESS_TOKEN_EXPIRE_MINUTES` environment variables not set  
**Fix:** Added JWT environment variables to all backend ECS services  
**Applied in:** `04-compute/main.tf` — `common_env_vars` block

```hcl
{ name = "SECRET_KEY",                 value = var.jwt_secret_key },
{ name = "ALGORITHM",                  value = "HS256" },
{ name = "ACCESS_TOKEN_EXPIRE_MINUTES", value = "30" },
```

### Fix 4: ECS Services Not Picking Up New Task Definitions

**Symptom:** After `terraform apply`, services continue running old task definition  
**Root Cause:** `lifecycle { ignore_changes = [task_definition] }` in ECS service module  
**Workaround:** Force new deployment using AWS CLI:

```bash
aws ecs update-service \
  --cluster raia-dev-cluster \
  --service raia-dev-api \
  --task-definition raia-dev-api:<latest-revision> \
  --force-new-deployment
```

> **Note:** This is intentional for CI/CD — GitHub Actions workflows handle task definition updates outside Terraform. The `ignore_changes` prevents Terraform from reverting CI/CD deployments.

---

## Environment-Specific Notes

| Setting | Dev | UAT | Prod |
|---------|-----|-----|------|
| RDS instance | `db.t3.micro` | `db.t3.small` | `db.r6g.large` + Multi-AZ |
| ECS CPU/Memory | 256/512 | 512/1024 | 1024/2048 |
| Desired count | 1 | 1 | 2+ |
| Deletion protection | off | off | **on** |
| Backup retention | 7 days | 7 days | 30 days |
| HTTPS | no | no | **required** (ACM cert + ALB listener) |
