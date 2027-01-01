# Engineering a reliable retail file-processing pipeline on AWS

**Independent reference lab | AWS · Terraform · Python · GitHub Actions | Deployed and tested December 30, 2026**

This project started with an operational question: how can a retailer accept daily sales or inventory files from multiple stores without losing work during a traffic spike, counting a retry twice, or letting one malformed report block the rest?

The workload uses synthetic CSVs, not employer or customer data. I deliberately started with a small event-driven design, then hardened it in layers and deployed it through a reviewed, keyless delivery pipeline. The most useful part was not the successful deployment. It was tracing a real permissions failure through the data path and proving that the original event recovered without another upload.

[![Approved Lucidchart architecture](../diagrams/architecture-lucid.png)](../diagrams/architecture-lucid.png)

*Start at the upper delivery lane, then follow the numbered amber arrows through the runtime. Dashed lines identify asynchronous replication and operational telemetry. Click the diagram to inspect it at full size.*

## 1. Define the contract before choosing services

The input contract is a versioned CSV under `incoming/` with four fields: `store_id`, `sku`, `quantity`, and `unit_price`. Each file has a 1 MiB / 10,000-row limit. Quantities must be non-negative integers and prices valid non-negative decimals with no more than two fractional digits. The worker uses Python's Decimal rather than binary floating point for currency aggregation.

The result is one immutable summary per **S3 object version**, containing row count, units and revenue. This is an ingestion-level guarantee, not a final retail ledger. If a store corrects a report, the new object version is processed independently. A downstream business process must decide which revision is authoritative before aggregating sales across files. Simply adding every version could double-count corrections.

I kept the workload irregular and serverless so the lab could be reproduced, tested and shut down without maintaining idle compute.

## 2. Follow a file through the diagram

### 1. Store upload → S3

S3 is the durable input store, not a transient message broker. A scoped uploader writes over TLS to a private, versioned bucket in Virginia (us-east-1). Versioning preserves the identity and contents of a prior upload, even when the next report has the same object name. Default SSE-KMS uses a rotating customer-managed key; S3 Bucket Keys reduce KMS request frequency. Public access is blocked.

This establishes a durable source of truth. The processing message refers to the file, so the queue never needs to carry the CSV itself.

### 2. S3 ObjectCreated → SQS

An S3 notification filtered to `incoming/` and the `.csv` suffix targets one SQS Standard queue. Its resource policy allows `sqs:SendMessage` from the exact S3 bucket and account, not any bucket. The JSON message carries the bucket, key and object-version identity.

I considered direct S3 invocation of Lambda. The extra queue was worth it: it makes backlog visible, gives the consumer a controlled pace, and provides a clear retry and quarantine path. Standard SQS favors throughput and at-least-once delivery over strict ordering. S3 notifications can also duplicate or arrive out of order. Those characteristics shape the consumer design.

### 3. SQS managed poll → Lambda

The event source mapping, rather than the S3 bucket or queue itself calling a public endpoint, polls SQS and invokes the signed Python 3.13 handler. Batch size is five; maximum concurrency for that mapping is five. Lambda has a 25-second function timeout. The input queue's 180-second visibility timeout gives the invocation and retry mechanism room to work; retention is one day.

A five-message batch is not five concurrent Lambda invocations. At most five invocations can run from this mapping; five full batches can contain up to 25 messages. This deliberately bounds demand on downstream services and the lab's cost exposure.

The handler returns partial batch item failures. If one message fails while others succeed, it reports only the failed message IDs, so successfully processed work need not be retried. A message not successfully acknowledged becomes visible again. After five unsuccessful receives, SQS routes it to a separate dead-letter queue (seven-day retention). For this event source the queue's redrive policy, not Lambda's asynchronous invocation dead-letter destination, is the relevant control.

### 4. Lambda → S3: retrieve the exact object version

The consumer validates event source, expected bucket, prefix, suffix and non-null version ID, decodes the S3 key, then requests that exact version. It reads a bounded byte count before validating and aggregating the CSV. This matters when two uploads under the same name arrive out of order. Reading the latest object instead would let an earlier notification silently process a newer file.

The service-mediated encryption flow has two authorization checks: the worker's identity policy allows `s3:GetObjectVersion` for the input prefix; a separate `kms:Decrypt` grant applies only to the dedicated key, through S3 in Virginia, with the bucket encryption context. The KMS key policy must permit the authorization. S3 recovers the data key when needed and returns plaintext to the authorized caller over TLS. Lambda never receives the master KMS key. Bucket Keys use bucket-level context, so the object-prefix restriction in S3 IAM remains essential.

