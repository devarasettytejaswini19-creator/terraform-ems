# Employee Management System: Infrastructure as Code (Terraform)

Terraform code for the serverless Employee Management System on AWS (region `ap-south-2`, Hyderabad):

CloudFront -> S3 (web app) and API Gateway (HTTP API) -> Lambda -> DynamoDB, with Cognito, CloudWatch and SNS.

## Repository structure

```
terraform/
├── bootstrap/          # one-time: creates the S3 bucket for remote state
├── modules/
│   ├── network/        # CloudFront (+OAC), API Gateway HTTP API, routes, JWT authorizer
│   ├── security/       # Lambda IAM role, S3 bucket policy, Cognito user pool/client/domain
│   ├── compute/        # Lambda function employee-api (+ source in src/) and its log group
│   ├── storage/        # S3 site bucket, index.html, DynamoDB Employees table
│   └── monitoring/     # SNS topic, CloudWatch alarms, dashboard
├── main.tf             # wires the modules together
├── variables.tf        # input variables
├── outputs.tf          # website URL, API URL, Cognito IDs
├── provider.tf  versions.tf  backend.tf
├── backend.hcl.example
└── terraform.tfvars.example
```

## Concepts covered

| Objective | Where |
|---|---|
| Terraform basics | resources, data sources, outputs throughout |
| Variables | root `variables.tf`, per-module `variables.tf`, `terraform.tfvars` |
| Modules | `modules/*`, wired together in root `main.tf` |
| State management | state kept in S3 with versioning and encryption |
| Remote backend | `backend.tf` + `bootstrap/` + `backend.hcl` (S3 native locking) |

## Prerequisites

- Terraform >= 1.10
- AWS CLI configured (`aws configure`) with permissions for S3, DynamoDB, Lambda, API Gateway, CloudFront, Cognito, IAM, CloudWatch, SNS
- Git

Check: `terraform -version` and `aws sts get-caller-identity`

## Deployment instructions

### 1. Create the remote state bucket (once)

```bash
cd terraform/bootstrap
terraform init
terraform apply
# note the output: state_bucket = "ems-tfstate-<account-id>-ap-south-2"
```

### 2. Configure the backend and variables

```bash
cd ..
cp backend.hcl.example backend.hcl            # put your state bucket name in `bucket`
cp terraform.tfvars.example terraform.tfvars  # adjust values if needed
```

Set `project_name` to something different from names of any resources you created manually in the console, otherwise names can clash. Delete the manual resources first, or pick a new `project_name`.

### 3. Initialise, plan, apply

```bash
terraform init -backend-config=backend.hcl
terraform fmt -recursive
terraform validate
terraform plan -out=tfplan
terraform apply tfplan
```

### 4. Test

```bash
terraform output website_url          # open in browser (CloudFront can take a few minutes to deploy)
API=$(terraform output -raw api_endpoint)
curl -X POST $API/employees -H "Content-Type: application/json" \
     -d '{"empId":"E001","name":"Asha","department":"IT","role":"Engineer"}'
curl $API/employees
```

A second POST with the same `empId` returns `409`.

### 5. Optional: enable Cognito login on the API

1. Set `enable_auth = true` in `terraform.tfvars` and apply.
2. Create a user: `aws cognito-idp admin-create-user --user-pool-id $(terraform output -raw cognito_user_pool_id) --username you@example.com --region ap-south-2`
3. The web page needs a sign-in flow that sends the Cognito ID token as the `Authorization` header before the API will accept its calls.

### 6. Alerts (optional)

Set `alert_email = "you@example.com"` and apply, then confirm the subscription email from SNS.

### 7. Destroy

```bash
terraform destroy
```

The bootstrap bucket has `prevent_destroy`; remove it manually only when you no longer need the state.

## Updating the web page

Edit `modules/storage/index.html.tpl` and run `terraform apply`. The S3 object is replaced automatically. Run a CloudFront invalidation if you do not see the change:
`aws cloudfront create-invalidation --distribution-id <ID> --paths "/*"`

## Submit as a Git repository

```bash
cd terraform
git init
git add .
git commit -m "Terraform for Employee Management System"
git branch -M main
git remote add origin https://github.com/Tejaswini19/terraform-ems.git
git push -u origin main
```
