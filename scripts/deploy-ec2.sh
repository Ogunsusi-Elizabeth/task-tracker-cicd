#!/usr/bin/env bash
set -Eeuo pipefail

IMAGE="__IMAGE__"
AWS_REGION="__AWS_REGION__"
CONTAINER="task-tracker"
VOLUME="task-tracker-data"

if ! command -v aws >/dev/null 2>&1; then
  if command -v apt-get >/dev/null 2>&1; then
    apt-get update
    apt-get install -y awscli
  else
    echo "AWS CLI is missing and this server cannot install it with apt-get." >&2
    exit 1
  fi
fi

REGISTRY="${IMAGE%%/*}"
aws ecr get-login-password --region "$AWS_REGION" \
  | docker login --username AWS --password-stdin "$REGISTRY"

if ! docker pull "$IMAGE"; then
  echo "Could not pull the new image: $IMAGE" >&2
  exit 1
fi

PREVIOUS_IMAGE="$(docker inspect --format='{{.Config.Image}}' "$CONTAINER" 2>/dev/null || true)"
STATE_DIR="/var/lib/task-tracker"
PREVIOUS_IMAGE_FILE="$STATE_DIR/previous-image"

docker rm -f "$CONTAINER" >/dev/null 2>&1 || true

start_container() {
  docker run -d \
    --name "$CONTAINER" \
    --restart unless-stopped \
    -p 8000:8000 \
    -v "$VOLUME:/data" \
    "$1"
}

if ! start_container "$IMAGE"; then
  echo "Could not start the new image. Restoring the previous image." >&2
  if [ -n "$PREVIOUS_IMAGE" ]; then
    start_container "$PREVIOUS_IMAGE" || true
  fi
  exit 1
fi

healthy=false
for attempt in $(seq 1 24); do
  if [ "$(docker inspect --format='{{.State.Health.Status}}' "$CONTAINER" 2>/dev/null || true)" = "healthy" ] \
    && curl --fail --silent http://127.0.0.1:8000/healthz >/dev/null; then
    healthy=true
    break
  fi
  sleep 5
done

if [ "$healthy" = true ]; then
  if [ -n "$PREVIOUS_IMAGE" ]; then
    install -d -m 0755 "$STATE_DIR"
    printf '%s\n' "$PREVIOUS_IMAGE" > "$PREVIOUS_IMAGE_FILE.tmp"
    mv "$PREVIOUS_IMAGE_FILE.tmp" "$PREVIOUS_IMAGE_FILE"
  fi
  echo "Deployment healthy: $IMAGE"
  exit 0
fi

echo "New image failed its health check. Rolling back." >&2
docker logs --tail 50 "$CONTAINER" >&2 || true
docker rm -f "$CONTAINER" >/dev/null 2>&1 || true

if [ -n "$PREVIOUS_IMAGE" ]; then
  start_container "$PREVIOUS_IMAGE"
  echo "Restarted previous image: $PREVIOUS_IMAGE" >&2
else
  echo "No previous container image was available to restore." >&2
fi
exit 1
