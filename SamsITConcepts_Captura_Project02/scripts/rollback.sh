#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
[[ $# == 1 ]] || { echo 'Usage: rollback.sh PREVIOUS_BACKEND_ZIP'; exit 1; }
aws lambda update-function-code --region us-east-1 --function-name "$(terraform -chdir=terraform output -raw function)" --zip-file "fileb://$1"
echo 'Backend only rollback; revert Git commit and redeploy to reconcile Terraform.'