### 5. Lambda → DynamoDB: atomic result, not exactly-once delivery

An in-memory cache would lose duplicate history on cold starts and would be inconsistent between concurrent execution environments. Instead, calculate SHA-256 over the bucket, decoded key and version ID, then make this the partition key. The DynamoDB conditional write uses `attribute_not_exists(object_version_id)`.

Two workers can parse the same file, but DynamoDB atomically permits one insert. The duplicate conditional failure is handled as success, not as a poison message. New object versions get different identities. This makes the stored result idempotent even though event delivery remains at least once. An external payment, notification or ledger publisher would need its own idempotency/outbox design.

DynamoDB is on-demand, with point-in-time recovery enabled and independent customer-managed encryption. The workload does not need the fixed operating burden of a relational instance for this one-result-per-identity access pattern. A relational system might be the better choice for multi-table inventory transactions or complex joins.

## 3. Separate network access, identity and data authorization

The Lambda function is attached to two private subnets across two availability zones. Both use the same private route table, containing only the VPC-local route and gateway endpoint routes for S3 and DynamoDB. There is no internet gateway or NAT default route for these subnets. Its security group allows outbound TCP 443 to those service prefix lists and has no inbound rules; the Lambda service manages invocations and SQS polling outside the application network path.

Gateway endpoints avoid NAT overhead and are sufficient for the two application API paths. The endpoint policy, security group and route table constrain connectivity; IAM and KMS decide whether the request itself is authorized. A private network is not a substitute for least privilege. The execution role has a permissions boundary limiting its maximum permissions. The ENI management permissions needed by the Lambda service are explicitly denied to function-originated code.

Encryption is service-specific. S3 and DynamoDB each use separate customer-managed keys; CloudWatch logs have their own key. The queue uses SQS-managed encryption for the notification payload. S3 server-access-log destinations remain private, versioned and SSE-S3 encrypted because that is the compatible terminal log-delivery design. Rotating customer keys improve control and auditing but add key policy complexity and costs.

The diagram's lower lane shows logs, X-Ray, VPC flow logs, the queue and DLQ alarms. The dead-letter alarm evaluates `ApproximateNumberOfMessagesVisible >= 1` over a one-minute period, one datapoint. Queue age captures a different failure mode: overdue backlog. An alarm signals a symptom; application logs provide context and CloudTrail identifies the API actor and denied operation. The lab verifies alarm state, not paging an on-call engineer (no alarm actions configured).

### Regional resilience: be precise about what is redundant

Asynchronous S3 cross-region replication sends encrypted object versions from Virginia to Ohio (us-east-2), using the destination's regional KMS key and scoped replication identity. Audit logs have regional terminal destinations. I verified a replicated test object and matching encryption configuration. Ohio has a copy of input data; it does not have the active queue, worker or database. No application failover, cross-region database recovery or measured RPO/RTO was demonstrated. A production DR design would define those objectives, deploy a recoverable compute and messaging path, decide data consistency and failover ownership, and rehearse failover.

## 4. The delivery lane: why plan and apply are separate

The public repository contains Terraform, Python, tests, the architecture and workflows. Cloud credentials, raw saved plans, live identifiers and state are not public documentation.

1. **Foundation, once per sandbox:** a private versioned, KMS-encrypted Terraform state bucket, state locking, budget alerts, permissions boundaries and separate identities. Reuse the OIDC provider; register each repository with the exact immutable repository/owner identity. Workload and signing roots have distinct state keys. This prevents one project teardown from deleting the foundation.
2. **PR quality gates:** Terraform format/validate/mock tests and TFLint check infrastructure; Python unit tests validate schema, aggregation, replay and failures; Checkov and Trivy check misconfiguration; Gitleaks checks secrets; Actionlint and Zizmor check workflows. The final pinned local gate passed 93 unit tests and four Terraform mock tests, with 17 narrow approved scanner dispositions, zero unaccepted findings. These are not cloud integration tests.
3. **OIDC, not static AWS keys:** GitHub exchanges a short-lived OIDC token for the scoped plan role on a same-repository PR. Apply is separately trusted only through the protected sandbox environment and main branch. Avoid broad organization/repository wildcard trust. The plan identity cannot apply infrastructure; the protected apply identity is authorized for the reviewed operation.
4. **Build/sign before workload plan:** the signing root was applied separately, then the reproducible ZIP was uploaded under an immutable release identity and signed with AWS Signer. The chosen signed version and trusted signing profile were verified. Lambda's code-signing configuration is Enforce. There is no unsigned fallback. The signer stage is a reviewed prerequisite in this lab, not a claim that one push automatically signs every release.
5. **Review one saved plan:** plan.yml runs Terraform on the PR, saves the binary plan in the private encrypted state bucket and posts only its action counts, addresses and SHA-256. The reviewer sees exactly what would change; raw plans remain private because they can embed sensitive values.
6. **Apply exactly that plan:** once the PR is merged, the workflow verifies the merged tree matches the reviewed head, downloads the approved plan artifact and checks its SHA-256 before applying. Human sandbox approval is required. If the state changes and a plan is stale, generate a new reviewed plan rather than silently re-planning and applying a different change.

