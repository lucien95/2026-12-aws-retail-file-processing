# Reliable AWS Retail File Processing Pipeline

**lab · reference implementation · NOT YET EXECUTED in AWS.** Local code and tests only. Planned case study: https://www.cloudwithlucien.com/work/aws-retail-file-processing (not live).

Retail stores submit synthetic CSV files. Private, versioned S3 with a dedicated rotating KMS key feeds standard SQS; Lambda validates and aggregates a file; DynamoDB stores one atomic result per object version. CloudWatch logs and queue alarms aid investigation. Invalid events retry and eventually reach a DLQ.

![Local architecture draft](diagrams/architecture.svg)

## Local verification
- python3 tools/package_lambda.py (rebuild reproducible Lambda ZIP if code changes).
- PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s tests -t . -v
- make ci (pinned Docker tools, no cloud credentials).
- See docs/problem.md, docs/adr/, docs/failure-test.md and docs/interview.md.

## Cloud gate
Cloud setup pending — plan/apply after lab-bootstrap is applied. Never apply or destroy locally; use the approved GitHub Actions workflows after configuring the sandbox and obtaining Lucien's authorization. No claims of live results, costs or teardown until measured. Lucidchart export pending.

## Local validation status
82 Python tests, 3 mocked Terraform tests, format, validate, lint and workflow checks passed. The original Trivy S3 encryption finding has been resolved through the approved customer-managed KMS key. Production hardening adds private multi-AZ networking, flow logs and X-Ray, KMS for data/logs, S3 audit and cross-region object replication, and Enforce-mode signed releases. The latest gate has 16 design-disposition findings concentrated in source-queue DLQ, regional audit/packing artifacts, terminal log-target encryption and event notification applicability. See [security review](docs/security-review.md) and [local verification evidence](docs/evidence/local-validation.md). No exceptions have been accepted. Signing-stage and workload cloud runs are pending.

### Same-session cleanup
The protected two-stage teardown workflow previews and fingerprints the exact deletion inventory, then runs only after separate approval. It verifies both Terraform states and regional inventory, distinguishes pending KMS deletion/canceled signer records, and never auto-publishes. See docs/runbook.md.
