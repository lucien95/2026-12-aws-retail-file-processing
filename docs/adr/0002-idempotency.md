# ADR 0002: Conditional result writes

## Context
A duplicate S3 notification or worker retry must not create two processing results.

## Options considered
In-memory cache (cheap but lost across workers); DynamoDB conditional PutItem (durable and atomic).

## Decision
Approved: hash bucket, decoded key and S3 version ID; use conditional PutItem with attribute_not_exists. Read exact version.

## Trade-offs accepted
Duplicates can repeat CSV parsing; no external effects beyond the single conditional result write. Distinct versions of a file are intentionally distinct results.

## Consequences
Concurrent repeats cannot create duplicate result records. A future downstream publisher would require its own outbox/idempotency design.
