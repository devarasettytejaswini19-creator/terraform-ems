# Cloud-Based Employee Management System 2.0

A serverless, role-based employee management web app on AWS, provisioned with Terraform.

> The live deployment has been removed to avoid charges.

## Architecture

```text
Browser -> CloudFront -> S3 (web page)
Browser -> Cognito (register and sign in)
Browser -> API Gateway (JWT authorizer) -> Lambda -> DynamoDB
Browser -> S3 resume bucket (presigned upload URL)
Lambda and API Gateway -> CloudWatch (logs, alarms, dashboard)
```

## Features

| Role | Features |
|---|---|
| Employee | Register, sign in, edit profile, upload resume, apply for leave |
| Manager | View employees, approve or reject leave, dashboard report |
| Admin | Add, update and delete employee records, audit log, report |

Monitoring is provided by a CloudWatch dashboard and alarms.

## Security

- API routes require a Cognito token, and the Lambda checks the user's group.
- New users without a group are treated as Employee.
- The resume bucket is private. Uploads use URLs that expire after 5 minutes.

## Deploy

Requirements: Terraform, the AWS CLI and an AWS account. Deploying can cost money.

1. In the Terraform files, replace the hard-coded account ID, resume bucket name and CloudFront URL with your own. The CloudFront URL is known only after the first apply, so update it and apply again.
2. Create an S3 bucket for Terraform state.
3. From the `terraform` folder:

```bash
terraform init \
  -backend-config="bucket=YOUR_STATE_BUCKET" \
  -backend-config="key=employee-management/dev/terraform.tfstate" \
  -backend-config="region=ap-south-2"
terraform plan
terraform apply
```

4. Add your Manager and Admin users to their Cognito groups.

To remove everything, empty the site and resume buckets, run `terraform destroy`, and delete the state bucket only after that succeeds.

## Known limitations

- Admin user management code is included but untested. It needs Cognito permissions added to the Lambda role.
- Uploaded resumes cannot be viewed or downloaded from the web page.
- A resume is marked as uploaded when the upload link is issued, not when the file arrives.
- Admin password sign-in is enabled for command-line testing and should be disabled for production.
- Reports and audit logs scan the whole DynamoDB table, which suits only small data sets.
