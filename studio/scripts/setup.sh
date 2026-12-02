#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ ! -f .env ]]; then
  umask 077
  for k in DB_PASSWORD JWT_SECRET ADMIN_PASSWORD RECEPTIONIST_PASSWORD PHOTOGRAPHER_PASSWORD; do printf '%s=%s\n' "$k" "$(openssl rand -hex 24)"; done > .env
fi
printf 'Credentials in .env (keep private).\n'
