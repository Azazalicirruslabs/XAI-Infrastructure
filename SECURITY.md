# Security Policy — RAIA Infrastructure

## Version Verification

```
Web Search Results — February 14, 2026:
- Terraform CLI: v1.14.5 (released Feb 11, 2026)
- AWS Provider: v6.32.0 (released Feb 11, 2026)
- S3 Native Locking: Stable since Terraform 1.12
- Sources: github.com/hashicorp/terraform, registry.terraform.io
```

---

## Encryption

### At Rest
| Resource | Encryption | Details |
|----------|-----------|---------|
| S3 State Bucket | ✅ KMS (SSE-S3) | `aws:kms` with bucket key |
| S3 File Storage | ✅ KMS (SSE-S3) | `aws:kms` with bucket key |
| RDS PostgreSQL | ✅ AES-256 | `storage_encrypted = true` |
| ECR Repositories | ✅ AES-256 | Default ECR encryption |
| Secrets Manager | ✅ KMS | AWS-managed key |
| State Backend | ✅ `encrypt = true` | Server-side encryption |

### In Transit
| Connection | Encryption | Details |
|------------|-----------|---------|
| ALB → ECS (internal) | HTTP | Internal VPC traffic only |
| Internet → ALB | HTTP/HTTPS | HTTPS available with ACM cert (not yet configured) |
| VPC Endpoints | ✅ TLS | All PrivateLink traffic uses TLS |
| ECS → RDS | ✅ TLS | PostgreSQL `sslmode=require` (configurable) |

> **Recommendation:** Add ACM certificate + HTTPS listener before production use.

---

## Network Security

### Architecture
```
Internet ──→ ALB (public subnets) ──→ ECS tasks (private subnets) ──→ RDS (private)
                                           │
                                      VPC Endpoints ──→ AWS Services
                                      (no NAT gateway)
```

### Security Groups (Least Privilege)

| Security Group | Inbound | Outbound |
|---------------|---------|----------|
| **ALB** | 80, 443 from `0.0.0.0/0` | All TCP to ECS SG only |
| **ECS Tasks** | All TCP from ALB SG only | All (VPC endpoints, RDS, inter-service) |
| **RDS** | 5432 from ECS SG only | All |
| **VPC Endpoints** | 443 from VPC CIDR | All |

### Private Networking
- ✅ ECS tasks: `assign_public_ip = false`
- ✅ RDS: `publicly_accessible = false`
- ✅ S3 buckets: All public access blocked
- ✅ No NAT Gateway — VPC endpoints for AWS service access
- ✅ DNS hostnames enabled for VPC endpoint resolution

### VPC Endpoints (5 total)
| Endpoint | Type | Cost |
|----------|------|------|
| S3 | Gateway | **Free** |
| ECR API | Interface (PrivateLink) | ~$7.20/month |
| ECR DKR | Interface (PrivateLink) | ~$7.20/month |
| CloudWatch Logs | Interface (PrivateLink) | ~$7.20/month |
| Secrets Manager | Interface (PrivateLink) | ~$7.20/month |

---

## IAM (Least Privilege)

### Per-Service Roles (not shared)
Each of the 10 ECS services gets its own:
1. **Task Execution Role** — Used by the ECS agent
   - Pulls images from ECR
   - Pushes logs to CloudWatch
   - Reads secrets from Secrets Manager (if configured)
2. **Task Role** — Used by the application
   - S3 read/write (if configured)
   - No other AWS API access by default

### State Backend IAM
Required S3 permissions for Terraform users:
```json
{
  "Effect": "Allow",
  "Action": [
    "s3:GetObject",
    "s3:PutObject",
    "s3:DeleteObject"
  ],
  "Resource": [
    "arn:aws:s3:::raia-terraform-state-dev/layers/*/terraform.tfstate",
    "arn:aws:s3:::raia-terraform-state-dev/layers/*/terraform.tfstate.tflock"
  ]
}
```

---

## Secrets Management

| Secret | Storage | Access |
|--------|---------|--------|
| DB master password | Secrets Manager | ECS execution role |
| DB username | Secrets Manager | ECS execution role |
| DB host/port/name | Secrets Manager + env vars | ECS task |

### Secret Injection Flow
```
Secrets Manager ──→ ECS Task Definition (secrets block) ──→ Container env vars
                    ↑ Execution role reads at task launch
```

**Practices:**
- ✅ Passwords auto-generated (32 chars, special chars)
- ✅ Secrets are not in `.tfvars` or state (only ARN references)
- ✅ Dev secrets: 0-day recovery window (fast iteration)
- ✅ Prod secrets: 30-day recovery window (accidental deletion protection)

---

## Access Control

### Environment Isolation
- Separate state files per layer, per environment
- Separate S3 state buckets per environment
- Naming convention: `raia-{env}-{resource}`

### Recommended Controls (Post-Deploy)
- [ ] Enable AWS CloudTrail for API audit logging
- [ ] Enable AWS Config for compliance monitoring
- [ ] Enable AWS GuardDuty for threat detection
- [ ] Set up AWS WAF on ALB for web application firewall
- [ ] Configure VPC Flow Logs for network monitoring
- [ ] Enable MFA for all IAM users
- [ ] Use AWS SSO for team access (not IAM users)

---

## Vulnerability Scanning
- ✅ ECR: `scan_on_push = true` — scans every image push
- Recommendation: Review ECR scan findings weekly

---

## Incident Response Checklist

1. **Identify** — CloudWatch alarm triggers SNS notification
2. **Contain** — Scale down affected ECS service to 0
3. **Investigate** — Check CloudWatch Logs for the service
4. **Remediate** — Fix and push new image, scale back up
5. **Review** — Post-incident review, update runbook
