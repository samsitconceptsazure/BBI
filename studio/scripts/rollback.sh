#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
ref=${1:?Provide previous tested git commit or tag}
[[ -z $(git status --porcelain) ]] || { echo 'Commit or stash changes first'; exit 1; }
git switch --detach "$ref"
docker compose -f "${COMPOSE_FILE:-compose.yaml}" up -d --build
