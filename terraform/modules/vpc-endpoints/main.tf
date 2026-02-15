# =============================================================================
# Module: VPC Endpoints
# Provides AWS service access from private subnets without NAT Gateway.
# S3 = Gateway endpoint (free), all others = Interface endpoints (PrivateLink).
# =============================================================================

# -----------------------------------------------------------------------------
# Security Group for Interface Endpoints
# Allows HTTPS (443) inbound from VPC CIDR
# -----------------------------------------------------------------------------
resource "aws_security_group" "endpoints" {
  name_prefix = "${var.project_name}-vpce-"
  description = "Security group for VPC interface endpoints"
  vpc_id      = var.vpc_id

  tags = {
    Name = "${var.project_name}-vpce-sg"
  }

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_vpc_security_group_ingress_rule" "endpoints_https" {
  security_group_id = aws_security_group.endpoints.id
  description       = "HTTPS from VPC"
  from_port         = 443
  to_port           = 443
  ip_protocol       = "tcp"
  cidr_ipv4         = var.vpc_cidr
}

resource "aws_vpc_security_group_egress_rule" "endpoints_all" {
  security_group_id = aws_security_group.endpoints.id
  description       = "All outbound"
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}

# -----------------------------------------------------------------------------
# S3 Gateway Endpoint (FREE — no hourly charge)
# Required for ECR image layer pulls
# -----------------------------------------------------------------------------
resource "aws_vpc_endpoint" "s3" {
  vpc_id            = var.vpc_id
  service_name      = "com.amazonaws.${var.aws_region}.s3"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = [var.private_route_table_id]

  tags = {
    Name = "${var.project_name}-vpce-s3"
  }
}

# -----------------------------------------------------------------------------
# Interface Endpoints (PrivateLink)
# -----------------------------------------------------------------------------
locals {
  interface_endpoints = {
    ecr_api          = "com.amazonaws.${var.aws_region}.ecr.api"
    ecr_dkr          = "com.amazonaws.${var.aws_region}.ecr.dkr"
    logs             = "com.amazonaws.${var.aws_region}.logs"
    secretsmanager   = "com.amazonaws.${var.aws_region}.secretsmanager"
  }
}

resource "aws_vpc_endpoint" "interface" {
  for_each = local.interface_endpoints

  vpc_id              = var.vpc_id
  service_name        = each.value
  vpc_endpoint_type   = "Interface"
  private_dns_enabled = true

  subnet_ids         = var.private_subnet_ids
  security_group_ids = [aws_security_group.endpoints.id]

  tags = {
    Name = "${var.project_name}-vpce-${each.key}"
  }
}
