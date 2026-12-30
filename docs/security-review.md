# Current hardening review — local evidence only

Production-style scope approved. The original ten Checkov controls have now either been implemented or replaced by their technically correct service control. The following 16 current gated findings remain; none accepted. They are limited to four design dispositions, not broad scanner disabling.

| Finding(s) | Exact scope | Recommended disposition |
|---|---|---|
| CKV_AWS_116 (1) | aws_lambda_function.worker | SQS uses source queue redrive, not Lambda asynchronous DLQ. AWS explicitly says use SQS DLQ for this source. |
| CKV_AWS_144 (4) | aws_s3_bucket.audit_primary, audit_replica (infra/aws/audit.tf); artifact, audit (signing/main.tf) | Primary workload data replicates to us-east-1 with regional KMS. Terminal regional audit archives and reproducible signing artifacts intentionally do not replicate in this lab. This does not guarantee audit continuity in a regional outage; decide separately for production compliance. |
| CKV_AWS_145 and AWS-0132 (6) | Three terminal logging targets (audit_primary, audit_replica, signing audit) and their encryption settings | AWS server access logging requires SSE-S3 for the destination. All are encrypted, private, versioned, TLS-only, precise delivery grants; do not set SSE-KMS and break log delivery. |
| CKV2_AWS_62 (5) | primary and replica audit buckets, replica data bucket, signing artifact and signing audit bucket | Only primary ingestion has event notification because it triggers the worker. Terminal audit/archive artifacts do not initiate processing. Enabling replica notifications without a consumer would not demonstrate DR and would risk duplicates. |

Sources: https://docs.aws.amazon.com/lambda/latest/dg/invocation-async-retain-records.html and https://docs.aws.amazon.com/AmazonS3/latest/userguide/troubleshooting-server-access-logging.html.

Do not suppress globally or weaken existing controls. If approved, add exactly resource-scoped design entries citing this ADR and a review date; keep every other finding failing. No deployments yet. Signing and workload roots still need actual IAM and cost review, live signed artifact and integration evidence.
