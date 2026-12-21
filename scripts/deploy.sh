#!/usr/bin/env bash
# CodeDeploy AfterInstall hook. Runs on the green (replacement) instances of a
# blue/green deployment, and on instances that an Auto Scaling scale-out adds.
# It reads the image tag from SSM Parameter Store, so it always runs the tag
# the pipeline last published.
set -euo pipefail

# This path is for ubuntu but best practice is to install system-wide packages in /usr/local/bin and user packages in ~/.local/bin
#export PATH="/home/ubuntu/.local/bin:/usr/local/bin:/usr/bin:/bin:$PATH"

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
mapfile -t deployment_config < "$SCRIPT_DIR/deploy.env"
AWS_REGION="${deployment_config[0]:-}"
IMAGE_REPOSITORY="${deployment_config[1]:-}"
IMAGE_TAG_PARAMETER="${deployment_config[2]:-}"

if [[ -z "$AWS_REGION" || -z "$IMAGE_REPOSITORY" || -z "$IMAGE_TAG_PARAMETER" ]]; then
  echo "Deployment configuration must contain the AWS region, image repository URI and image-tag parameter name." >&2
  exit 1
fi

IMAGE_TAG="$(aws ssm get-parameter \
  --region "$AWS_REGION" \
  --name "$IMAGE_TAG_PARAMETER" \
  --query Parameter.Value \
  --output text)"

if [[ ! "$IMAGE_TAG" =~ ^[A-Za-z0-9_][A-Za-z0-9._-]{0,127}$ ]]; then
  echo "SSM parameter $IMAGE_TAG_PARAMETER holds an invalid image tag: '$IMAGE_TAG'" >&2
  exit 1
fi

IMAGE_URI="$IMAGE_REPOSITORY:$IMAGE_TAG"
echo "Deploying $IMAGE_URI"

ECR_REGISTRY="${IMAGE_REPOSITORY%%/*}"
aws ecr get-login-password --region "$AWS_REGION" |
  docker login --username AWS --password-stdin "$ECR_REGISTRY"
docker pull "$IMAGE_URI"

if docker container inspect cloud-project >/dev/null 2>&1; then
  docker rm --force cloud-project
fi

# The load balancer target group and the instance security group use port 80.
docker run \
  --detach \
  --name cloud-project \
  --restart unless-stopped \
  --publish 80:8080 \
  "$IMAGE_URI"
