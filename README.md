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

The workflow at `.github/workflows/publish-ecr.yml` runs on pushes to `main` and has two dependent jobs:

1. **CI (`ci`)** checks out the source, runs `go test ./...`, then authenticates to AWS using GitHub OIDC, builds the Docker image, and pushes `latest` and a commit-SHA tag to ECR.
2. **CD (`cd`)** declares `needs: ci`, so GitHub Actions skips it unless CI succeeds. It packages `appspec.yml` and `scripts/deploy.sh` as a CodeDeploy revision, uploads it to S3 under `cloud-project/<commit-sha>.zip`, creates the deployment, and waits for it to complete.
3. On EC2, the `AfterInstall` hook logs in to ECR using the instance profile, pulls `latest`, removes the existing `cloud-project` container, and starts the new container on port `8080`.

The image is pulled before the existing container is removed. Replacing the container causes a brief interruption while the new container starts.

### GitHub Actions repository variables

Configure these under **Repository Settings → Secrets and variables → Actions → Variables**:

| Variable | Description |
| --- | --- |
| `AWS_REGION` | AWS region containing the ECR repository, CodeDeploy resources, and deployment bucket |
| `AWS_ROLE_ARN` | ARN of the IAM role that GitHub Actions assumes through OIDC |
| `ECR_REPOSITORY` | Name of the ECR repository (not its full URI) |
| `CODEDEPLOY_APPLICATION_NAME` | CodeDeploy application name |
| `CODEDEPLOY_DEPLOYMENT_GROUP_NAME` | CodeDeploy deployment group targeting the EC2 instance |
| `CODEDEPLOY_BUCKET` | S3 bucket for CodeDeploy revision bundles |

### AWS setup

1. **Create the GitHub OIDC provider** in IAM if it does not already exist. Its provider URL is `https://token.actions.githubusercontent.com` and its audience is `sts.amazonaws.com`.
2. **Create the GitHub Actions IAM role** with a trust policy restricted to this repository's `main` branch. Replace `<AWS_ACCOUNT_ID>` with your account ID:

   ```json
   {
     "Version": "2012-10-17",
     "Statement": [
       {
         "Effect": "Allow",
         "Principal": {
           "Federated": "arn:aws:iam::<AWS_ACCOUNT_ID>:oidc-provider/token.actions.githubusercontent.com"
         },
         "Action": "sts:AssumeRoleWithWebIdentity",
         "Condition": {
           "StringEquals": {
             "token.actions.githubusercontent.com:aud": "sts.amazonaws.com",
             "token.actions.githubusercontent.com:sub": "repo:tamim-cste/cloud-project:ref:refs/heads/main"
           }
         }
       }
     ]
   }
   ```

3. **Grant that role deployment permissions.** It needs ECR authentication and image-push actions for the target repository, `s3:PutObject` for `cloud-project/*` in the deployment bucket, and CodeDeploy permissions to create and inspect deployments for the application and deployment group. Scope resource-level permissions to the intended resources where supported.
4. **Create the ECR repository.**
5. **Create a CodeDeploy application** for EC2/on-premises instances and a deployment group that selects the target EC2 instance (for example, using instance tags). Configure the deployment group's service role as required by CodeDeploy.
6. **Prepare the EC2 instance:**
   - Install and start the CodeDeploy agent.
   - Install Docker and the AWS CLI.
   - Attach an instance profile that allows ECR image pulls and read access to the S3 deployment bucket.
   - Ensure the instance can reach AWS services and ECR.
   - Allow inbound TCP port `8080` in the instance security group if the app should be reachable directly.
7. Set the GitHub Actions variables listed above. The deployment bucket should be in the same AWS region as the deployment.

## Project structure

```text
.
├── .github/workflows/publish-ecr.yml  # Build, publish, and deploy workflow
├── appspec.yml                        # CodeDeploy lifecycle hook configuration
├── main.go                            # HTTP server and embedded page routing
├── main_test.go                       # Route tests
├── scripts/deploy.sh                  # Pulls the image and replaces the container
├── templates/index.html               # Home page
├── templates/status.html              # Status page
├── Dockerfile                         # Multi-stage Docker build
└── go.mod                             # Go module definition
```
