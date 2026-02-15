aws_region   = "ap-northeast-1"
project_name = "raia-dev"
environment  = "dev"

service_names = [
  "api",
  "mainflow",
  "agent-evaluation",
  "gateway",
  "classification",
  "regression",
  "fairness",
  "data-drift",
  "what-if",
  "frontend"
]

image_retention_count = 10
