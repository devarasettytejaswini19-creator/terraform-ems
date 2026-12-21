output "bucket_id" { value = aws_s3_bucket.site.id }
output "bucket_arn" { value = aws_s3_bucket.site.arn }
output "bucket_regional_domain_name" { value = aws_s3_bucket.site.bucket_regional_domain_name }
output "table_name" { value = aws_dynamodb_table.employees.name }
output "table_arn" { value = aws_dynamodb_table.employees.arn }
