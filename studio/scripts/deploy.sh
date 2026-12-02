#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
bash scripts/setup.sh
if [[ ${1:-local} == aws ]]; then
 set -a; source .env; set +a
 export TF_VAR_db_password="$DB_PASSWORD"
 terraform -chdir=terraform init
 terraform -chdir=terraform apply
 echo 'Infrastructure ready. Follow docs/LAB.md for application installation over SSM.'
else
 docker compose up -d --build
fi
