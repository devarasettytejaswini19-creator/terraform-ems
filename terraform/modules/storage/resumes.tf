resource "aws_s3_bucket" "resumes" {
  bucket = "ems-dev-resumes-299284685432-ap-south-2"
}
resource "aws_s3_bucket_public_access_block" "resumes" {
  bucket                  = aws_s3_bucket.resumes.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}
resource "aws_s3_bucket_server_side_encryption_configuration" "resumes" {
  bucket = aws_s3_bucket.resumes.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}
resource "aws_s3_bucket_cors_configuration" "resumes" {
  bucket = aws_s3_bucket.resumes.id
  cors_rule {
    allowed_methods = ["PUT"]
    allowed_origins = ["https://d2bbektfqagwl0.cloudfront.net"]
    allowed_headers = ["*"]
  }
}
resource "aws_s3_bucket_policy" "resumes" {
  bucket = aws_s3_bucket.resumes.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "LambdaResumeUpload"
      Effect    = "Allow"
      Principal = { AWS = "arn:aws:iam::299284685432:role/ems-dev-lambda-role" }
      Action    = "s3:PutObject"
      Resource  = "${aws_s3_bucket.resumes.arn}/resumes/*"
    }]
  })
}
