# Cloud Project

A lightweight Go web application packaged as a Docker image and deployed to Amazon EC2 with AWS CodeDeploy. GitHub Actions builds and publishes the image to Amazon ECR, then starts a CodeDeploy deployment using GitHub's OIDC federation to access AWS.

## Features

- Responsive home and status pages with a blue theme.
- Project status page at `/status`, featuring a Bangladesh flag and a Victory Day 2026 heading.
- Docker image built from a minimal, multi-stage Go build.
- Automated image publishing and EC2 deployment on pushes to `main`.
- AWS authentication from GitHub Actions through OIDC; no long-lived AWS access keys are stored in GitHub.

## Application routes

| Path | Description |
| --- | --- |
| `/` | Home page |
| `/status` | Victory Day 2026 page with an informational app status |

The status page confirms the app can serve an HTTP page. It does not check the health of AWS services or other dependencies.

## Run locally

Requirements: Go 1.22 or later.

```bash
go run .
```

Open [http://localhost:8080](http://localhost:8080). Run the tests with:

```bash
go test ./...
```

## Build and run with Docker

Requirements: Docker.

```bash
docker build -t cloud-project:local .
docker run --rm -p 8080:8080 cloud-project:local
```

The app listens on port `8080` inside the container.

## CI/CD deployment

The workflow at `.github/workflows/publish-ecr.yml` runs on pushes to `main` and deploys with a CodeDeploy **blue/green** deployment to an EC2 Auto Scaling group behind an Application Load Balancer. The infrastructure (ALB, target group, launch template, Auto Scaling group, CodeDeploy deployment group, SSM parameter) is managed by Terraform in a separate project.

1. **CI** runs `go test ./...`, builds the image, and pushes it to ECR as `sha-<full commit SHA>` (plus `latest`). Trivy then scans the image. A failed test or scan stops the pipeline before anything is deployed.
2. **CD** runs only after CI succeeds, one run at a time:
   1. Renders `scripts/user-data.sh` and, if it changed, publishes it as a new version of the launch template. CodeDeploy launches the green instances from this template.
   2. Writes the new image tag to the SSM parameter (`IMAGE_TAG_PARAMETER`). This parameter is the single source of truth for which image instances run.
   3. Uploads `appspec.yml` and `scripts/` to S3 as a CodeDeploy revision and starts the deployment.
3. **CodeDeploy** copies the current Auto Scaling group into a new (green) group. On each green instance:
   - user data installs Docker, the AWS CLI and the CodeDeploy agent, and starts the container from the tag in SSM;
   - the `AfterInstall` hook (`scripts/deploy.sh`) reads the tag from SSM, pulls the image and runs it on port `80`;
   - the `ValidateService` hook (`scripts/validate.sh`) checks that the app answers on port `80`.

   CodeDeploy then moves the target group to the green instances and terminates the blue ones after 5 minutes.
4. If the deployment fails, traffic stays on (or returns to) the blue instances, and the workflow restores the previous tag in SSM.

To roll back to an earlier commit, re-run that commit's workflow run: it writes that commit's tag to SSM and deploys it.

### GitHub Actions repository variables

Configure these under **Repository Settings → Secrets and variables → Actions → Variables**:

| Variable | Description |
| --- | --- |
| `AWS_REGION` | AWS region containing the ECR repository, CodeDeploy resources, and deployment bucket |
| `AWS_ROLE_ARN` | ARN of the IAM role that GitHub Actions assumes through OIDC |
| `ECR_REPOSITORY` | Name of the ECR repository (not its full URI) |
| `CODEDEPLOY_APPLICATION_NAME` | CodeDeploy application name |
| `CODEDEPLOY_DEPLOYMENT_GROUP_NAME` | CodeDeploy blue/green deployment group for the Auto Scaling group |
| `CODEDEPLOY_BUCKET` | S3 bucket for CodeDeploy revision bundles |
| `IMAGE_TAG_PARAMETER` | SSM parameter that stores the deployed image tag (`terraform output -raw image_tag_parameter_name`) |
| `LAUNCH_TEMPLATE_ID` | Launch template used by the Auto Scaling group (`terraform output -raw launch_template_id`) |

### AWS setup

The AWS resources (GitHub OIDC provider and role, ECR repository, S3 bucket, ALB, launch template, Auto Scaling group, CodeDeploy application and blue/green deployment group, SSM image-tag parameter) are created by the Terraform project. Set the repository variables above from its outputs:

```sh
terraform output -raw github_action_role_arn
terraform output -raw codedeploy_bucket_name
terraform output -raw image_tag_parameter_name
terraform output -raw launch_template_id
```

The app is served through the load balancer at `terraform output -raw http_url`. Instances accept HTTP on port `80` only from the load balancer.

## Project structure

```text
.
├── .github/workflows/publish-ecr.yml  # Build, publish, and deploy workflow
├── appspec.yml                        # CodeDeploy lifecycle hook configuration
├── main.go                            # HTTP server and embedded page routing
├── main_test.go                       # Route tests
├── scripts/deploy.sh                  # AfterInstall: runs the image tag stored in SSM
├── scripts/validate.sh                # ValidateService: checks the app answers on port 80
├── scripts/user-data.sh               # Launch template user data for new instances
├── templates/index.html               # Home page
├── templates/status.html              # Status page
├── Dockerfile                         # Multi-stage Docker build
└── go.mod                             # Go module definition
```
