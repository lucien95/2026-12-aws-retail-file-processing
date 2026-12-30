# Interview readiness

**NOT YET EXECUTED** in AWS. Architecture reasoning is ready; replace the result section only after live evidence exists.

Two-minute pitch: A retailer gets daily CSV exports. Instead of synchronous ingestion, a private versioned S3 bucket sends creation notifications to SQS. Lambda reads the exact immutable object version, validates and aggregates rows, then atomically writes one DynamoDB result. The DLQ and CloudWatch alarms reveal failed or aging work. This lab targets duplicate safety and failure isolation, not unproven throughput. Evidence still pending.

1. Why SQS? It decouples upload from processing and provides visibility timeout, retry isolation and DLQ.
2. Why version IDs? A key can be overwritten; the handler must read the notified version.
3. How are duplicates prevented? A conditional DynamoDB write keyed by the version identity allows one result.
4. What happens if one message fails? ReportBatchItemFailures returns only that SQS message for retry.
5. Why private subnets? The hardened design restricts worker egress to S3 and DynamoDB via gateway endpoints; no NAT or public IP is needed.
6. How do you authenticate? Workflow OIDC uses bootstrap roles; the Lambda role decrypts only the dedicated key through S3 with the input bucket context, and reads only incoming object versions.
7. What alerts? DLQ count and queue oldest age; logs, X-Ray and VPC flow logs support investigation. Live evidence still pending.
8. How do you test a failure? A corrupt synthetic CSV should retry and reach the DLQ; record observable evidence.
9. How is cost contained? Bounded input/concurrency, short retention, budget and approved teardown.
10. What changes at 10x? Measure queue age, duration and throughput; tune concurrency before introducing additional compute.

11. Does replication make this application multi-region? No: only versioned object replicas are protected. Failover of execution, queues and processing results needs a separate design.
12. How is software supply chain protected? AWS Signer signs the versioned artifact before a reviewed plan, Lambda Enforce rejects untrusted code. Test it after the approved signing-stage setup.
