# =============================================================================
# Layer 04: Compute — ECS Cluster + ALB + 10 Services
# This is the main layer that wires everything together.
# =============================================================================

terraform {
  required_version = ">= 1.14.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  backend "s3" {
    bucket       = "raia-terraform-state-dev-890082436612"
    key          = "layers/04-compute/terraform.tfstate"
    region       = "ap-northeast-1"
    encrypt      = true
    use_lockfile = true
  }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project     = var.project_name
      Environment = var.environment
      ManagedBy   = "terraform"
      Layer       = "04-compute"
    }
  }
}

# -----------------------------------------------------------------------------
# Remote State — read outputs from foundation, data, and ECR layers
# -----------------------------------------------------------------------------
data "terraform_remote_state" "foundation" {
  backend = "s3"
  config = {
    bucket = var.state_bucket_name
    key    = "layers/01-foundation/terraform.tfstate"
    region = var.aws_region
  }
}

data "terraform_remote_state" "data" {
  backend = "s3"
  config = {
    bucket = var.state_bucket_name
    key    = "layers/02-data/terraform.tfstate"
    region = var.aws_region
  }
}

data "terraform_remote_state" "ecr" {
  backend = "s3"
  config = {
    bucket = var.state_bucket_name
    key    = "layers/03-ecr/terraform.tfstate"
    region = var.aws_region
  }
}

# -----------------------------------------------------------------------------
# Local variables for service configurations
# -----------------------------------------------------------------------------
locals {
  # Service definitions with sizing and routing
  services = {
    api = {
      cpu               = 256
      memory            = 512
      container_port    = 8000
      health_check_path = "/api/health"
      path_pattern      = "/api/*"
      priority          = 100
    }
    mainflow = {
      cpu               = 512
      memory            = 1024
      container_port    = 8000
      health_check_path = "/mainflow/health"
      path_pattern      = "/mainflow/*"
      priority          = 110
    }
    agent-evaluation = {
      cpu               = 512
      memory            = 1024
      container_port    = 8000
      health_check_path = "/agentic/health"
      path_pattern      = "/agentic/*"
      priority          = 120
    }
    gateway = {
      cpu               = 256
      memory            = 512
      container_port    = 8000
      health_check_path = "/gateway/health"
      path_pattern      = "/gateway/*"
      priority          = 130
    }
    classification = {
      cpu               = 512
      memory            = 1024
      container_port    = 8000
      health_check_path = "/classification/health"
      path_pattern      = "/classification/*"
      priority          = 140
    }
    regression = {
      cpu               = 512
      memory            = 1024
      container_port    = 8000
      health_check_path = "/regression/health"
      path_pattern      = "/regression/*"
      priority          = 150
    }
    fairness = {
      cpu               = 512
      memory            = 1024
      container_port    = 8000
      health_check_path = "/fairness/health"
      path_pattern      = "/fairness/*"
      priority          = 160
    }
    data-drift = {
      cpu               = 512
      memory            = 1024
      container_port    = 8000
      health_check_path = "/data_drift/health"
      path_pattern      = "/data_drift/*"
      priority          = 170
    }
    what-if = {
      cpu               = 256
      memory            = 512
      container_port    = 8000
      health_check_path = "/what_if/health"
      path_pattern      = "/what_if/*"
      priority          = 180
    }
    frontend = {
      cpu               = 256
      memory            = 512
      container_port    = 3000  # ALB target group port (ECS overrides with actual container port)
      health_check_path = "/api-ui/health"
      path_pattern      = "/*"
      priority          = 999 # Not used — frontend is default action
    }
  }

  # ALB service config (needed for the ALB module)
  alb_services = {
    for k, v in local.services : k => {
      container_port    = v.container_port
      health_check_path = v.health_check_path
      path_pattern      = v.path_pattern
      priority          = v.priority
    }
  }

  # DB credentials secret ARN for services that need it
  db_secret_arn = data.terraform_remote_state.data.outputs.db_credentials_secret_arn

  # S3 file storage bucket ARN
  file_storage_bucket_arn = data.terraform_remote_state.data.outputs.file_storage_bucket_arn

  # Common environment variables for backend services
  common_env_vars = [
    {
      name  = "ENVIRONMENT"
      value = var.environment
    },
    {
      name  = "AWS_REGION"
      value = var.aws_region
    },
    {
      name  = "DB_HOST"
      value = data.terraform_remote_state.data.outputs.db_instance_address
    },
    {
      name  = "DB_NAME"
      value = data.terraform_remote_state.data.outputs.db_name
    },
    {
      name  = "DB_PORT"
      value = "5432"
    },
    {
      name  = "S3_BUCKET"
      value = data.terraform_remote_state.data.outputs.file_storage_bucket_name
    },
    {
      name  = "SECRET_KEY"
      value = var.jwt_secret_key
    },
    {
      name  = "ALGORITHM"
      value = "HS256"
    },
    {
      name  = "ACCESS_TOKEN_EXPIRE_MINUTES"
      value = "240"
    }
  ]

  # DB credentials pulled from Secrets Manager
  db_secrets = [
    {
      name      = "DB_USERNAME"
      valueFrom = "${local.db_secret_arn}:username::"
    },
    {
      name      = "DB_PASSWORD"
      valueFrom = "${local.db_secret_arn}:password::"
    }
  ]
}

