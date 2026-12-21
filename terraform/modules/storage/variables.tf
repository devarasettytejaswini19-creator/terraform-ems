variable "name_prefix" { type = string }
variable "account_id" { type = string }
variable "region" { type = string }

variable "api_url" {
  description = "API Gateway base URL injected into index.html."
  type        = string
}
