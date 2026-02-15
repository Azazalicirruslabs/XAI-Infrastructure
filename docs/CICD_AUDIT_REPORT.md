# CI/CD Workflow Audit Report

**Author:** Azaz Ali  
**Date:** February 15, 2026  
**Scope:** GitHub Actions workflows in `XAI-Explainability` (backend) and `XAI-Frontend` (frontend)

---

## Executive Summary

Reviewed all CI/CD workflows against the Terraform-provisioned AWS infrastructure. Found **3 critical issues** that will prevent deployments, **2 medium issues**, and **3 minor improvements**. All deployed resource names are documented below for GitHub configuration.

---

## Deployed Infrastructure (Source of Truth)

| Service | ECR Repository | ECS Service | Task Definition | ECS Cluster |
|---------|---------------|-------------|-----------------|-------------|
| API | `raia-dev-api` | `raia-dev-api` | `raia-dev-api` | `raia-dev-cluster` |
| Gateway | `raia-dev-gateway` | `raia-dev-gateway` | `raia-dev-gateway` | `raia-dev-cluster` |
| Mainflow | `raia-dev-mainflow` | `raia-dev-mainflow` | `raia-dev-mainflow` | `raia-dev-cluster` |
| Classification | `raia-dev-classification` | `raia-dev-classification` | `raia-dev-classification` | `raia-dev-cluster` |
| Regression | `raia-dev-regression` | `raia-dev-regression` | `raia-dev-regression` | `raia-dev-cluster` |
| Fairness | `raia-dev-fairness` | `raia-dev-fairness` | `raia-dev-fairness` | `raia-dev-cluster` |
| Data Drift | `raia-dev-data-drift` | `raia-dev-data-drift` | `raia-dev-data-drift` | `raia-dev-cluster` |
| What-If | `raia-dev-what-if` | `raia-dev-what-if` | `raia-dev-what-if` | `raia-dev-cluster` |
| Agent Eval | `raia-dev-agent-evaluation` | `raia-dev-agent-evaluation` | `raia-dev-agent-evaluation` | `raia-dev-cluster` |
| Frontend | `raia-dev-frontend` | `raia-dev-frontend` | `raia-dev-frontend` | `raia-dev-cluster` |

**Region:** `ap-northeast-1` | **ALB:** `raia-dev-alb-307132802.ap-northeast-1.elb.amazonaws.com`

---

## 🔴 Critical Issues (Will Break Deployments)

### 1. Missing AWS Gateway Workflow

**Status:** No `aws-gateway-service.yml` exists in `XAI-Explainability/.github/workflows/`  
**Impact:** Gateway service has no CI/CD pipeline. Only a GCP version (`gcp-gateway-service.yml`) exists.  
**Fix:** Create `aws-gateway-service.yml` following the same pattern as `aws-mainflow-service.yml`:
- Path trigger: `services/gateway/**` + `shared_migrations/**`
- Variables: `MY_ECR_GATEWAY_REPOSITORY`, `MY_ECS_GATEWAY_SERVICE`, `MY_GATEWAY_CONTAINER_NAME`
- Health URL: `http://localhost:8000/gateway/health`

### 2. `aws-what_if-service.yml` — Wrong Environment Name

**File:** `XAI-Explainability/.github/workflows/aws-what_if-service.yml`, line 43  
**Current:**
```yaml
environment: ${{ github.ref == 'refs/heads/main' && 'prd' || 'dev' }}
```
**Should be:**
```yaml
environment: ${{ github.ref == 'refs/heads/main' && 'prod' || github.ref == 'refs/heads/uat' && 'uat' || 'dev' }}
```
**Issues:**
- Uses `prd` instead of `prod` (all other workflows use `prod`)
- Missing `uat` environment mapping entirely
- Will pull wrong GitHub environment secrets/variables

### 3. `aws-what_if-service.yml` — Push Triggers Disabled

**File:** `XAI-Explainability/.github/workflows/aws-what_if-service.yml`, lines 5-16  
**Impact:** Push and PR triggers are fully commented out. Only `workflow_dispatch` works.  
**Fix:** Uncomment the triggers and add `uat` to the branch list.

---

## 🟡 Medium Issues

### 4. Action Version Inconsistency

| Action | Backend Workflows | Frontend Workflow | Latest (Feb 2026) |
|--------|-------------------|-------------------|--------------------|
| `configure-aws-credentials` | **`@v5`** | `@v6` | **`@v6`** |

**Impact:** `@v5` uses Node.js 20 which reaches EOL on April 30, 2026. All backend workflows should upgrade to `@v6`.

**Files to update:** All 8 `aws-*.yml` files in `XAI-Explainability/.github/workflows/`

### 5. Data Drift Variable Naming

The workflow uses `MY_ECR_DRIFT_REPOSITORY` (not `MY_ECR_DATA_DRIFT_REPOSITORY`). Not an error, but noteworthy — when setting GitHub variables, use `DRIFT` not `DATA_DRIFT` for this service.

---

## 🟢 Minor Improvements

### 6. Frontend Deploys on All File Changes

