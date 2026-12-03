#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
export AWS_DEFAULT_REGION=us-east-1
bash scripts/setup.sh
terraform -chdir=terraform init
terraform -chdir=terraform apply "$@"
param=$(terraform -chdir=terraform output -raw key_param)
aws ssm put-parameter --name "$param" --type SecureString --value file://keys/private.pem --overwrite >/dev/null
terraform -chdir=terraform output -json | python3 -c 'import json,sys; d=json.load(sys.stdin); print(json.dumps({k:d[k]["value"] for k in ("api","client")}))' > frontend/public/config.json
printf 'Create a user using scripts/user.sh, then cd frontend && npm install && npm run dev\n'
