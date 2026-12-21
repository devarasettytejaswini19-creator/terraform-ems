output "api_id" { value = aws_apigatewayv2_api.http.id }
output "api_endpoint" { value = aws_apigatewayv2_api.http.api_endpoint }
output "cloudfront_domain" { value = aws_cloudfront_distribution.site.domain_name }
output "distribution_arn" { value = aws_cloudfront_distribution.site.arn }
output "distribution_id" { value = aws_cloudfront_distribution.site.id }