**File:** `XAI-Frontend/.github/workflows/aws-DeployFrontEnd.yml`  
**Issue:** No `paths:` filter — every push triggers a deploy, even for README changes.  
**Recommended fix:**
```yaml
paths:
  - 'src/**'
  - 'public/**'
  - 'Dockerfile'
  - 'package.json'
  - 'next.config.*'
```

### 7. No Task Definition Cleanup for Frontend

**Issue:** Backend API workflow runs monthly cleanup (`task_definitions.sh` on cron). Frontend has no equivalent.  
**Impact:** Frontend task definition revisions will accumulate indefinitely.

### 8. Industry Best Practice — OIDC Authentication

**Current:** Workflows use static IAM access keys (`AWS_ACCESS_KEY_ID` / `AWS_SECRET_ACCESS_KEY`).  
**Recommended:** Migrate to GitHub OIDC for AWS authentication — eliminates long-lived credentials.  
**Requires:** Creating an IAM OIDC Identity Provider and dedicated IAM Roles in AWS.  
**Priority:** Phase 2 improvement after CI/CD is working.

---

## GitHub Configuration Reference

### Environments to Create

In both repos, go to **Settings → Environments** and create: `dev`, `uat`, `prod`

### Secrets (per environment)

| Repo | Secret | Description |
|------|--------|-------------|
| Backend + Frontend | `AWS_ACCESS_KEY_ID` | IAM deploy user access key |
| Backend + Frontend | `AWS_SECRET_ACCESS_KEY` | IAM deploy user secret key |
| Frontend only | `VITE_BASE_URL` | ALB URL (e.g., `http://raia-dev-alb-...amazonaws.com`) |

### Variables — Backend Repo (per environment: `dev`)

| Variable | Value |
|----------|-------|
| `MY_AWS_REGION` | `ap-northeast-1` |
| `MY_ECS_CLUSTER` | `raia-dev-cluster` |
| `MY_ECR_API_REPOSITORY` | `raia-dev-api` |
| `MY_ECS_API_SERVICE` | `raia-dev-api` |
| `MY_API_CONTAINER_NAME` | `raia-dev-api` |
| `MY_ECR_GATEWAY_REPOSITORY` | `raia-dev-gateway` |
| `MY_ECS_GATEWAY_SERVICE` | `raia-dev-gateway` |
| `MY_GATEWAY_CONTAINER_NAME` | `raia-dev-gateway` |
| `MY_ECR_MAINFLOW_REPOSITORY` | `raia-dev-mainflow` |
| `MY_ECS_MAINFLOW_SERVICE` | `raia-dev-mainflow` |
| `MY_MAINFLOW_CONTAINER_NAME` | `raia-dev-mainflow` |
| `MY_ECR_CLASSIFICATION_REPOSITORY` | `raia-dev-classification` |
| `MY_ECS_CLASSIFICATION_SERVICE` | `raia-dev-classification` |
| `MY_CLASSIFICATION_CONTAINER_NAME` | `raia-dev-classification` |
| `MY_ECR_REGRESSION_REPOSITORY` | `raia-dev-regression` |
| `MY_ECS_REGRESSION_SERVICE` | `raia-dev-regression` |
| `MY_REGRESSION_CONTAINER_NAME` | `raia-dev-regression` |
| `MY_ECR_FAIRNESS_REPOSITORY` | `raia-dev-fairness` |
| `MY_ECS_FAIRNESS_SERVICE` | `raia-dev-fairness` |
| `MY_FAIRNESS_CONTAINER_NAME` | `raia-dev-fairness` |
| `MY_ECR_DRIFT_REPOSITORY` | `raia-dev-data-drift` |
| `MY_ECS_DRIFT_SERVICE` | `raia-dev-data-drift` |
| `MY_DRIFT_CONTAINER_NAME` | `raia-dev-data-drift` |
| `MY_ECR_WHAT_IF_REPOSITORY` | `raia-dev-what-if` |
| `MY_ECS_WHAT_IF_SERVICE` | `raia-dev-what-if` |
| `MY_WHAT_IF_CONTAINER_NAME` | `raia-dev-what-if` |
| `MY_ECR_AGENT_EVALUATION_REPOSITORY` | `raia-dev-agent-evaluation` |
| `MY_ECS_AGENT_EVALUATION_SERVICE` | `raia-dev-agent-evaluation` |
| `MY_AGENT_EVALUATION_CONTAINER_NAME` | `raia-dev-agent-evaluation` |

### Variables — Frontend Repo (per environment: `dev`)

| Variable | Value |
|----------|-------|
| `MY_AWS_REGION` | `ap-northeast-1` |
| `MY_ECS_CLUSTER` | `raia-dev-cluster` |
| `MY_ECR_REPOSITORY` | `raia-dev-frontend` |
| `MY_ECS_SERVICE` | `raia-dev-frontend` |
| `MY_CONTAINER_NAME` | `raia-dev-frontend` |

> **Note:** The optional `_TASK_DEFINITION_FAMILY` variables are not needed since all workflows have fallback logic, and task definition family names match service names in our Terraform setup.
