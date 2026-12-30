# ADR 0004: Customer-managed S3 encryption

## Context
Trivy AWS-0132 expects customer-managed keys. AES-256 SSE-S3 was already encrypted but provides less explicit key management and key-level access control.

## Options considered
SSE-S3 with a narrowly scoped exception (no separately managed key); SSE-KMS with a dedicated rotating key and S3 Bucket Keys (added key control and access auditability).

## Decision
Lucien selected customer-managed KMS. Configure SSE-KMS, automatic rotation and S3 Bucket Keys. Default uploads use the configured key; explicit headers using the wrong method or key are rejected. Grant the Lambda worker only kms:Decrypt via S3 with the bucket encryption context and scoped object-version read access. The uploader requires kms:GenerateDataKey plus its scoped S3 access. No key creation or deployment until approval.

## Trade-offs accepted
Customer-managed keys incur charges plus request usage when deployed; pending-deletion keys remain for AWS's minimum seven-day waiting period. S3 Bucket Keys reduce KMS request frequency; their encryption context is bucket-level, so prefix-level S3 IAM remains essential. SSE-KMS does not mean all other services use the same customer key.

## Consequences
The lab demonstrates enterprise-style key scoping and rotation, and no scanner exception is added for AWS-0132. Cloud integration, encrypted upload, decrypt and deletion must be verified after approval. Until permanent key deletion, do not claim zero resources or mark the lab fully torn down.

Sources: https://docs.aws.amazon.com/AmazonS3/latest/userguide/UsingKMSEncryption.html and https://docs.aws.amazon.com/kms/latest/developerguide/deleting-keys.html.
