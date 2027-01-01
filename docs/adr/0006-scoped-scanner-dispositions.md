# ADR 0006: Service-aware, scoped scanner dispositions

## Context

The production-style lab is an event-driven S3 → SQS → Lambda → DynamoDB workload. Static scans report 16 gated checks across four deliberate design choices. Lucien approved the four narrowly scoped exceptions on 2026-12-29 Eastern; no other finding or resource is exempted. This is a local design decision, not production authorization or evidence of a deployed control.

## Options considered

- Implement every scanner recommendation literally, including an irrelevant asynchronous Lambda DLQ and SSE-KMS on S3 access-log destinations; this would misrepresent or break service behavior.
- Disable entire scanner checks globally; this conceals unrelated findings and is not acceptable.
- Keep the technically correct controls and apply exact-address exceptions with a review deadline and a documented rationale.

## Decision

Use the last option. Preserve the actual implementation and the following exact controls:

1. **CKV_AWS_116:** `aws_lambda_function.worker` consumes an SQS event source mapping. The SQS input queue's redrive policy sends unsuccessfully processed messages to its dedicated DLQ after five receives; Lambda returns batch item failures. An asynchronous Lambda invocation DLQ does not govern SQS event source retry behavior. Reference: [AWS Lambda error handling and dead-letter queues](https://docs.aws.amazon.com/lambda/latest/dg/invocation-async-retain-records.html).
2. **CKV_AWS_145 / AWS-0132:** `aws_s3_bucket.audit_primary`, `aws_s3_bucket.audit_replica`, `aws_s3_bucket.audit` and their corresponding encryption configuration resources use SSE-S3, which AWS requires for server-access-log delivery destinations. Preserve block public access, bucket-owner enforcement, TLS-only access, versioning and scoped log-delivery policies. The workload source, replica and signing artifact buckets remain SSE-KMS. Reference: [AWS S3 server access logging troubleshooting](https://docs.aws.amazon.com/AmazonS3/latest/userguide/troubleshooting-server-access-logging.html).
3. **CKV_AWS_144:** `aws_s3_bucket.audit_primary`, `aws_s3_bucket.audit_replica`, `aws_s3_bucket.artifact` and `aws_s3_bucket.audit` do not have independent cross-region replication. The primary workload object data alone is replicated from us-east-1 to us-east-2 using a regional CMK and scoped replication role. The signing artifact is reproducible from version-controlled source; signed releases must be re-established and verified when recreated. Terminal audit destinations remain regional.
4. **CKV2_AWS_62:** `aws_s3_bucket.audit_primary`, `aws_s3_bucket.audit_replica`, `aws_s3_bucket.replica`, `aws_s3_bucket.artifact` and `aws_s3_bucket.audit` have no ingestion event notification by design. The primary S3 input bucket notifies the SQS input queue; the replica and evidence/artifact destinations must not originate worker processing.

Each of the 16 entries in `security/exceptions.json` names its exact resource address, scanner ID and owner. Review no later than 2027-03-29, and revisit when the topology, AWS service constraints, logging requirements, or artifact recovery objectives change. An expired, unmatched or new unaccepted finding fails CI.

## Trade-offs accepted

Regional audit archive loss is possible in a regional outage; no audit-archive DR or full app failover is claimed. Audit-log targets use AWS-managed S3 encryption rather than a customer-managed key because the logging delivery service requires it. The absence of event notifications on non-ingestion buckets is intentional, not coverage for an independent security-alerting requirement. A production deployment with stricter audit, retention or DR obligations would need a separate control review.

## Consequences

The gate records accepted findings, not zero scanner findings. The full suite must be rerun; no global suppression, no changes to Gitleaks, no cloud resources created or deployed. Live tests must prove the SQS failure path, encrypted storage, replication, alarms and approved cleanup before publication.

The integration exercise subsequently verified failure isolation, encryption, replication and the DLQ alarm. See [case study](../case-study.md). Publication is now followed by separately approved teardown, with status explicitly pending until verified.
