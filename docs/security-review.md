# Historical hardening review — December 29 local evidence

This review preserves the predeployment decision record. The later deployed lab and live verification are documented in the [case study](case-study.md) and [failure test](failure-test.md). The findings and rationale below describe the local gate at that time.

Production-style scope approved. The original ten Checkov controls have now either been implemented or replaced by their technically correct service control. The following 16 current gated findings remain; all approved for the exact resources listed in ADR 0006 on 2026-12-29 Eastern. They are limited to four design dispositions, not broad scanner disabling.

| Finding(s) | Exact scope | Recommended disposition |
|---|---|---|
| CKV_AWS_116 (1) | aws_lambda_function.worker | SQS uses source queue redrive, not Lambda asynchronous DLQ. AWS explicitly says use SQS DLQ for this source. |
| CKV_AWS_144 (4) | aws_s3_bucket.audit_primary, audit_replica (infra/aws/audit.tf); artifact, audit (signing/main.tf) | Primary workload data replicates from us-east-1 to us-east-2 with regional KMS. Terminal regional audit archives and reproducible signing artifacts intentionally do not replicate in this lab. This does not guarantee audit continuity in a regional outage; decide separately for production compliance. |
| CKV_AWS_145 and AWS-0132 (6) | Three terminal logging targets (audit_primary, audit_replica, signing audit) and their encryption settings | AWS server access logging requires SSE-S3 for the destination. All are encrypted, private, versioned, TLS-only, precise delivery grants; do not set SSE-KMS and break log delivery. |
| CKV2_AWS_62 (5) | primary and replica audit buckets, replica data bucket, signing artifact and signing audit bucket | Only primary ingestion has event notification because it triggers the worker. Terminal audit/archive artifacts do not initiate processing. Enabling replica notifications without a consumer would not demonstrate DR and would risk duplicates. |

Sources: https://docs.aws.amazon.com/lambda/latest/dg/invocation-async-retain-records.html and https://docs.aws.amazon.com/AmazonS3/latest/userguide/troubleshooting-server-access-logging.html.

Do not suppress globally or weaken existing controls. The sixteen exact-address design entries cite [ADR 0006](adr/0006-scoped-scanner-dispositions.md), with a review date of 2027-03-29. Every other finding remains gated. Initial full CI rerun: 16 accepted and one new finding (below); separately approved and verified in the final full CI run. No deployments yet. Signing and workload roots still need actual IAM and cost review, live signed artifact and integration evidence.

## Fresh scan: teardown workflow manual inputs (separately approved)

Checkov CKV_GHA_7 reports `on(destroy)` in `.github/workflows/destroy.yml`. This workflow is operational teardown, not artifact production; its explicit mode, exact slug and preview fingerprint protect against unintended destruction. Lucien subsequently approved [ADR 0007](adr/0007-teardown-confirmation-inputs.md): CKV_GHA_7 scoped to the exact `.github/workflows/destroy.yml` file path, so even another workflow with the same name remains gated. All manual approvals and fingerprint safeguards are preserved. Final pinned CI passed: 17 gated findings, 17 accepted, zero gate failures. This is not a claim of zero scanner findings or live deployment. Source: https://github.com/bridgecrewio/checkov/blob/main/docs/5.Policy%20Index/github_actions.md .
