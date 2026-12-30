# Security review — local, no AWS deployment

Customer-managed S3 KMS and lifecycle findings resolved. Current Checkov findings still block full CI. Do not silently suppress them.

| Check | Current design and review decision needed |
|---|---|
| CKV_AWS_119 | DynamoDB server-side encryption is enabled with service-owned key; consider lab CMK and exact grant scope. |
| CKV_AWS_158 | CloudWatch Logs encrypted at rest by the service, but not customer-managed; decide whether to associate a KMS key with the exact log-group context. |
| CKV_AWS_173 | Lambda stores only bucket/table identifiers, no secrets; default Lambda encryption applies. Consider CMK for environment or document this constraint. |
| CKV_AWS_18 | S3 server access logging not configured. Add separate logging target with lifecycle and separate access controls if desired. Worker logs are not a substitute for S3 access logs. |
| CKV_AWS_50 | X-Ray disabled; cloud logs and metrics present, no distributed tracing. Add if desired. |
| CKV_AWS_272 | Artifact reproducible, source-to-package verified, but no AWS Signer/code signing policy. Add if desired. |
| CKV_AWS_338 | Seven-day log retention for short-lived synthetic lab; one-year retention not aligned with lab teardown. |
| CKV_AWS_117 | User-approved serverless design has no private VPC resources, no VPC/NAT; preserve scope or deliberately redesign. |
| CKV_AWS_116 | SQS event-source DLQ, not Lambda asynchronous invocation DLQ, implements this retry path. |
| CKV_AWS_144 | Single-region sandbox design; cross-region replication is not a current requirement. |

No risks accepted yet. Recommend resolve encryption and access logging where within budget, explicitly approve scoped design exceptions for irrelevant controls, verify source queue failure handling in sandbox. Treat code signing, tracing, multi-region and separate key isolation as design choices; do not claim production equivalence.
