#!/bin/bash
# =============================================================================
# dummy_callback — deploy the Docker image on gunlinux.ru.
# =============================================================================
set -euo pipefail

REPO_DIR="/home/loki/projects/dummy_callback"
BRANCH="main"
IMAGE="gunlinuxloki/dummy_callback"
UNIT="dummy_callback"

cd "$REPO_DIR" || exit 1

TAG="${DEPLOY_TAG:?DEPLOY_TAG is required (commit short SHA)}"

git remote set-url origin git@github.com:gunlinux/dummy_callback.git
git fetch --all
git reset --hard "origin/$BRANCH"

if [ ! -f deploy/dummy_callback.service ]; then
    echo "ERROR: origin/$BRANCH lacks deploy/dummy_callback.service — refusing to deploy." >&2
    exit 1
fi

if [ ! -f .env ]; then
    echo "ERROR: $REPO_DIR/.env is missing (SENTRY_DSN) — refusing to deploy." >&2
    exit 1
fi

docker pull "$IMAGE:$TAG" >/dev/null

sed -e "s|@IMAGE_TAG@|$TAG|g" deploy/dummy_callback.service \
    | sudo tee "/etc/systemd/system/$UNIT.service" >/dev/null
sudo systemctl daemon-reload
sudo systemctl enable "$UNIT.service" >/dev/null

CURRENT="$(docker inspect --format '{{.Config.Image}}' "$UNIT" 2>/dev/null || true)"
if [ "$CURRENT" != "$IMAGE:$TAG" ]; then
    sudo systemctl restart "$UNIT.service"
else
    sudo systemctl start "$UNIT.service"
fi

sleep 3
if ! docker ps --format '{{.Names}}' | grep -qx "$UNIT"; then
    echo "WARNING: container $UNIT is not running — check: journalctl -u $UNIT" >&2
    sudo journalctl -u "$UNIT.service" -n 20 --no-pager >&2 || true
    exit 1
fi

echo "Deployment completed: $IMAGE:$TAG"