This design puts security and review ahead of mutation. It is not a blanket promise of compliance: the scanner's asynchronous Lambda DLQ finding was handled by explicitly proving the SQS redrive path; non-ingestion buckets intentionally do not trigger worker processing; terminal audit buckets need compatible encryption. Exact-resource exceptions have rationale and review dates, not global scanner switches.

## 5. Three real engineering problems surfaced during the build

### A. An organization region guardrail blocked the target architecture

I chose Virginia as primary and Ohio as replica, but the new sandbox's existing organization policy restricted Virginia resource creation. The first reusable foundation apply created 14 of 33 resources and failed on the restricted services. I inspected the actual denial, then used a narrowly scoped sandbox exception for the desired region after reviewing the policy diff instead of opening all regions. The remaining 19 foundation resources were applied and the remote state was migrated. Both approved regions were validated; unrelated regions remained restricted.

**Lesson:** an IAM role can allow an action and an organization service control policy can still deny it. Account vending and guardrails are part of platform engineering, not separate from application deployment.

### B. Infrastructure creation did not mean the entire deployment was healthy

The initial workload apply ended with 69 managed records. AWS rejected the resource group's description and the account had only 10 regional Lambda concurrency units, so reserving five on the function was not permitted. The signed worker was independently verified healthy. Instead of replacing it or requesting a quota increase, I corrected the description, removed function-level reserved concurrency while preserving the SQS mapping's maximum of five, and repaired the stale Terraform taint marker after verifying the actual resource. A new plan showed two creates and one in-place update, no delete/replacement. The reviewed repair completed all 71 workload records.

