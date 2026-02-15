aws_region        = "ap-northeast-1"
project_name      = "raia-dev"
environment       = "dev"
state_bucket_name = "raia-terraform-state-dev-890082436612"

alert_email       = "azazali1706@gmail.com"  # Set your email to receive alerts
cpu_threshold     = 80
memory_threshold  = 80
alb_5xx_threshold = 10
