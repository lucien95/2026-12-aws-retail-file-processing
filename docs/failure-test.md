# Failure test | live integration evidence

Executed December 30, 2026 with synthetic CSVs and one replay, rechecked through January 1, 2027. No employer or customer data.

- Four versions uploaded (including an intentionally invalid original and a corrected new version). Three valid object-version results, each 2 rows / 5 units / USD 37 in revenue.
- The valid first upload initially failed with ClientError. CloudTrail showed a successful S3-mediated KMS Decrypt and a denied DynamoDB-mediated KMS Decrypt one second later. [PR #5](https://github.com/lucien95/2026-12-aws-retail-file-processing/pull/5) added table-, account- and service-scoped permission. The original notification retried successfully without re-upload.
- Replaying the same version once generated a duplicate-suppression log and no extra result. New valid and corrected versions generated separate records.
- The invalid version failed validation, produced no database record, reached the SQS DLQ, and the visible-message alarm entered ALARM. The failed notification was verified without deleting it. The queue-age alarm was OK during the walkthrough.
- Encrypted S3 object replication to Ohio and signed code/Enforce configuration were verified.

The original invalid message remains isolated until approved cleanup; do not redrive it merely to produce more evidence. Runtime warnings include both intentional validation failures and the authorization incident. They are not a distinct incident count.

See [timestamped sanitized evidence](evidence/live-validation.json), [full case study](case-study.md) and [operator runbook](runbook.md). These tests did not measure peak throughput, RPO/RTO, restore performance or unsigned-artifact rejection.

**NOT YET EXECUTED:** representative load and backup/restore drills, negative unsigned-artifact rejection, and full regional application failover.
