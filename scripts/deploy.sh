#!/usr/bin/env bash
set -euo pipefail

# This path is for ubuntu but best practice is to install system-wide packages in /usr/local/bin and user packages in ~/.local/bin
#export PATH="/home/ubuntu/.local/bin:/usr/local/bin:/usr/bin:/bin:$PATH"

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
mapfile -t deployment_config < "$SCRIPT_DIR/deploy.env"
AWS_REGION="${deployment_config[0]:-}"
IMAGE_URI="${deployment_config[1]:-}"

if [[ -z "$AWS_REGION" || -z "$IMAGE_URI" ]]; then
  echo "Deployment configuration must contain the AWS region and image URI." >&2
  exit 1
fi

ECR_REGISTRY="${IMAGE_URI%%/*}"
aws ecr get-login-password --region "$AWS_REGION" |
  docker login --username AWS --password-stdin "$ECR_REGISTRY"
docker pull "$IMAGE_URI"

if docker container inspect cloud-project >/dev/null 2>&1; then
  docker rm --force cloud-project
fi

docker run \
  --detach \
  --name cloud-project \
  --restart unless-stopped \
  --publish 8080:8080 \
  "$IMAGE_URI"
