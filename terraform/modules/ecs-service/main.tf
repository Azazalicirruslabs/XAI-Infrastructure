# =============================================================================
# Module: ECS Service (Reusable)
# Called once per service. Creates task definition, ECS service, IAM roles,
# and CloudWatch log group.
# =============================================================================

# -----------------------------------------------------------------------------
# CloudWatch Log Group for this service
# -----------------------------------------------------------------------------
resource "aws_cloudwatch_log_group" "service" {
  name              = "/aws/ecs/${var.project_name}/${var.service_name}"
  retention_in_days = var.log_retention_days

  tags = {
    Name    = "${var.project_name}-${var.service_name}-logs"
    Service = var.service_name
  }
}

# -----------------------------------------------------------------------------
# IAM: Task Execution Role (for ECS agent — pull images, push logs, read secrets)
# -----------------------------------------------------------------------------
resource "aws_iam_role" "task_execution" {
  name = "${var.project_name}-${var.service_name}-exec-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action = "sts:AssumeRole"
      Effect = "Allow"
      Principal = {
        Service = "ecs-tasks.amazonaws.com"
      }
    }]
  })

  tags = {
    Name    = "${var.project_name}-${var.service_name}-exec-role"
    Service = var.service_name
  }
}

resource "aws_iam_role_policy_attachment" "task_execution" {
  role       = aws_iam_role.task_execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

# Allow reading secrets from Secrets Manager
resource "aws_iam_role_policy" "task_execution_secrets" {
  count = length(var.secret_arns) > 0 ? 1 : 0

  name = "${var.project_name}-${var.service_name}-secrets-policy"
  role = aws_iam_role.task_execution.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = [
        "secretsmanager:GetSecretValue"
      ]
      Resource = var.secret_arns
    }]
  })
}

# -----------------------------------------------------------------------------
# IAM: Task Role (for the application itself — S3 access, etc.)
# -----------------------------------------------------------------------------
resource "aws_iam_role" "task" {
  name = "${var.project_name}-${var.service_name}-task-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action = "sts:AssumeRole"
      Effect = "Allow"
      Principal = {
        Service = "ecs-tasks.amazonaws.com"
      }
    }]
  })

  tags = {
    Name    = "${var.project_name}-${var.service_name}-task-role"
    Service = var.service_name
  }
}

# S3 access for services that need file storage
resource "aws_iam_role_policy" "task_s3" {
  count = var.s3_bucket_arn != "" ? 1 : 0

  name = "${var.project_name}-${var.service_name}-s3-policy"
  role = aws_iam_role.task.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = [
        "s3:GetObject",
        "s3:PutObject",
        "s3:DeleteObject",
        "s3:ListBucket"
      ]
      Resource = [
        var.s3_bucket_arn,
        "${var.s3_bucket_arn}/*"
      ]
    }]
  })
}

# -----------------------------------------------------------------------------
# ECS Task Definition
# -----------------------------------------------------------------------------
resource "aws_ecs_task_definition" "service" {
  family                   = "${var.project_name}-${var.service_name}"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = var.cpu
  memory                   = var.memory
  execution_role_arn       = aws_iam_role.task_execution.arn
  task_role_arn            = aws_iam_role.task.arn

  container_definitions = jsonencode([
    {
      name      = "${var.project_name}-${var.service_name}"
      image     = var.container_image
      essential = true

      portMappings = [
        {
          containerPort = var.container_port
          protocol      = "tcp"
        }
      ]

      environment = var.environment_variables

      secrets = var.secrets

      logConfiguration = {
        logDriver = "awslogs"
        options = {
          "awslogs-group"         = aws_cloudwatch_log_group.service.name
          "awslogs-region"        = var.aws_region
          "awslogs-stream-prefix" = var.service_name
        }
      }

      healthCheck = {
        command     = ["CMD-SHELL", "curl -f http://localhost:${var.container_port}${var.health_check_path} || exit 1"]
        interval    = 30
        timeout     = 5
        retries     = 3
        startPeriod = 60
      }
    }
  ])

  tags = {
    Name    = "${var.project_name}-${var.service_name}-task"
    Service = var.service_name
  }
}

# -----------------------------------------------------------------------------
# ECS Service
# -----------------------------------------------------------------------------
resource "aws_ecs_service" "service" {
  name            = "${var.project_name}-${var.service_name}"
  cluster         = var.cluster_arn
  task_definition = aws_ecs_task_definition.service.arn
  desired_count   = var.desired_count
  launch_type     = "FARGATE"

  # Required for new deployments — uses latest task definition
  force_new_deployment = true

  network_configuration {
    subnets          = var.private_subnet_ids
    security_groups  = [var.ecs_security_group_id]
    assign_public_ip = false
  }

  load_balancer {
    target_group_arn = var.target_group_arn
    container_name   = "${var.project_name}-${var.service_name}"
    container_port   = var.container_port
  }

  deployment_circuit_breaker {
    enable   = true
    rollback = true
  }

  deployment_maximum_percent         = 200
  deployment_minimum_healthy_percent = 100

  # Ignore changes to desired_count (managed by auto-scaling) and task_definition (managed by CI/CD)
  lifecycle {
    ignore_changes = [desired_count, task_definition]
  }

  tags = {
    Name    = "${var.project_name}-${var.service_name}-service"
    Service = var.service_name
  }
}
