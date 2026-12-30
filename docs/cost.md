# Cost

**NOT YET EXECUTED**; no cloud charges incurred by this local build. Before approval, calculate region-specific costs for expected S3 storage and requests, one customer-managed KMS key and its API calls, SQS, Lambda, DynamoDB on-demand/PITR and CloudWatch alarms/logs. The bootstrap budget is pending, and budget alerts are not a hard spending cap. Use only synthetic files; approve an explicit sandbox cap and teardown. Record actual billing data after the approved run.

KMS pricing reference: https://aws.amazon.com/kms/pricing/. S3 Bucket Keys reduce KMS requests. A separate approval covers any billable deployment; no actual cost measured.
