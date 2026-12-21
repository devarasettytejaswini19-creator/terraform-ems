variable "aws_region" {
  description = "AWS region to deploy into (Hyderabad)."
  type        = string
  default     = "ap-south-2"
}

variable "project_name" {
  description = "Prefix for resource names. Use a value different from any manually created resources."
  type        = string
  default     = "ems"
}

variable "environment" {
  description = "Environment name (dev, test, prod)."
  type        = string
  default     = "dev"
}

variable "enable_auth" {
  description = "Protect API routes with the Cognito JWT authorizer. The web page needs a sign-in flow before enabling this."
  type        = bool
  default     = false
}

variable "alert_email" {
  description = "Email for CloudWatch alarm notifications. Leave empty to skip the subscription."
  type        = string
  default     = ""
}

variable "lambda_runtime" {
  description = "Lambda runtime."
  type        = string
  default     = "python3.12"
}

variable "log_retention_days" {
  description = "CloudWatch log retention."
  type        = number
  default     = 14
}
