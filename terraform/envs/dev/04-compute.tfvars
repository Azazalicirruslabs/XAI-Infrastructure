aws_region        = "ap-northeast-1"
project_name      = "raia-dev"
environment       = "dev"
state_bucket_name = "raia-terraform-state-dev-890082436612"

image_tag     = "latest"
desired_count = 1

enable_container_insights = true
use_spot                  = true # Save costs in dev
log_retention_days        = 14
