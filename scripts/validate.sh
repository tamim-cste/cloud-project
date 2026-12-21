#!/usr/bin/env bash
# CodeDeploy ValidateService hook. In a blue/green deployment it runs on the
# green instances before CodeDeploy moves load balancer traffic to them, so a
# container that does not answer stops the deployment while blue still serves.
set -euo pipefail

for _ in $(seq 1 30); do
  if curl --fail --silent --show-error --max-time 3 --output /dev/null http://127.0.0.1/; then
    echo "Application is answering on port 80."
    exit 0
  fi
  sleep 2
done

echo "Application did not answer on port 80 within 60 seconds." >&2
docker ps --all --filter name=cloud-project >&2 || true
docker logs --tail 50 cloud-project >&2 || true
exit 1
