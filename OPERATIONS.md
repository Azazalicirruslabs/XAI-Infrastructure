# Operations Runbook — RAIA Infrastructure

## Deployment Architecture

```
Layer 00 (Bootstrap)  →  S3 state bucket (local state)
Layer 01 (Foundation) →  VPC + SGs + VPC Endpoints
Layer 02 (Data)       →  RDS PostgreSQL + S3 Storage
Layer 03 (ECR)        →  10 Container Registries
Layer 04 (Compute)    →  ECS Cluster + ALB + 10 Services
Layer 05 (Monitoring) →  CloudWatch Alarms + SNS
```

---

## First-Time Setup

### Prerequisites
```bash
# Install Terraform 1.14+
# Configure AWS CLI
aws configure --profile raia-dev
export AWS_PROFILE=raia-dev
```

### Deploy Order
```bash
# 1. Bootstrap (uses local state — only layer without remote backend)
cd terraform/layers/00-bootstrap
terraform init
terraform apply -var-file="../../envs/dev/00-bootstrap.tfvars"

# 2. Foundation → Data → ECR → Compute → Monitoring
./scripts/deploy.sh dev
# Or manually per-layer:
cd terraform/layers/01-foundation
terraform init
terraform plan -var-file="../../envs/dev/01-foundation.tfvars"
terraform apply -var-file="../../envs/dev/01-foundation.tfvars"
```

### Push First Docker Images
```bash
# Login to ECR
aws ecr get-login-password --region ap-northeast-1 | \
  docker login --username AWS --password-stdin \
  <ACCOUNT_ID>.dkr.ecr.ap-northeast-1.amazonaws.com

# Build and push each service
for SERVICE in api mainflow agent-evaluation gateway classification \
               regression fairness data-drift what-if frontend; do
  echo "Building $SERVICE..."
  docker build -t raia-dev-$SERVICE -f services/$SERVICE/Dockerfile .
  docker tag raia-dev-$SERVICE:latest \
    <ACCOUNT_ID>.dkr.ecr.ap-northeast-1.amazonaws.com/raia-dev-$SERVICE:latest
  docker push \
    <ACCOUNT_ID>.dkr.ecr.ap-northeast-1.amazonaws.com/raia-dev-$SERVICE:latest
done

# Force ECS to pull new images
aws ecs update-service --cluster raia-dev-cluster \
  --service raia-dev-<SERVICE> --force-new-deployment
```

---

## Day-to-Day Operations

### Deploying a New Image Version
```bash
# 1. Build and push
docker build -t raia-dev-api:v1.2.3 -f services/API/Dockerfile .
docker tag raia-dev-api:v1.2.3 <ACCOUNT_ID>.dkr.ecr.ap-northeast-1.amazonaws.com/raia-dev-api:v1.2.3
docker push <ACCOUNT_ID>.dkr.ecr.ap-northeast-1.amazonaws.com/raia-dev-api:v1.2.3

# 2. Update image tag in tfvars (or force new deployment)
aws ecs update-service --cluster raia-dev-cluster \
  --service raia-dev-api --force-new-deployment
```

### Checking Service Status
```bash
# List all services
aws ecs list-services --cluster raia-dev-cluster

# Describe a specific service
aws ecs describe-services --cluster raia-dev-cluster \
  --services raia-dev-api

# View running tasks
aws ecs list-tasks --cluster raia-dev-cluster \
  --service-name raia-dev-api

# View service logs
aws logs tail /aws/ecs/raia-dev/api --follow
```

### Scaling a Service
```bash
# Scale up
aws ecs update-service --cluster raia-dev-cluster \
  --service raia-dev-api --desired-count 3

# Scale down
aws ecs update-service --cluster raia-dev-cluster \
  --service raia-dev-api --desired-count 1

# Scale to zero (stop all tasks)
aws ecs update-service --cluster raia-dev-cluster \
  --service raia-dev-api --desired-count 0
```

### Viewing Terraform State
```bash
# List resources in a layer
cd terraform/layers/04-compute
terraform state list

# Show a specific resource
terraform state show 'module.backend_services["api"].aws_ecs_service.service'

# Refresh state (sync with AWS)
terraform refresh -var-file="../../envs/dev/04-compute.tfvars"
```

---

## Troubleshooting

### Service Won't Start
```bash
# 1. Check ECS events
aws ecs describe-services --cluster raia-dev-cluster \
  --services raia-dev-api --query 'services[0].events[:10]'

# 2. Check stopped task reason
TASK_ARN=$(aws ecs list-tasks --cluster raia-dev-cluster \
  --service-name raia-dev-api --desired-status STOPPED \
  --query 'taskArns[0]' --output text)
aws ecs describe-tasks --cluster raia-dev-cluster \
  --tasks $TASK_ARN --query 'tasks[0].stoppedReason'

# 3. Check CloudWatch logs
aws logs tail /aws/ecs/raia-dev/api --since 30m
```

