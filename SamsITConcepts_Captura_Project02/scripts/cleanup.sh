#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
export AWS_DEFAULT_REGION=us-east-1
read -rp 'Permanently delete all lab photos and metadata? Type DELETE: ' answer
[[ $answer == DELETE ]]
param=$(terraform -chdir=terraform output -raw key_param)
terraform -chdir=terraform destroy
aws ssm delete-parameter --name "$param"
