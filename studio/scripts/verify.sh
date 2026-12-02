#!/usr/bin/env bash
set -euo pipefail
curl --retry 20 --retry-delay 3 --retry-all-errors -fsS "${BASE_URL:-http://localhost:8080}/api/health"
