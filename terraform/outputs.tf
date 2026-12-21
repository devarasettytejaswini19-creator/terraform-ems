output "website_url" {
  description = "CloudFront URL of the web app."
  value       = "https://${module.network.cloudfront_domain}"
}

output "api_endpoint" {
  description = "API Gateway base URL."
  value       = module.network.api_endpoint
}

output "dynamodb_table" {
  value = module.storage.table_name
}

output "cognito_user_pool_id" {
  value = module.security.cognito_user_pool_id
}

output "cognito_client_id" {
  value = module.security.cognito_client_id
}

output "cognito_domain" {
  value = module.security.cognito_domain
}