### Common Issues

| Symptom | Likely Cause | Fix |
|---------|-------------|-----|
| Task stuck in PROVISIONING | Image pull timeout | Check VPC endpoints SG (443 inbound) |
| Task keeps restarting | Health check failing | Check health check path, container logs |
| CannotPullECRImage | VPC endpoint missing | Verify ecr.api + ecr.dkr endpoints exist |
| Connection refused to RDS | SG misconfiguration | RDS SG must allow 5432 from ECS SG |
| Secrets injection fails | IAM missing | Execution role needs `secretsmanager:GetSecretValue` |
| ALB returns 502 | Target unhealthy | Task not ready, check startPeriod (60s default) |

### Terraform State Issues
```bash
# If state lock is stuck (rare with S3 native locking)
# The lock file is at: <key>.tflock in the S3 bucket
aws s3 rm s3://raia-terraform-state-dev/layers/04-compute/terraform.tfstate.tflock

# If state is corrupted, restore from S3 versioning
aws s3api list-object-versions --bucket raia-terraform-state-dev \
  --prefix layers/04-compute/terraform.tfstate
aws s3api get-object --bucket raia-terraform-state-dev \
  --key layers/04-compute/terraform.tfstate \
  --version-id <VERSION_ID> restored-state.tfstate
```

---

## Rollback Procedures

### Application Rollback (ECS)
```bash
# ECS circuit breaker handles automatic rollback on failed deployments.
# For manual rollback, re-deploy the previous image:
docker tag <ACCOUNT_ID>.dkr.ecr.ap-northeast-1.amazonaws.com/raia-dev-api:v1.2.2 \
  <ACCOUNT_ID>.dkr.ecr.ap-northeast-1.amazonaws.com/raia-dev-api:latest
docker push <ACCOUNT_ID>.dkr.ecr.ap-northeast-1.amazonaws.com/raia-dev-api:latest
aws ecs update-service --cluster raia-dev-cluster \
  --service raia-dev-api --force-new-deployment
```

### Infrastructure Rollback (Terraform)
```bash
# Revert to a previous state version
cd terraform/layers/04-compute
terraform plan -var-file="../../envs/dev/04-compute.tfvars"
# Review the plan, then apply
terraform apply -var-file="../../envs/dev/04-compute.tfvars"
```

---

## Monitoring & Alerting

### CloudWatch Alarms
| Alarm | Metric | Threshold | Action |
|-------|--------|-----------|--------|
| `raia-dev-<service>-cpu-high` | CPUUtilization | > 80% (5min avg, 2 periods) | SNS email |
| `raia-dev-<service>-memory-high` | MemoryUtilization | > 80% (5min avg, 2 periods) | SNS email |
| `raia-dev-alb-5xx-high` | HTTPCode_Target_5XX_Count | > 10 (5min sum) | SNS email |

### Useful CloudWatch Queries
```
# Find error logs across all services
fields @timestamp, @message
| filter @message like /ERROR/
| sort @timestamp desc
| limit 50

# Service startup time
fields @timestamp, @message
| filter @message like /Uvicorn running/
| sort @timestamp desc
```

---

## Tear Down

### Destroy Single Environment
```bash
# Reverse order to respect dependencies
./scripts/destroy.sh dev

# Or manually:
cd terraform/layers/05-monitoring && terraform destroy -var-file="../../envs/dev/05-monitoring.tfvars"
cd terraform/layers/04-compute    && terraform destroy -var-file="../../envs/dev/04-compute.tfvars"
cd terraform/layers/03-ecr        && terraform destroy -var-file="../../envs/dev/03-ecr.tfvars"
cd terraform/layers/02-data       && terraform destroy -var-file="../../envs/dev/02-data.tfvars"
cd terraform/layers/01-foundation && terraform destroy -var-file="../../envs/dev/01-foundation.tfvars"
# Layer 00 (bootstrap) — destroy last, only if decommissioning entirely
```

---

## Cost Estimation (Dev Environment)

| Resource | Monthly Estimate |
|----------|-----------------|
| ECS Fargate (10 tasks, Spot) | ~$15–25 |
| RDS db.t4g.micro | ~$12 |
| ALB | ~$16 + data |
| VPC Endpoints (4 interface) | ~$29 |
| S3 (state + storage) | < $1 |
| CloudWatch | ~$5 |
| ECR | < $1 |
| **Total Dev** | **~$80–90/month** |

> Use Fargate Spot (`use_spot = true`) in dev to save ~60% on compute.
