# Cloud Project

A lightweight Go web application packaged as a Docker image and deployed to an Amazon EC2 Auto Scaling group. GitHub Actions builds and publishes the image to Amazon ECR, then rolls it out by scaling the group up by one and back down, using GitHub's OIDC federation to access AWS.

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

The workflow at `.github/workflows/publish-ecr.yml` runs on pushes to `main` and deploys to an EC2 Auto Scaling group behind an Application Load Balancer, without CodeDeploy. The infrastructure (ALB, target group, launch template, Auto Scaling group, IAM) is managed by Terraform in a separate project.

1. **CI** runs `go test ./...`, builds the image, and pushes it to ECR as `sha-<full commit SHA>` (plus `latest`). A failed test stops the pipeline before anything is deployed.
2. **CD** runs only after CI succeeds, one run at a time:
   1. Reads the group's launch template, current version, capacity, instances and target group.
   2. Renders `scripts/user-data.sh` with the new image tag and publishes it as a new launch template version. Each version runs exactly one image.
   3. Points the group at the new version (raising max size by one if needed).
   4. For each running instance: **scales up by 1**, waits (up to 15 minutes) until the new instance is `InService` and healthy in the target group, then **scales down by 1** by terminating that old instance. The load balancer drains the old instance first. With one instance this is a single up/down cycle, and the old instance serves until its replacement is healthy.
   5. Makes the new version the launch template's default and restores max size.
3. If a new instance does not become healthy, or the run is cancelled, the workflow points the group back at the previous version, terminates the unhealthy new instance and restores the desired capacity. The old instance is never touched before its replacement is healthy.

Later scale-outs and health replacements launch the version the group points at, so they run the image that is serving.

To roll back to an earlier commit, re-run that commit's workflow run: it creates a launch template version with that commit's tag and rolls it out the same way.

### GitHub Actions repository variables

Configure these under **Repository Settings → Secrets and variables → Actions → Variables**:

| Variable | Description |
| --- | --- |
| `AWS_REGION` | AWS region containing the ECR repository and Auto Scaling group |
| `AWS_ROLE_ARN` | ARN of the IAM role that GitHub Actions assumes through OIDC |
| `ECR_REPOSITORY` | Name of the ECR repository (not its full URI) |
| `ASG_NAME` | Name of the Auto Scaling group to deploy to (`terraform output -raw asg_name`) |

### AWS setup

The AWS resources are created by the Terraform project. The deployment expects:

- The Auto Scaling group uses a launch template, is attached to the ALB target group, and has `health_check_type = "ELB"`.
- Terraform ignores the group's launch template version and desired capacity (`lifecycle { ignore_changes = [launch_template, desired_capacity] }`) and the launch template's user data, since each deployment changes them.
- The GitHub Actions role (`github_deploy` policy) can call `autoscaling:DescribeAutoScalingGroups`, `autoscaling:UpdateAutoScalingGroup`, `autoscaling:SetDesiredCapacity`, `autoscaling:TerminateInstanceInAutoScalingGroup`, `elasticloadbalancing:DescribeTargetHealth`, `ec2:CreateLaunchTemplateVersion`, `ec2:DescribeLaunchTemplateVersions`, `ec2:ModifyLaunchTemplate`, `ec2:RunInstances` and `ec2:CreateTags` (only with this launch template), and `iam:PassRole` for the instance role.
- The instance profile allows pulling from ECR.

The app is served through the load balancer at `terraform output -raw http_url`. Instances accept HTTP on port `80` only from the load balancer.

## Project structure

```text
.
├── .github/workflows/publish-ecr.yml  # Build, publish, and deploy workflow
├── main.go                            # HTTP server and embedded page routing
├── main_test.go                       # Route tests
├── scripts/user-data.sh               # Launch template user data: runs the deployed image
├── templates/index.html               # Home page
├── templates/status.html              # Status page
├── Dockerfile                         # Multi-stage Docker build
└── go.mod                             # Go module definition
```
