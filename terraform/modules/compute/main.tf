data "archive_file" "lambda" {
  type        = "zip"
  source_dir  = "${path.module}/src"
  output_path = "${path.module}/build/employee-api.zip"
}

locals {
  function_name = "${var.name_prefix}-employee-api"
}

resource "aws_cloudwatch_log_group" "lambda" {
  name              = "/aws/lambda/${local.function_name}"
  retention_in_days = var.log_retention_days
}

resource "aws_lambda_function" "employee_api" {
  function_name    = local.function_name
  role             = var.role_arn
  runtime          = var.runtime
  handler          = "app.handler"
  filename         = data.archive_file.lambda.output_path
  source_code_hash = data.archive_file.lambda.output_base64sha256
  timeout          = 10
  memory_size      = 128

  environment {
    variables = {
      TABLE_NAME = var.table_name
      RESUME_BUCKET = "ems-dev-resumes-299284685432-ap-south-2"
    }
  }

  depends_on = [aws_cloudwatch_log_group.lambda]
}
