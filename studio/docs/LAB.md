# Student lab — Studio Management
## Local installation
Install Docker Desktop or Docker Engine with Compose v2, Git, curl and OpenSSL. On Windows use WSL2. From repository root run `bash scripts/deploy.sh` then `bash scripts/verify.sh`. Open http://localhost:8080 and http://localhost:8080/api/docs. Read the generated `.env` privately; usernames are admin, receptionist, photographer and corresponding uppercase password variables. Never publish these. The photographer account is assigned to Asha. Password changes in .env do not reset seeded accounts.
## Business workflow
1. Sign in as admin. Create a customer, available photographer and package (price in INR, duration in minutes).
2. Open sessions, choose customer, photographer and package and a future date. An invoice is automatically created. Dates are stored in UTC.
3. Attempt overlapping booking for the same photographer: expect HTTP 409.
4. Open invoices and note amount. Open payments, select invoice, enter partial payment and unique reference. Repeat with remaining balance. Overpayment must fail.
5. Mark session completed. Dashboard shows aggregate billed and paid amounts. Unpaid bookings can be cancelled; invoice becomes zero. Paid cancellation/refunds are outside scope.
6. Sign out and test receptionist (customer, booking, payment writes) and photographer (own sessions only, completion only). Search and paginate records. Dropdowns load first 100 records in this lab.
7. Run `python scripts/smoke.py` from root to exercise API. It creates synthetic records.
## Database
Local PostgreSQL 16 is installed by Compose. In pgAdmin or DBeaver create PostgreSQL connection to localhost:5432, database studio, user studio, password DB_PASSWORD in .env. If port conflicts, change host port in compose.yaml. Run `docker compose exec db psql -U studio -d studio` for CLI. For standalone installation use PostgreSQL 16 packages and create database/user with a strong password; set DATABASE_URL and run Alembic then seed.py from backend.
```sql
SELECT * FROM customers;
SELECT s.id,c.name,s.starts_at,s.status FROM sessions s JOIN customers c ON c.id=s.customer_id;
SELECT sum(amount) AS billed,sum(paid) AS received FROM invoices;
SELECT invoice_id,sum(amount) FROM payments GROUP BY invoice_id;
```
Inspect `alembic_version`. `docker compose exec api alembic current` shows revision. Initial migration uses model metadata; future migrations should use explicit immutable operations. Never downgrade production data without backup.
## AWS deployment (us-east-1)
Install AWS CLI v2, Terraform, Session Manager plugin. Configure AWS credentials and verify `aws sts get-caller-identity`. Ensure EC2/RDS/SSM/IAM/VPC permissions and quotas. `bash scripts/deploy.sh aws` creates chargeable infrastructure after approval. Keep local Terraform state private; it contains database credentials. This is a single-instance lab, not HA.
To transfer code use a private Git repository or temporary private S3 bucket. Example using your own private repo: open EC2 console > Instances > studio-lab > Connect > Session Manager. Wait for cloud-init (`sudo cloud-init status --wait`). `sudo -i`, clone repository into /opt/studio (use your approved private Git authentication, or transfer a ZIP using a short-lived presigned URL). Copy the five generated .env values securely into /opt/studio/.env using a private editor, chmod 600. From local machine obtain `terraform -chdir=terraform output -raw db_host`; on EC2 append DATABASE_URL=postgresql://studio:YOUR_DB_PASSWORD@YOUR_DB_HOST:5432/studio?sslmode=require to .env (replace placeholders). `cd /opt/studio && docker compose -f compose.aws.yaml up -d --build`. The app binds only to loopback; no inbound security group ports.
From local terminal:
```bash
ID=$(terraform -chdir=terraform output -raw instance_id)
aws ssm start-session --region us-east-1 --target "$ID" --document-name AWS-StartPortForwardingSession --parameters '{"portNumber":["8080"],"localPortNumber":["8080"]}'
```
Open localhost:8080; stop local Compose first if needed. For RDS GUI use AWS-StartPortForwardingSessionToRemoteHost with host=RDS endpoint, portNumber=5432, localPortNumber=15432; connect GUI to localhost:15432, SSL required. SSM agent must support remote host forwarding. Production should verify RDS CA and hostname, use TLS ingress and managed secrets; lab uses encrypted DB connection without CA verification.
## Console exercises
VPC > Your VPCs > studio-lab: inspect public and private subnets and routes. EC2 > security groups: verify no inbound app ports and RDS port 5432 from app SG only. RDS > Databases > studio-lab: verify public access No, encryption and backup retention. IAM > Roles > studio-lab-ec2: inspect SSM permissions. CloudWatch > Alarms: inspect EC2/RDS CPU alarms (no notification action configured). Application logs: `docker compose -f compose.aws.yaml logs -f api` on EC2; CloudWatch application log shipping is not included.
## Troubleshooting and failure injection
- `docker compose ps` and `docker compose logs api db web` identify startup errors. Check DB password and migration status.
- Stop local DB: `docker compose stop db`; health should fail. Restart DB and verify recovery. Stop API: nginx returns 502; start API and verify.
- Invalid token: expect 401; photographer dashboard: 403; duplicate email: 409.
- AWS SSM offline: check IAM profile, outbound internet, agent and cloud-init logs. RDS timeout: check SG and endpoint.
- Rollback application with `bash scripts/rollback.sh PREVIOUS_TESTED_TAG`; AWS use COMPOSE_FILE=compose.aws.yaml. This does not roll back database migrations; back up and plan compatible schema changes.
## Cleanup and cost
Local `bash scripts/cleanup.sh` retains data; `docker compose down -v` permanently removes it. AWS `bash scripts/cleanup.sh aws` destroys infrastructure and database without final snapshot; export any needed synthetic data first. Check RDS, EC2, EBS and CloudWatch after destroy. EC2 t3.small, RDS db.t4g.micro, 40 GB combined storage, public IPv4 and alarms are chargeable; rough planning allowance $1–2/day before taxes/transfer, not a current price quote. No NAT Gateway or ALB. Delete temporary transfer bucket if created.
## Interview questions
Explain why RDS is private; how SSM avoids inbound SSH; how row locks prevent double booking and overpayment; how to migrate to ECS; how to add HA and TLS; how to implement secrets rotation; how to build revenue reporting by date; how to implement immutable migrations; how to implement audit logs and refunds; how to monitor API latency and database saturation.
