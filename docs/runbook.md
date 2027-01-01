# Operating the AWS retail reference lab

Current status: **deployed and tested December 30, 2026; teardown pending**. This is a personal sandbox, not an employer workload. Read the [engineering case study](case-study.md), the [observed failure test](failure-test.md) and [sanitized live evidence](evidence/live-validation.json) before repeating a test.

## Repository registration (future labs; not a step to repeat on this deployed lab)

The reviewed reusable foundation registry requires an exact immutable repo identity, context and ref. New repo setup modifies external settings; obtain approval before carrying out the following commands. Set the immutable subject template, check it, then configure a protected main-only sandbox environment using the owner-reviewed environment JSON. Do not configure or rely on automatic TTL deletion.

```sh
bash tools/oidc_subject.sh set lucien95/<repo>
bash tools/oidc_subject.sh check lucien95/<repo>
# Example placeholder: supply approved reviewer and deployment branch policy JSON.
gh api -X PUT repos/lucien95/<repo>/environments/sandbox --input approved-sandbox-environment.json
```

Verify the protected environment permits main only and requires the owner's approval; do not expand role trust or enable bypass. These are setup examples, never commands to run against an existing lab without specific approval.

## Deploy without bypassing the reviewers

The reusable sandbox foundation and exact repository OIDC registration are separate from this workload. Confirm the identity/account and approved region, then validate the local changes. Do not copy a role subject or account identifier from another repo.

- Build the reproducible ZIP, review and apply the separate signing root, then sign and verify the immutable artifact version. See [signing-stage.md](signing-stage.md).
- Open a PR that changes the infrastructure. Plan on the PR through the scoped OIDC role. The binary plan is stored privately in encrypted S3 for one day; the public comment includes only counts, resource addresses and SHA-256.
- Review the plan and CI. Merge only after the exact changes are approved. Normal protected sandbox approval is required on the apply workflow. It verifies the merged tree matches the PR head and verifies the saved plan SHA-256 before applying it. A stale plan needs a new review, not a replan-and-apply shortcut.
- Do not apply locally or commit state, live artifact IDs or credentials.

## Verify a running lab

1. Check Resource Groups tag `lab=aws-retail-file-processing` in Virginia; Tag Editor or regional tagging API shows the Ohio resources too. Tag inventory is not a complete Terraform state count.
2. S3 input bucket, Objects → incoming → test prefix → Show versions. Confirm input versions, default SSE-KMS, bucket key and CSV event notification. Verify block public access and the Ohio replication rule.
3. SQS input queue: policy scopes S3 sender, visibility 180 seconds, DLQ maximum receives five. Check visible/in-flight counts; verify DLQ visible count and seven-day retention without receiving, purging or redriving messages merely to inspect.
4. Lambda worker: enabled SQS event source, batch and maximum concurrency five, report batch item failures enabled; verify code signing Enforce, execution role/permissions boundary and service-mediated KMS conditions. VPC: two private subnets, HTTPS-only service prefix lists, gateway routes and no default internet/NAT route.
5. DynamoDB result items: compare the exact expected version identities and aggregates. The validation replay must not add another result.
6. CloudWatch: queue-age and DLQ alarm state; logs for validation and AWS API errors. Compare with CloudTrail event history for a denied service API call. Never assume every invocation ending with END/REPORT processed all messages successfully.
7. Check the actual Ohio replica object version, encryption and replication status. A replica is not full application failover.

For a new exercise, obtain separate approval for synthetic writes and replay. Preserve the evidence first. Do not redrive a poison message until its failure is understood and corrected.

## Protected cleanup

Workflow `.github/workflows/destroy.yml` requires deliberate manual dispatch from main. Its automatic scheduled destruction path is disabled; TTL is a reminder, not deletion authorization.

- First run mode `preview` after authorizing the workflow and sandbox gate. The runner reads the separate workload and signing state and produces destroy-only plans and a fingerprint. No resources are deleted.
- Compare the inventory to the expected lab scope. It must exclude the reusable foundation, and any create/update or unexpected delete blocks approval. Review irreversible deletion of synthetic object versions, replica, results, logs, queued notification and signed artifact.
- Only after separate approval for that fingerprint, dispatch mode `destroy` with the exact slug and expected fingerprint. Recheck the fingerprint and apply reviewed delete-only plan to workload first, signing second. If interrupted or any deletion fails, stop, inspect state and generate a new reviewed preview.
- Verify empty workload and signing states and tagged inventories in both regions. Pending-deletion KMS keys and canceled signing profiles are reported separately: verify their status and complete deletion at the applicable time. Do not claim zero remaining active resources without evidence.
- Record the cleanup date and dated cost observations, retaining the approved encrypted state foundation, budget and OIDC configuration unless separately authorized.

Full rationale: [case study](case-study.md). The production enhancements in that document are proposals, not implemented controls.
