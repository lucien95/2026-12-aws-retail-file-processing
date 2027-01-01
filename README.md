# Reliable AWS Retail File Processing Pipeline

**Independent reference implementation · deployed and tested December 30, 2026 · teardown pending**

A retail ingestion system must absorb unpredictable uploads, survive failed messages and produce correct results even when delivery is duplicated. I built and verified this AWS lab with synthetic CSV reports to practice those real engineering constraints.

[![Click to open the approved Lucidchart architecture at full size](diagrams/architecture-lucid.png)](diagrams/architecture-lucid.png)

**[Read the full engineering case study →](docs/case-study.md)** · [Interview walkthrough](docs/interview.md) · [Live evidence](docs/evidence/live-validation.json) · [Read on Medium](https://medium.com/@tanyilucien/the-valid-csv-that-failed-designing-and-hardening-a-reliable-aws-retail-pipeline-9a07bb19e3b7)

## What this project demonstrates

| Engineering challenge | Design choice |
| --- | --- |
| Unpredictable uploads and poison files | Versioned S3 → SQS buffer → Lambda with partial batch failure, bounded concurrency and a DLQ |
| Duplicate and corrected deliveries | Exact object-version read, SHA-256 identity, atomic conditional DynamoDB write |
| Private runtime and least privilege | Two-AZ private networking, S3/DynamoDB gateway endpoints, service-mediated KMS and scoped IAM |
| Protect delivery | GitHub OIDC, separate plan/apply roles, saved plan SHA-256 and approval, AWS Signer |
| Investigate problems | CloudWatch alarm and logs, CloudTrail, VPC flow logs and X-Ray |
| Data resilience | Encrypted S3 cross-region replication to Ohio; no claim of application failover |

## The most valuable finding

The first valid CSV reached Lambda and was read from S3, but the encrypted DynamoDB write failed. CloudTrail showed a successful S3-mediated KMS Decrypt followed one second later by AccessDenied through DynamoDB. The worker had table write access but not authorization to the table key. A narrowly scoped KMS repair let the original message retry successfully, without a second upload.

[Review the exact repair (PR #5)](https://github.com/lucien95/2026-12-aws-retail-file-processing/pull/5). Earlier, a regional organization guardrail and a new-account Lambda quota shaped the deployment. The [case study](docs/case-study.md) explains the trade-offs and fixes with evidence, rather than presenting only the happy path.

## Live AWS results

Four synthetic CSV uploads and one replay, verified December 30 and independently rechecked through January 1:

- Three distinct valid object-version results in DynamoDB (each 2 rows, 5 units and USD 37 revenue).
- Replaying the same version created no additional result.
- Invalid input produced no result, reached the DLQ and triggered its CloudWatch alarm.
- Encrypted object replication in us-east-2 confirmed.
- Signed Lambda code deployed; Enforce configuration verified.

These observations do not establish throughput, production availability or application failover. Local CI separately passed 93 Python tests and four mocked Terraform tests; 17 explicitly reviewed scanner dispositions do not equal zero scanner findings.

## Reading the architecture

The top lane is delivery: PR quality gates → short-lived OIDC → reviewed signed ZIP prerequisite → private saved Terraform plan + SHA-256 and human approval → apply that exact artifact. The runtime follows the numbered request arrows. The lower lane shows the retry/failure path and observability, and Ohio holds replicated S3 objects only.

For implementation details, start with [handler.py](app/handler.py), [Terraform](infra/aws/), [CI](.github/workflows/ci.yml), [plan](.github/workflows/plan.yml), [apply](.github/workflows/apply.yml), [ADR decisions](docs/adr/) and the [runbook](docs/runbook.md).

## Reproduce responsibly

`python3 tools/package_lambda.py` builds the Lambda ZIP; `PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s tests -t . -v` runs local tests; `make ci` runs the pinned credential-free validation tools. Do not apply or destroy locally. AWS operations use reviewed GitHub Actions plans and the protected sandbox. The USD 5 monthly budget is an alert, not a cap.

The protected teardown workflow previews and fingerprints the exact workload and signing resource inventories, then verifies both regions after separately approved destruction. Current status: deployed and tested; teardown and final cost verification pending. The reusable bootstrap is separate. The machine-readable lab registry is retained unchanged for this documentation-only release because changes to it trigger infrastructure workflows; the observed evidence and website case-study lifecycle reflect the actual deployment.

I welcome discussions about cloud engineering, reliability, infrastructure automation and secure delivery. [Cloud with Lucien](https://www.cloudwithlucien.com/) · [LinkedIn](https://www.linkedin.com/in/lucien-tanyi/)
