#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
api=$(terraform -chdir=terraform output -raw api)
[[ $(curl -s -o /dev/null -w '%{http_code}' "$api/library") == 401 ]]
[[ $(curl -s -o /dev/null -w '%{http_code}' "$api/share?token=invalid") == 404 ]]
echo 'Unauthorized and invalid share checks passed'
