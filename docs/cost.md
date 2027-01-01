# Cost and lifecycle

Owner selected USD 5/month for the shared sandbox, with separate budget alerts. A budget is not a spending cap and actual billing can lag. The lab is an independent, short-lived reference workload; do not publish a fixed price without measured usage and a final billing review.

Managed serverless services avoid persistently running compute, and S3/DynamoDB gateway endpoints avoid NAT gateway overhead. Customer-managed KMS keys, storage/API requests, SQS, Lambda, DynamoDB on-demand/PITR, observability and replication can incur costs. The reusable bootstrap has its own state key and modest storage/request costs; do not destroy it inadvertently. [AWS KMS pricing](https://aws.amazon.com/kms/pricing/).

Run synthetic validation, preserve sanitized evidence and publish the case study once reviewed. Then promptly obtain approval for the exact teardown preview and destruction. Verify both state roots and both regions, distinguishing scheduled KMS deletion and canceled Signer records. Update the public lifecycle only after verification. No final workload cost has been established, and no zero-cost guarantee is made.

**NOT YET EXECUTED:** protected teardown and final post-cleanup billing reconciliation.
