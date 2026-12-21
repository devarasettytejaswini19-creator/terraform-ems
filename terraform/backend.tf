# Remote backend: S3 bucket created by ./bootstrap.
# Values are supplied at init time:  terraform init -backend-config=backend.hcl
terraform {
  backend "s3" {}
}