[Deployment recovery PR #4](https://github.com/lucien95/2026-12-aws-retail-file-processing/pull/4) · [Successful apply run](https://github.com/lucien95/2026-12-aws-retail-file-processing/actions/runs/52839411967)

**Lesson:** inspect cloud reality and Terraform state before allowing an automatic replacement. Quotas and provider validation are operational constraints, not theoretical design issues.

### C. The CSV could be read, but the encrypted database write failed

This was the most instructive failure. The initial valid upload reached the consumer, but no result appeared. CloudWatch showed a `ClientError`, while the intentionally invalid CSV produced a `ValueError`. In CloudTrail, a KMS Decrypt performed through S3 at 16:14:02 Eastern succeeded. One second later a Decrypt request through DynamoDB, on behalf of the worker role, returned AccessDenied. This narrowed the issue from the entire data path to a missing service-mediated table-key permission.

The worker already had `dynamodb:PutItem`. That did not authorize use of the table's encryption key. I added exactly `kms:Decrypt` on the workload key, conditioned on DynamoDB in us-east-1, the exact result table name and subscriber account. Direct key use and other tables were intentionally excluded. I simulated the scoped permission, reviewed a new plan with two in-place changes and no creates, deletes or replacements, and approved the repaired deployment. The original message retried successfully without a new upload.

[Scoped IAM repair PR #5](https://github.com/lucien95/2026-12-aws-retail-file-processing/pull/5) · [Repair apply run](https://github.com/lucien95/2026-12-aws-retail-file-processing/actions/runs/52842935043)

**Lesson:** the right troubleshooting sequence is to narrow the failure domain, use logs and audit evidence, change only the missing permission, and prove recovery via the original work rather than restarting the experiment.

## 6. Live evidence: what was actually observed

Four synthetic CSV uploads and one replay were tested on December 30. The AWS console was walked through and rechecked on December 31 and January 1.

| Scenario | Observed |
| --- | --- |
| First valid file | Recovered on automatic retry after the KMS repair; 2 rows, 5 units, USD 37 revenue |
| Duplicate replay | No additional result for that object version; duplicate suppression log observed |
| New valid version | A separate result for the new version |
| Corrected invalid file | New version processed successfully |
| Original invalid version | No result, matching notification isolated in DLQ, alarm entered ALARM |
| Secondary region | Encrypted replicated object confirmed in Ohio |
| Artifact integrity | Deployed signed ZIP and Enforce configuration verified |

The final table held three distinct result records, each with 2 rows, 5 units and USD 37 revenue. The source queue had no visible backlog and the DLQ held one message. These integration observations are not throughput load tests, a backup restore drill, unsigned-artifact rejection test, or proof of regional application failover.

[Sanitized timestamped evidence](evidence/live-validation.json). The raw AWS logs, IDs and Terraform state are not published. The lab is deployed/tested; teardown is pending as of January 1, 2027. The protected cleanup workflow previews and fingerprints exact workload and signing deletion inventories, requires separate approval and verifies both regions. The reusable foundation is retained. The budget is USD 5/month account-wide and alerts are not a hard cap; final cost remains unverified.

## 7. What I would change for a real production workload

| Concern | Lab decision | Production improvement and why |
| --- | --- | --- |
| Business correctness | Immutable result per object version | Introduce store/report business IDs, version precedence and reconciliation to ensure corrected reports replace, not add to, authoritative totals. Define a transactional outbox for external effects. |
| Capacity | Five concurrent invocations, batches of five, 1 MiB files | Model expected burst rates and quotas, test throughput and cost at representative file size, tune batching, timeout and concurrency. Consider Step Functions, ECS or streaming processing for larger/long-running work. |
| Failure operations | One DLQ, two alarms, no notification actions | Route alerts to on-call, instrument structured error categories and correlation IDs without leaking payloads, define safe redrive/quarantine runbooks, alert on time-to-processing and failures. |
| Data durability | Versioning, PITR, encrypted object replica | Define tested RPO/RTO and restore drills. Decide whether regional processing failover needs secondary queue, worker, table replication, reconciliation and routing; separately design audit archive resilience. |
| Security and tenancy | Scoped bucket/role and customer keys, sandbox | Authenticate each store; constrain prefixes and identities, verify provenance and schema; enforce real-data classification, retention and incident controls; separate environments/accounts and per-repo roles as needed. |
| Delivery and cost | Signed artifact, reviewed plan, OIDC, budget | Add environment promotion and application canary/rollback strategy; continuous drift detection, policy for quota/cost and dependency budgets; production retention based on requirements, not a generic 365-day setting. |
| SRE maturity | Verified failure isolation and queue metrics | Establish SLIs/SLOs such as fraction of valid files processed within agreed freshness, data integrity, backlog age and recovery time; exercise restore and failure scenarios and measure error budget. |

The point of this project is not that more services equal better architecture. Every extra service was a response to a constraint: durable input, isolated retry, correctness under duplicates, protected delivery, private connectivity, or usable recovery evidence. Where the reference implementation stops, I state the limitation rather than claiming production readiness.

## 8. Explain it in an interview

Start with the top lane: source, quality gates, OIDC identities, separately signed artifact, the saved plan and protected apply. Then follow the amber arrows: upload, notification, managed poll, exact object read and atomic result. Point to the lower lane for the failed message and alarm, and the secondary region for replicated objects only. Finish with the actual DynamoDB/KMS incident and the three verified valid results.

The detailed [interview walkthrough](interview.md) gives an opening pitch and deeper questions. I welcome conversations about cloud engineering, SRE, infrastructure automation and secure delivery.

## References

- [Amazon S3 SSE-KMS and Bucket Keys](https://docs.aws.amazon.com/AmazonS3/latest/userguide/UsingKMSEncryption.html)
- [Lambda with SQS](https://docs.aws.amazon.com/lambda/latest/dg/with-sqs.html)
- [DynamoDB encryption usage notes](https://docs.aws.amazon.com/amazondynamodb/latest/developerguide/encryption.usagenotes.html)
- [Lambda code signing](https://docs.aws.amazon.com/lambda/latest/dg/governance-code-signing.html)
- [Architecture decision records](adr/) and [security review](security-review.md)
