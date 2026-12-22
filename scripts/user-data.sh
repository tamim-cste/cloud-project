#!/bin/bash
# Launch template user data for the app's Auto Scaling group (Ubuntu 24.04).
# The deployment workflow replaces the __PLACEHOLDERS__ (including the image
# tag) and publishes the result as a new launch template version. Each version
# therefore pins one image, so an instance refresh (and its rollback) and any
# later scale-out launch exactly the image of the version the group uses.
#
# If the app does not start, the instance fails the load balancer health check
# and the Auto Scaling group replaces it; an instance refresh never moves past
# an unhealthy instance.
set -euo pipefail
exec > >(tee -a /var/log/user-data.log) 2>&1

AWS_REGION="__AWS_REGION__"
IMAGE_REPOSITORY="__IMAGE_REPOSITORY__"
IMAGE_TAG="__IMAGE_TAG__"
IMAGE_URI="$IMAGE_REPOSITORY:$IMAGE_TAG"

export DEBIAN_FRONTEND=noninteractive
apt-get update -y
apt-get install -y docker.io unzip curl
systemctl enable --now docker

if ! command -v aws >/dev/null 2>&1; then
  curl -fsSL https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip -o /tmp/awscliv2.zip
  unzip -q /tmp/awscliv2.zip -d /tmp
  /tmp/aws/install --bin-dir /usr/local/bin --install-dir /usr/local/aws-cli
fi

echo "Starting $IMAGE_URI"

# The instance profile can take a few seconds to become usable after boot.
for attempt in 1 2 3 4 5; do
  if aws ecr get-login-password --region "$AWS_REGION" |
      docker login --username AWS --password-stdin "${IMAGE_REPOSITORY%%/*}" &&
    docker pull "$IMAGE_URI"; then
    break
  fi
  if [[ "$attempt" == 5 ]]; then
    echo "Could not pull $IMAGE_URI" >&2
    exit 1
  fi
  sleep $((attempt * 10))
done

docker rm --force cloud-project >/dev/null 2>&1 || true

# The load balancer target group and the instance security group use port 80.
docker run --detach --name cloud-project --restart unless-stopped \
  --publish 80:8080 "$IMAGE_URI"
