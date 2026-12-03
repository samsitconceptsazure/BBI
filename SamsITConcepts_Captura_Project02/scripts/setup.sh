#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
umask 077
mkdir -p keys build/lambda
if [[ ! -f keys/private.pem ]]; then openssl genrsa -out keys/private.pem 2048; fi
openssl rsa -in keys/private.pem -pubout -out keys/public.pem
cp backend/app.py build/lambda/
python3 -m pip install --platform manylinux2014_x86_64 --implementation cp --python-version 3.12 --only-binary=:all: --upgrade --target build/lambda 'cryptography==44.0.3'
