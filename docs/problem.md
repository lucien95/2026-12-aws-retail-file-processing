# Problem and constraints

Independent reference implementation; no employer data. Retail stores submit synthetic daily sales/inventory CSV exports. Manual reconciliation delays reporting and repeated uploads can lead to double-counted results. AWS describes [event-driven CSV processing](https://aws.amazon.com/blogs/compute/modernizing-lambda-s3-workloads-with-amazon-s3-files/) and [duplicate S3 events](https://aws.amazon.com/blogs/storage/manage-event-ordering-and-duplicate-events-with-amazon-s3-event-notifications/).

## Scope and constraints
One sandbox account, one approved US East primary and the other US East input-object replica, 1 MiB or 10,000 rows per file, only synthetic data. CSV fields store_id, sku, quantity, unit_price. Versioned object identity and a dedicated customer-managed KMS key; no public endpoints, always-on servers, or employer material. Bounded Lambda concurrency. Never deploy or destroy without explicit approval; planned status until evidence exists.

## Success criteria (targets, not measured)
- Valid sample: 2 rows, 5 units, 37.00 revenue; one DynamoDB result.
- A repeated notification for the same version leaves one result; replacement with a new version yields a separate result.
- A mixed batch returns only failed SQS message IDs; invalid file eventually reaches DLQ and alarm enters ALARM.
- Record raw test evidence, elapsed time and measured costs; confirm teardown separately.

## Non-goals
No frontend, real business data, reporting dashboard, streaming, cross-region application failover or automated redrive of corrupt data. Object replication is not application DR.
