output "db_instance_endpoint" {
  description = "RDS endpoint"
  value       = module.rds.db_instance_endpoint
}

output "db_instance_address" {
  description = "RDS hostname"
  value       = module.rds.db_instance_address
}

output "db_name" {
  description = "Database name"
  value       = module.rds.db_name
}

output "db_username" {
  description = "Database username"
  value       = module.rds.db_username
}

output "db_credentials_secret_arn" {
  description = "Secrets Manager secret ARN for DB credentials"
  value       = module.rds.db_credentials_secret_arn
}

output "file_storage_bucket_name" {
  description = "S3 file storage bucket name"
  value       = aws_s3_bucket.file_storage.id
}

output "file_storage_bucket_arn" {
  description = "S3 file storage bucket ARN"
  value       = aws_s3_bucket.file_storage.arn
}
