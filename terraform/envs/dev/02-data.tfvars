aws_region        = "ap-northeast-1"
project_name      = "raia-dev"
environment       = "dev"
state_bucket_name = "raia-terraform-state-dev-890082436612"

rds_instance_class        = "db.t4g.micro"
rds_allocated_storage     = 20
rds_max_allocated_storage = 50
db_name                   = "raia"
db_username               = "raia_admin"
rds_multi_az              = false
rds_backup_retention      = 7
