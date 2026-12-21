variable "name_prefix" { type = string }
variable "region" { type = string }
variable "lambda_function_name" { type = string }
variable "api_id" { type = string }
variable "table_name" { type = string }

variable "alert_email" {
  type    = string
  default = ""
}
