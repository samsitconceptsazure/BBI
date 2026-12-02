#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ ${1:-local} == aws ]]; then
 set -a; source .env; set +a; export TF_VAR_db_password="$DB_PASSWORD"
 terraform -chdir=terraform destroy
else
 docker compose down
 echo 'Database volume retained. To permanently delete: docker compose down -v'
fi
