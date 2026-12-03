# SamsITConcepts — Project 02: Photo Vault
Independent Captura-inspired educational simulation. React/TypeScript, Cognito, HTTP API, Lambda, DynamoDB, private S3 and CloudFront. AWS deployment required for backend; frontend runs locally. No proprietary code.

```bash
aws sts get-caller-identity
bash scripts/deploy.sh
bash scripts/user.sh photographer
cd frontend && npm install && npm run dev
```
Open http://localhost:5173. See docs/LAB.md for full exercises, costs and cleanup; docs/ARCHITECTURE.md for diagrams; docs/VALIDATION.md for limitations. The GitHub workflow validates and packages, but does not automatically deploy to AWS. The share URL uses the frontend origin, so localhost sharing works only on the same machine. For remote sharing host the built frontend on HTTPS and set Terraform origin to that exact origin, then rebuild with generated config.json.
