# ADR 0003: Managed serverless services

## Context
Low-volume, irregular retail uploads; small sandbox lab with cost controls.

## Options considered
EC2 worker or Kubernetes (persistent infrastructure and operations); Lambda and managed S3/SQS/DynamoDB.

## Decision
Approved: Lambda with capped concurrency and no VPC/NAT. Private services accessed using scoped IAM.

## Trade-offs accepted
Execution/time and file-size limits, managed-service quotas, and cold starts; a more demanding pipeline may need different compute.

## Consequences
No idle worker or NAT, service-level monitoring remains necessary. No claim of tested scale until load evidence exists.

Superseded for network scope by ADR 0005: Lambda remains serverless but now uses two private subnets with gateway endpoints. No NAT or persistent worker.
