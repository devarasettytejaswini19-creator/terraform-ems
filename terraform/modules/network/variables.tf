variable "name_prefix" { type = string }
variable "bucket_regional_domain" { type = string }
variable "lambda_invoke_arn" { type = string }
variable "lambda_function_name" { type = string }
variable "enable_auth" { type = bool }
variable "cognito_issuer" { type = string }
variable "cognito_client_id" { type = string }
variable "log_retention_days" { type = number }
