aws_region   = "ap-northeast-1"
project_name = "raia-dev"
environment  = "dev"

vpc_cidr           = "196.0.0.0/16"
availability_zones = ["ap-northeast-1a", "ap-northeast-1c"]

# /24 subnets = 256 IPs (251 usable after AWS reserves 5)
public_subnet_cidrs  = ["196.0.1.0/24", "196.0.2.0/24"]
private_subnet_cidrs = ["196.0.10.0/24", "196.0.11.0/24"]

enable_flow_logs = false
