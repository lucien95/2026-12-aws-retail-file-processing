# ADR 0007: Explicit confirmation inputs for operational teardown

## Context

The full local scan reports Checkov CKV_GHA_7 at `on(destroy)` in `.github/workflows/destroy.yml`. The rule constrains manual inputs to protect the integrity of software builds. This workflow produces no release artifact: it previews, destroys or verifies the scoped AWS lab. Lucien separately approved this teardown-only disposition on 2026-12-29 Eastern.

## Options considered

- Remove the manual slug and fingerprint inputs to satisfy the build-oriented rule; this would lose deliberate binding of the reviewed deletion set unless the workflow is redesigned.
- Disable CKV_GHA_7 globally; this would weaken artifact-building workflows and is not acceptable.
- Retain the operational confirmation inputs and document one exact-workflow exception, subject to review.

## Decision

Use the exact path `.github/workflows/destroy.yml` for CKV_GHA_7 only. Manual inputs enter shell code via environment variables, not script interpolation. Require a constrained mode, exact matching lab slug, 64-character deletion fingerprint, protected sandbox environment and main-branch ref, verified AWS identity, two delete-only previews bound to account, region, revision and inventory, saved plan SHA-256 verification and final inventory/state checks. Scheduled TTL remains warning-only. No other workflow, resource or check is exempted. Revisit by 2027-03-29 and if this workflow begins building artifacts or its approval model changes.

Reference: [Checkov GitHub Actions policy index](https://github.com/bridgecrewio/checkov/blob/main/docs/5.Policy%20Index/github_actions.md).

## Trade-offs accepted

The static build rule is intentionally accepted on this operational workflow, not bypassed everywhere. Users must review the preview fingerprint and authorize the protected environment before deletion; the extra manual step protects against an unintended resource set. If deployment drift changes the reviewed inventory, stop and re-preview. The lab's AWS teardown has not been exercised live.

## Consequences

All build workflows remain subject to CKV_GHA_7. The gate must still fail if another workflow reports the rule. No existing removal protections are changed; no deletion is authorized by this ADR. Validate the actual workflow only through separately authorized live testing.
