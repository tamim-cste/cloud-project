#!/bin/bash
# Launch template user data for the app's Auto Scaling group (Ubuntu 24.04).
# The deployment workflow replaces the __PLACEHOLDERS__ and, when the result
# differs from the launch template's latest version, publishes it as a new
# launch template version. CodeDeploy's blue/green copies launch the green
# instances from that template.
set -euo pipefail
exec > >(tee -a /var/log/user-data.log) 2>&1

AWS_REGION="__AWS_REGION__"
IMAGE_REPOSITORY="__IMAGE_REPOSITORY__"
IMAGE_TAG_PARAMETER="__IMAGE_TAG_PARAMETER__"

export DEBIAN_FRONTEND=noninteractive
apt-get update -y
apt-get install -y docker.io ruby-full wget unzip curl
systemctl enable --now docker

if ! command -v aws >/dev/null 2>&1; then
  curl -fsSL https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip -o /tmp/awscliv2.zip
  unzip -q /tmp/awscliv2.zip -d /tmp
  /tmp/aws/install --bin-dir /usr/local/bin --install-dir /usr/local/aws-cli
fi

# Serve the current image at boot, so the instance passes load balancer health
# checks even outside a deployment. A failure here is not fatal: the CodeDeploy
# AfterInstall hook runs the same steps during a deployment.
start_app() {
  local tag
  tag="$(aws ssm get-parameter --region "$AWS_REGION" --name "$IMAGE_TAG_PARAMETER" \
    --query Parameter.Value --output text)"
  aws ecr get-login-password --region "$AWS_REGION" |
    docker login --username AWS --password-stdin "${IMAGE_REPOSITORY%%/*}"
  docker pull "$IMAGE_REPOSITORY:$tag"
  docker rm --force cloud-project >/dev/null 2>&1 || true
  docker run --detach --name cloud-project --restart unless-stopped \
    --publish 80:8080 "$IMAGE_REPOSITORY:$tag"
}
start_app || echo "WARNING: could not start the app at boot; waiting for CodeDeploy."

# Install the CodeDeploy agent last, so a deployment cannot start its hooks
# while the container above is still being started.
if ! systemctl is-active --quiet codedeploy-agent; then
  wget -q "https://aws-codedeploy-${AWS_REGION}.s3.${AWS_REGION}.amazonaws.com/latest/install" \
    -O /tmp/codedeploy-install
  chmod +x /tmp/codedeploy-install
  /tmp/codedeploy-install auto
  systemctl enable --now codedeploy-agent
fi
