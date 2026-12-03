# Architecture
```mermaid
flowchart LR
 U[React browser] --> C[Cognito]
 U --> A[HTTP API JWT]
 A --> L[Python Lambda]
 L --> D[DynamoDB]
 L --> K[SSM signing key]
 U -->|Presigned POST| S[Private S3]
 U -->|Signed GET| F[CloudFront]
 F -->|OAC| S
 L --> W[CloudWatch]
```
```mermaid
sequenceDiagram
 participant B as Browser
 participant L as Lambda via API
 participant S as S3
 participant D as DynamoDB
 B->>L: Request upload with album and size
 L->>D: Pending metadata
 L-->>B: Presigned POST
 B->>S: Upload directly
 B->>L: Complete upload
 L->>S: HEAD and signature bytes
 L->>D: Ready metadata
 B->>L: Request signed view URL
 L-->>B: Expiring CloudFront URL
```
```mermaid
erDiagram
 OWNER ||--o{ ALBUM : owns
 ALBUM ||--o{ PHOTO : contains
 ALBUM ||--o{ SHARE : permits
```