# -----------------------------------------------------------------------------
# ECS Cluster
# -----------------------------------------------------------------------------
module "ecs_cluster" {
  source = "../../modules/ecs-cluster"

  project_name              = var.project_name
  enable_container_insights = var.enable_container_insights
  use_spot                  = var.use_spot
  log_retention_days        = var.log_retention_days
}

# -----------------------------------------------------------------------------
# ALB
# -----------------------------------------------------------------------------
module "alb" {
  source = "../../modules/alb"

  project_name          = var.project_name
  environment           = var.environment
  vpc_id                = data.terraform_remote_state.foundation.outputs.vpc_id
  public_subnet_ids     = data.terraform_remote_state.foundation.outputs.public_subnet_ids
  alb_security_group_id = data.terraform_remote_state.foundation.outputs.alb_security_group_id
  default_service       = "frontend"
  services              = local.alb_services
}

# -----------------------------------------------------------------------------
# ECS Services — Backend (9 services)
# Each gets DB credentials + common env vars
# -----------------------------------------------------------------------------
module "backend_services" {
  source   = "../../modules/ecs-service"
  for_each = {
    for k, v in local.services : k => v
    if k != "frontend"
  }

  project_name          = var.project_name
  aws_region            = var.aws_region
  service_name          = each.key
  cluster_arn           = module.ecs_cluster.cluster_arn
  container_image       = "${data.terraform_remote_state.ecr.outputs.repository_urls[each.key]}:${var.image_tag}"
  container_port        = each.value.container_port
  cpu                   = each.value.cpu
  memory                = each.value.memory
  desired_count         = var.desired_count
  health_check_path     = each.value.health_check_path
  private_subnet_ids    = data.terraform_remote_state.foundation.outputs.private_subnet_ids
  ecs_security_group_id = data.terraform_remote_state.foundation.outputs.ecs_security_group_id
  target_group_arn      = module.alb.target_group_arns[each.key]
  environment_variables = local.common_env_vars
  secrets               = local.db_secrets
  secret_arns           = [local.db_secret_arn]
  s3_bucket_arn         = local.file_storage_bucket_arn
  log_retention_days    = var.log_retention_days
}

# -----------------------------------------------------------------------------
# ECS Service — Frontend
# No DB credentials, port 80 (Next.js standalone)
# -----------------------------------------------------------------------------
module "frontend_service" {
  source = "../../modules/ecs-service"

