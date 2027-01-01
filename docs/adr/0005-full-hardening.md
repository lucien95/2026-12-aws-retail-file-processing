# ADR 0005: Production-style defense-in-depth

## Context
Lucien chose full production-style hardening after the scanner identified multiple additional controls.

## Options considered
Compact serverless lab with scoped exceptions; a larger production-style architecture with explicit encryption, private networking, audit, regional resilience, tracing and signed artifacts.

## Decision
Two private AZ subnets and S3/DynamoDB gateway endpoints, scoped endpoint and IAM policies, VPC flow logs, X-Ray, additional KMS keys for workload and logs, 365-day log retention, S3 access logs in each region, S3 replication between us-east-1 and us-east-2 with either as approved primary, enforce trusted signed Lambda artifacts. Keep SQS redrive as the actual Lambda event source failure path. No internet route or NAT.

## Trade-offs accepted
More services, keys and usage costs; separate signing stage required. Terminal access log targets must use SSE-S3 per AWS and must not recursively log to themselves. Do not require active/passive app failover for S3 object replication: no claim that the entire application is multi-region. Long retention settings do not imply retention after an approved lab teardown.

## Consequences
Build locally and prove the new controls after separate approvals. Plan requires actual signed artifact version. Validate the bootstrap permissions (including replication, flow logs, signer and destroy operations), cost limits, and cleanup before deployment. No live evidence yet. 

## Follow-up: deployed evidence
The design was subsequently deployed and verified on December 30, 2026. See [case study](../case-study.md) and [live failure test](../failure-test.md) for observed results and limitations. Teardown awaits separate approval.
