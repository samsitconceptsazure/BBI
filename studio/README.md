# SamsITConcepts — Project 01
Photography Studio Management | independent educational simulation, not Captura software.

## Quick start
```bash
bash scripts/deploy.sh
bash scripts/verify.sh
```
Open http://localhost:8080. Credentials are generated in `.env`; see [lab manual](docs/LAB.md). Swagger: http://localhost:8080/api/docs.

## Repository
- backend: FastAPI, SQLAlchemy, Alembic, seed data
- frontend: React/TypeScript, nginx reverse proxy
- terraform: AWS VPC, private RDS, EC2, IAM, CloudWatch CPU alarms
- scripts: setup, deployment, smoke tests, rollback, cleanup
- docs: manual, diagrams, simulated visuals, validation
- .github/workflows: CI validation and local integration deployment (not automatic AWS release)

AWS infrastructure is provisioned by script; application transfer and startup on EC2 are manual SSM steps in the lab manual. The local mode is the default. No real payments or personal data. See docs/VALIDATION.md for testing limitations.
