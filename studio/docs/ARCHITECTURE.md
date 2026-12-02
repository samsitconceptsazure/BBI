# Architecture diagrams
```mermaid
flowchart LR
 U[Browser] --> N[Nginx React]
 N --> A[FastAPI]
 A --> D[(PostgreSQL)]
```
```mermaid
sequenceDiagram
 participant U as Receptionist
 participant A as API
 participant D as PostgreSQL
 U->>A: POST sessions
 A->>D: Lock photographer and check overlap
 A->>D: Insert session and invoice in transaction
 A-->>U: Booking created
 U->>A: POST payments
 A->>D: Lock invoice and record payment
 A-->>U: Payment recorded
```
```mermaid
erDiagram
 CUSTOMER ||--o{ SESSION : books
 PHOTOGRAPHER ||--o{ SESSION : shoots
 PACKAGE ||--o{ SESSION : defines
 SESSION ||--|| INVOICE : generates
 INVOICE ||--o{ PAYMENT : receives
 PHOTOGRAPHER ||--o{ USER : assigned
```
```mermaid
flowchart TD
 G[GitHub Actions] --> T[Terraform validate]
 G --> C[Compose build and smoke tests]
 L[Local operator] --> S[SSM tunnel]
 S --> E[EC2 public subnet no inbound]
 E --> R[(RDS private subnets)]
 E --> M[CloudWatch CPU metrics]
 R --> M
```
