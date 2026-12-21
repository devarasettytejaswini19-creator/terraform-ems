# ---------- S3 bucket for the static web app (private, served via CloudFront) ----------
resource "aws_s3_bucket" "site" {
  bucket        = "${var.name_prefix}-site-${var.account_id}-${var.region}"
  force_destroy = true
}

resource "aws_s3_bucket_public_access_block" "site" {
  bucket                  = aws_s3_bucket.site.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_ownership_controls" "site" {
  bucket = aws_s3_bucket.site.id
  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_versioning" "site" {
  bucket = aws_s3_bucket.site.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "site" {
  bucket = aws_s3_bucket.site.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

locals {
  index_html = templatefile("${path.module}/index.html.tpl", {
    api_url        = var.api_url
    cognito_domain = var.cognito_domain
    client_id      = var.cognito_client_id
  })
}

resource "aws_s3_object" "index" {
  bucket       = aws_s3_bucket.site.id
  key          = "index.html"
  content      = local.index_html
  content_type = "text/html"
  etag         = md5(local.index_html)
}

# ---------- DynamoDB ----------
resource "aws_dynamodb_table" "employees" {
  name         = "${var.name_prefix}-Employees"
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "empId"

  attribute {
    name = "empId"
    type = "S"
  }

  point_in_time_recovery {
    enabled = true
  }

  server_side_encryption {
    enabled = true
  }
}
