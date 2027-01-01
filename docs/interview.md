# Interview walkthrough | AWS retail file pipeline

Use the approved diagram on a screen share. Treat this as a reference, not a script to memorize.

## 90-second opening

I built a personal AWS reference lab around a retailer's daily CSV ingestion. The problem is that uploads are bursty, events can repeat, and a malformed file must not poison every other store's work. I chose versioned S3, SQS and Lambda for buffering and bounded serverless processing, then DynamoDB for one atomic result per object version. The worker reads the exact version and uses a SHA-256 key plus a conditional write, so repeat notifications do not produce repeat results.

I hardened the runtime with two private subnets and gateway endpoints rather than NAT, service-scoped IAM and KMS, encrypted cross-region input replication and observability. The delivery pipeline separates OIDC plan and apply identities, signs the versioned Lambda ZIP, and applies exactly the saved Terraform plan the reviewer approved.

The best learning was a real KMS failure: the valid CSV could be read, but DynamoDB could not decrypt its table key on behalf of the worker. CloudTrail showed the failing service and identity. I made a narrow permission change, re-applied a reviewed plan, and the original message retried successfully. Four synthetic uploads and a replay produced three valid records; the invalid version reached the DLQ and an alarm fired. This proves the reference behavior, not full-scale production or regional app failover.

## Point at the diagram in this sequence

1. **Top lane:** repo, PR gates, immutable repository OIDC, reviewed signer prerequisite, saved plan/fingerprint, protected apply.
2. **Amber 1–2:** private versioned S3, filtered event notification and strictly scoped queue policy. Message is metadata only.
3. **Amber 3–4:** SQS poller, five-message groups, five invocations, exact object version, Gateway endpoint not NAT.
4. **Amber 5:** atomic conditional DynamoDB write and the two KMS checks through separate services.
5. **Lower lane:** visibility, five receives, DLQ, metric threshold, logs and CloudTrail. Contrast validation failure versus dependency authorization failure.
6. **Ohio:** asynchronous encrypted object copy, not a functioning secondary processing stack. Finish with evidence and production improvements.

## Questions worth expecting

**Why not direct S3 → Lambda?** A queue lets me observe and bound backlog and isolate repeated failures. The cost is another service operation and at-least-once processing, so I designed idempotency rather than relying on event ordering.

**Can two executions race?** Yes. They can both read and parse, but DynamoDB's conditional insert only allows one result per identity. The losing invocation acknowledges the duplicate. This doesn't guarantee exactly-once external side effects.

**How do corrections work?** A new upload creates a different S3 version and result identity. This is an audit history; for a real retail ledger, use a report business key and reconciliation or version precedence instead of summing all versions.

**What does three-minute visibility do?** The message becomes temporarily invisible after receive. Successful work is acknowledged/deleted; failed batch items return for retry. Five unsuccessful receives move a message to the DLQ; a 25-second function timeout and 180-second visibility give retries time without extending contention indefinitely.

**Why two subnets, no NAT? How does SQS trigger Lambda?** Lambda's service polls SQS and invokes the code. The code only needs S3 and DynamoDB; gateway endpoint routes and HTTPS-specific prefix list egress provide those paths, independently of the worker's IAM permissions.

**Why did PutItem fail if IAM allowed it?** The table access action and KMS key authorization are separate. A narrowly restricted key permission via DynamoDB for that table and account fixed it; CloudTrail proved the denial and the original queued event recovered.

**What if the account guardrails prevent deployment?** Verify account/region and read the explicit deny. In this lab, the region policy blocked Virginia, so the exception was scoped to the sandbox and desired region. Do not widen unrelated accounts or regions.

**Why avoid a replacement on the failed Terraform apply?** The provider left an existing worker requiring state repair because completion failed on other controls. Independently verify the live signed worker, correct the actual quota/configuration problem, repair the stale taint under review, replan and apply only the reviewed changes.

**Why plan/apply roles and saved plans?** PRs can inspect planned infrastructure with short-lived scoped credentials, not mutate it. A protected reviewer gate and hash verify the exact saved plan on the reviewed merge; state drift requires a new review.

**Why Signer?** Code signing restricts Lambda to trusted artifact publishers and guards against unauthorized code modifications. The separate signing stage is a prerequisite; I verified signed deployment and Enforce configuration, not an unsigned rejection test.

**Is this a dual-region application?** No. The Ohio object copy reduces data loss exposure, but applications, queues and results still run in Virginia. Production DR requires tested recovery of all dependent state and processing and agreed RPO/RTO.

**What would you do at 10x?** Measure arrivals, duration, backlog age and service quotas with realistic data, then tune concurrency/batches or select a compute model that handles larger reports. Add business-level deduplication, authenticated tenant uploads, on-call routing, SLOs and recovery exercises before declaring production readiness.

## Evidence for the close

Three results, each 2 rows / 5 units / USD 37, across four uploads; one replay suppressed; one invalid message isolated and alarm active; object replica verified. [Full case study](case-study.md) · [Live evidence](evidence/live-validation.json) · [PR #4 deployment recovery](https://github.com/lucien95/2026-12-aws-retail-file-processing/pull/4) · [PR #5 KMS recovery](https://github.com/lucien95/2026-12-aws-retail-file-processing/pull/5).

**NOT YET EXECUTED:** production-scale load, application failover and recovery drills; distinguish these from the live integration results.
