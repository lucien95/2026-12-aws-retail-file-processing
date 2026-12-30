# Cost

**NOT YET EXECUTED**; no cloud charges incurred by this local build. Before approval, calculate region-specific costs for expected S3 storage and requests, one customer-managed KMS key and its API calls, SQS, Lambda, DynamoDB on-demand/PITR and CloudWatch alarms/logs. The bootstrap budget is pending, and budget alerts are not a hard spending cap. Use only synthetic files; approve an explicit sandbox cap and teardown. Record actual billing data after the approved run.

KMS pricing reference: https://aws.amazon.com/kms/pricing/. S3 Bucket Keys reduce KMS requests. A separate approval covers any billable deployment; no actual cost measured.

Full hardening increases KMS key count, S3 replica storage/transfer, S3 audit storage, flow logs, one-year CloudWatch retention, X-Ray and signing artifact operations. Gateway endpoints avoid NAT. Budget must be approved before any bootstrap or artifact/workload apply; include delayed KMS deletion and separate artifact-stage teardown.

Owner selected USD 5/month as initial sandbox account-wide budget, confirmed billing alert address separately. Alerts are not a hard limit and can lag. Use one short-lived lab at a time; aim to deploy and tear down in the same session, capture evidence before destruction, no idle workload or signing-stage resources. The reusable bootstrap has a customer-managed KMS state key billed at $1/month prorated hourly plus storage/API usage if retained; decide whether to retain between labs before applying. Workload and signing stage have additional customer keys; AWS does not bill key storage while scheduled for deletion, but verify pending and final deletion and actual charges. Do not promise zero cost. Source: https://aws.amazon.com/kms/pricing/.

Sandbox quota compatibility: the SQS event source mapping caps concurrency at 5. The function uses unreserved concurrency because the lab account has only 10 regional units; no quota increase or provisioned capacity is needed.
