#!/usr/bin/env bash
set -Eeuo pipefail

AWS_REGION="__AWS_REGION__"
CONTAINER="task-tracker"
VOLUME="task-tracker-data"
PREVIOUS_IMAGE_FILE="/var/lib/task-tracker/previous-image"

if [ ! -s "$PREVIOUS_IMAGE_FILE" ]; then
  echo "No previous image is recorded on this server." >&2
  exit 1
fi

if ! command -v aws >/dev/null 2>&1; then
  if command -v apt-get >/dev/null 2>&1; then
    apt-get update
    apt-get install -y awscli
  else
    echo "AWS CLI is missing and this server cannot install it with apt-get." >&2
    exit 1
  fi
fi

CURRENT_IMAGE="$(docker inspect --format='{{.Config.Image}}' "$CONTAINER" 2>/dev/null || true)"
PREVIOUS_IMAGE="$(cat "$PREVIOUS_IMAGE_FILE")"

if [ -z "$CURRENT_IMAGE" ]; then
  echo "The current task-tracker container is not running; refusing rollback." >&2
  exit 1
fi

if [ "$PREVIOUS_IMAGE" = "$CURRENT_IMAGE" ]; then
  echo "The recorded previous image matches the running image; no rollback is available." >&2
  exit 1
fi

case "$PREVIOUS_IMAGE" in
  *.dkr.ecr.*.amazonaws.com/*)
    REGISTRY="${PREVIOUS_IMAGE%%/*}"
    aws ecr get-login-password --region "$AWS_REGION" \
      | docker login --username AWS --password-stdin "$REGISTRY"
    ;;
esac

if ! docker image inspect "$PREVIOUS_IMAGE" >/dev/null 2>&1; then
  docker pull "$PREVIOUS_IMAGE"
fi

install -d -m 0755 "$(dirname "$PREVIOUS_IMAGE_FILE")"
docker rm -f "$CONTAINER" >/dev/null 2>&1 || true

start_container() {
  docker run -d \
    --name "$CONTAINER" \
    --restart unless-stopped \
    -p 8000:8000 \
    -v "$VOLUME:/data" \
    "$1"
}

if ! start_container "$PREVIOUS_IMAGE"; then
  echo "Could not start the rollback image. Restoring the current image." >&2
  start_container "$CURRENT_IMAGE" || true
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
  printf '%s\n' "$CURRENT_IMAGE" > "$PREVIOUS_IMAGE_FILE.tmp"
  mv "$PREVIOUS_IMAGE_FILE.tmp" "$PREVIOUS_IMAGE_FILE"
  echo "Rollback succeeded. Running $PREVIOUS_IMAGE with the existing $VOLUME volume."
  exit 0
fi

echo "Rollback image failed its health check. Restoring the current image." >&2
docker logs --tail 50 "$CONTAINER" >&2 || true
docker rm -f "$CONTAINER" >/dev/null 2>&1 || true
start_container "$CURRENT_IMAGE" || true
exit 1
