# ADR 0001: SQS as a processing buffer

## Context
Bursty uploads, duplicate events, and poison files require retry isolation.

## Options considered
Direct S3 to Lambda (simple but less explicit backlog/replay control); S3 to standard SQS to Lambda (visible backlog, bounded worker concurrency and DLQ).

## Decision
Approved: S3 to standard SQS and Lambda; partial batch response, 180-second visibility, 25-second function timeout, five receives before DLQ.

## Trade-offs accepted
Additional queue operations and at-least-once delivery; no ordering guarantees.

## Consequences
Backpressure and failure isolation are observable. Worker must handle duplicate events. Test replay and a poison file.
