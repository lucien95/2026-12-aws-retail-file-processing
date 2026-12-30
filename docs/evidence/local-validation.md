# Local validation — 2026-12-29 Eastern

This is local-only evidence, not an AWS deployment.

- Terraform fmt (pinned Docker image): pass.
- Terraform init with backend disabled and validate: pass.
- Terraform test: 3 passed using mock provider only.
- TFLint: pass.
- Python unit tests (pinned Docker image): 82 passed, including 6 lab-specific tests. Tests prove sample aggregation (2 rows, 5 units, 37.00), versioned reads, duplicate result suppression, partial failures, foreign bucket rejection and packaged source consistency using fakes.
- Checkov and Trivy ran; findings gate: 1 unaccepted gated finding, AWS-0132, S3 should use customer managed keys. This is not suppressed. Existing input bucket uses SSE-S3, public access blocked and TLS enforced. Encryption choice awaits review.
- Gitleaks history, uncommitted and staged checks: no leaks found.
- Actionlint: pass. Zizmor: no findings.
- Full make ci is NOT passing because the encryption gate failed. No real AWS identity or backend was accessed.
- Lucidchart import/export, cloud deployment, integration test, alarm drill, cost and teardown are not yet executed; GitHub public repo and portfolio not published.

## Follow-up: customer-managed S3 KMS encryption — 2026-12-29 Eastern

Lucien approved a customer-managed key. Local changes: rotating lab S3 KMS key, SSE-KMS and bucket key, scoped worker Decrypt through S3 and bucket ARN, reject explicit incompatible encryption headers; incomplete multipart uploads abort after one day. Terraform fmt, validate, all 3 mocked tests and TFLint pass. The original Trivy AWS-0132 is resolved; S3 lifecycle Checkov CKV2_AWS_61 also resolved. Checkov's current full scan flags 10 other controls, listed in docs/security-review.md. No exceptions were added. Full CI remains blocked; no deployment, live verification or external changes.

## Full production-style scope — follow-up
Local Terraform validation and mocked tests succeeded for VPC, endpoints, KMS, logs, tracing, regional replication, artifact signing constraint and retention. Separate signing root validated with backend disabled. Full scanner gate has 16 unresolved exact-resource design findings (see docs/security-review.md), not a green CI. No cloud call or actual signed artifact.

Region flexibility: with fictional mock values we verified the Virginia primary uses Ohio replica and the pinned Virginia AZ IDs. Both primary choices require matching bootstrap guardrails before any live use.

Final local tests: 84 Python, four mocked Terraform tests, workload and signing Terraform validate, TFLint, actionlint, zizmor and Gitleaks passed. Final gate still reports 16 exact-resource design findings, none accepted. User chose Virginia and Ohio. No AWS resources created and no repository pushed.

Same-session cleanup: 92 Python tests (including eight delete-only fingerprint and regional inventory tests), shell syntax, Actionlint and Zizmor passed. The reviewed two-stage workflow is not yet dispatched in AWS. Bootstrap V2 mock tests: 14 passed; new read-only plan 33 additions/no updates/no deletions; budget confirmed; no apply. Lucid connected read-only search confirmed no duplicate title; three-page editable standard-import spec validated locally; document creation awaiting approval.

## Security dispositions and corrected diagram — 2026-12-29 Eastern

Owner approved the four service-aware dispositions in ADR 0006: sixteen exact-scoped findings, all accepted, no blanket suppression. Fresh pinned CI fmt, validate, four mocked Terraform tests, TFLint and scans passed execution; the gate found one new unaccepted workflow-specific finding (CKV_GHA_7 in destroy), and failed as intended. Separate remaining checks succeeded: Gitleaks history/staged/uncommitted, Actionlint, Zizmor and 92 Python tests. Full make ci remains blocked until the additional finding is resolved or explicitly accepted. The corrected native AWS Lucidchart architecture was created privately and exported as PNG, visual inspection complete; SVG export and publication remain pending. No AWS apply, actual signed artifact or live integration evidence, remote push or public publication.

## Final scoped gate and CI — 2026-12-29 Eastern

Lucien separately approved the operational teardown-only CKV_GHA_7 disposition (ADR 0007). One exact-path regression test ensures another workflow, even named destroy, still fails. Full pinned `make ci` passed: 93 Python unit tests, four mocked Terraform tests, Terraform fmt/validate, TFLint, Checkov and Trivy gate (17 reported, 17 owner-accepted exact scopes, zero unaccepted), Gitleaks (all three passes no leaks), Actionlint and Zizmor (no findings). The separate signing root also validated. No real AWS resource was provisioned, no external repository push, no live claims. The reusable bootstrap V2 plan remains unapplied, pending specific cost/scope authorization.
