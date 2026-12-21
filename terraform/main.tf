data "aws_caller_identity" "current" {}

locals {
  name_prefix = "${var.project_name}-${var.environment}"
  account_id  = data.aws_caller_identity.current.account_id
}

# Storage: S3 site bucket + DynamoDB Employees table + index.html
module "storage" {
  cognito_domain    = module.security.cognito_domain
  cognito_client_id = module.security.cognito_client_id
  source = "./modules/storage"

  name_prefix = local.name_prefix
  account_id  = local.account_id
  region      = var.aws_region
  api_url     = module.network.api_endpoint
}

# Security: Lambda IAM role, Cognito, S3 bucket policy for CloudFront
module "security" {
  source = "./modules/security"

  name_prefix       = local.name_prefix
  account_id        = local.account_id
  region            = var.aws_region
  table_arn         = module.storage.table_arn
  bucket_id         = module.storage.bucket_id
  bucket_arn        = module.storage.bucket_arn
  cloudfront_arn    = module.network.distribution_arn
  cloudfront_domain = module.network.cloudfront_domain
}

# Compute: Lambda employee-api
module "compute" {
  source = "./modules/compute"

  name_prefix        = local.name_prefix
  role_arn           = module.security.lambda_role_arn
  table_name         = module.storage.table_name
  runtime            = var.lambda_runtime
  log_retention_days = var.log_retention_days
}

# Network: API Gateway HTTP API + CloudFront
module "network" {
  source = "./modules/network"

  name_prefix            = local.name_prefix
  bucket_regional_domain = module.storage.bucket_regional_domain_name
  lambda_invoke_arn      = module.compute.invoke_arn
  lambda_function_name   = module.compute.function_name
  enable_auth            = var.enable_auth
  cognito_issuer         = module.security.cognito_issuer
  cognito_client_id      = module.security.cognito_client_id
  log_retention_days     = var.log_retention_days
}

# Monitoring: alarms, SNS, dashboard
module "monitoring" {
  source = "./modules/monitoring"

  name_prefix          = local.name_prefix
  region               = var.aws_region
  lambda_function_name = module.compute.function_name
  api_id               = module.network.api_id
  table_name           = module.storage.table_name
  alert_email          = var.alert_email
}