  project_name          = var.project_name
  aws_region            = var.aws_region
  service_name          = "frontend"
  cluster_arn           = module.ecs_cluster.cluster_arn
  container_image       = "${data.terraform_remote_state.ecr.outputs.repository_urls["frontend"]}:${var.image_tag}"
  container_port        = 80
  cpu                   = local.services["frontend"].cpu
  memory                = local.services["frontend"].memory
  desired_count         = var.desired_count
  health_check_path     = local.services["frontend"].health_check_path
  private_subnet_ids    = data.terraform_remote_state.foundation.outputs.private_subnet_ids
  ecs_security_group_id = data.terraform_remote_state.foundation.outputs.ecs_security_group_id
  target_group_arn      = module.alb.target_group_arns["frontend"]
  environment_variables = [
    {
      name  = "ENVIRONMENT"
      value = var.environment
    },
    {
      name  = "NEXT_PUBLIC_API_URL"
      value = "http://${module.alb.alb_dns_name}"
    }
  ]
  log_retention_days = var.log_retention_days
}

# -----------------------------------------------------------------------------
# ECS Task Definition — Database Migration (one-off run-task)
# Uses the API image which already contains Alembic + shared_migrations
# Triggered manually via: aws ecs run-task
# -----------------------------------------------------------------------------
resource "aws_cloudwatch_log_group" "migration" {
  name              = "/aws/ecs/${var.project_name}/migration"
  retention_in_days = var.log_retention_days

  tags = {
    Name = "${var.project_name}-migration-logs"
  }
}

resource "aws_ecs_task_definition" "migration" {
  family                   = "${var.project_name}-migration"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = 256
  memory                   = 512
  execution_role_arn       = module.backend_services["api"].task_execution_role_arn
  task_role_arn            = module.backend_services["api"].task_role_arn

  container_definitions = jsonencode([
    {
      name      = "${var.project_name}-migration"
      image     = "${data.terraform_remote_state.ecr.outputs.repository_urls["api"]}:${var.image_tag}"
      essential = true

      command = [
        "sh", "-c",
        "cat > /tmp/migrate.py << 'EOF'\nimport os, sys\nsys.path.insert(0, '/app')\nfrom urllib.parse import quote_plus\nfrom sqlalchemy import create_engine, text\nfrom shared_migrations.models import Base\nuser = os.environ['DB_USERNAME']\npwd = quote_plus(os.environ['DB_PASSWORD'])\nhost = os.environ['DB_HOST']\nport = os.environ['DB_PORT']\ndb = os.environ['DB_NAME']\nurl = f'postgresql+psycopg2://{user}:{pwd}@{host}:{port}/{db}'\nengine = create_engine(url)\nBase.metadata.create_all(engine)\nprint('Tables created')\nwith engine.connect() as conn:\n    conn.execute(text(\"INSERT INTO plans (id, name, price, user_limit, role_limit, description, status) VALUES (1, 'Free', 0, 10, 5, 'Free tier', true) ON CONFLICT (id) DO NOTHING\"))\n    conn.execute(text(\"INSERT INTO tenants (id, name, mobile_no, domain, status) VALUES (1, 'Default', '0000000000', 'default', true) ON CONFLICT (id) DO NOTHING\"))\n    conn.commit()\nprint('Seed data inserted')\nos.environ['ALEMBIC_DB_URL'] = url.replace('%', '%%')\nfrom alembic.config import Config\nfrom alembic import command as alembic_cmd\ncfg = Config('/app/shared_migrations/alembic.ini')\nalembic_cmd.stamp(cfg, 'head')\nprint('Migration complete!')\nEOF\ncd /app && pip install alembic python-dotenv && python /tmp/migrate.py"
      ]

      environment = local.common_env_vars

      secrets = local.db_secrets

      logConfiguration = {
        logDriver = "awslogs"
        options = {
          "awslogs-group"         = "/aws/ecs/${var.project_name}/migration"
          "awslogs-region"        = var.aws_region
          "awslogs-stream-prefix" = "migration"
        }
      }
    }
  ])

  tags = {
    Name = "${var.project_name}-migration-task"
  }
}

# -----------------------------------------------------------------------------
# Outputs for the migration task
# -----------------------------------------------------------------------------
output "migration_task_definition_arn" {
  description = "ARN of the migration task definition"
  value       = aws_ecs_task_definition.migration.arn
}
