#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
export AWS_DEFAULT_REGION=us-east-1
pool=$(terraform -chdir=terraform output -raw pool)
user=${1:-photographer}
read -rsp 'Permanent password (12+ characters, upper/lower/digit/symbol): ' pw; echo
aws cognito-idp admin-create-user --user-pool-id "$pool" --username "$user" --message-action SUPPRESS >/dev/null
aws cognito-idp admin-set-user-password --user-pool-id "$pool" --username "$user" --password "$pw" --permanent
