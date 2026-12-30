# Lab repository: rules

This repository is one portfolio lab, created from `lab-template` by `/new-lab` (run from the cloudwithlucien
repo). It ends up as a case study on cloudwithlucien.com through `/publish-lab <slug>`.
Lab metadata lives in `lab.json` (the single source). Sandbox identifiers live in
`~/projects/labs/lab-bootstrap/docs/LAB-SETTINGS.md` ([contract](docs/lab-settings.md)).

## Rules

1. **Sandbox account/project only.** Refuse any other account, project, profile or credential, even
   when asked. The AWS provider pins `allowed_account_ids`; the workflows check the signed-in account.
2. **Never apply or destroy without Lucien's explicit approval.** The full AWS lab uses a protected
   two-stage cleanup preview and reviewed deletion fingerprint. TTL is a warning-only safety reminder
   until a two-stage destroy-only path is validated and explicitly approved. Never run
   `terraform apply` or `destroy` locally against the sandbox: reviewed workflow paths only.
3. **Every lab ends destroyed.** Prefer same-session cleanup after proof; verify workload and signing
   state plus both regional inventories, and distinguish KMS pending deletion. Record actual cost in
   `docs/cost.md` and final `tornDownAt` only when verified.
4. **Honesty.** The lab is labelled "lab · reference implementation". Every metric comes from captured
   evidence in `docs/evidence/` or a linked run. Anything not run is marked **NOT YET EXECUTED**.
   Never estimate a number or invent a result.
5. **ADR minimums:** compact ≥ 1, full ≥ 3 (`docs/adr/`). Never invent a decision to meet a tier.
6. **Diagrams follow the site's standard:** 1600 × 1000, left → right, amber top rule, mono title and tag.
   See cloudwithlucien `docs/adding-a-project.md` §3.
7. **Checks are hermetic:** never depend on a server, state or credentials you didn't start. `make ci`
   runs every check in containers pinned by digest, with `init -backend=false` and mock providers.

## Layout and commands

- `infra/aws`, `infra/gcp`: Terraform. Every resource is tagged/labelled `lab`, `owner`, `ttl` from
  `lab.json` (default_tags / default_labels). Delete the cloud the lab doesn't use.
- `make ci`: fmt, validate, terraform test, tflint, checkov, trivy, findings gate, gitleaks, actionlint,
  zizmor, unit tests. It needs only Docker and makes no cloud calls.
- `security/exceptions.json`: the only way to accept a Checkov/Trivy finding. Each entry needs an id,
  tool, scope, reason, owner, accepted and a `kind`:
  - `temporary`: a finding to fix. `expires` at most 30 days after it is accepted, plus an `issue`.
  - `design`: a deliberate choice. `adr` (an existing `docs/adr/NNNN-*.md` that names the check) and
    `review_by` at most 12 months after it is accepted.
  An expired or due entry fails the gate, and so does a design entry that matches no finding (the
  finding is gone, or the scanner lost sight of the resource). Gitleaks allows no exceptions.
- Workflows: ci.yml (no credentials); plan.yml (plan identity; saved plan to the private state bucket's
  `plans/`, PR comment = counts + addresses + SHA-256, never values); apply.yml (the merged PR's plan only,
  SHA-256 verified, `sandbox` approval, apply identity); destroy.yml (manual + TTL); tool-updates.yml
  (monthly check of pinned images). OIDC/WIF only; actions pinned to commit SHAs; top-level
  `permissions: {}`. Never print plan text or values in a public log.
- `lab.json` `ttl` is at most 14 days after `createdAt` (`tools/lab_meta.py`, Terraform precondition).
- `docs/`: problem, ADRs, evidence, failure test, cost, runbook, interview, Medium draft.
  `portfolio/<slug>.mdx` follows the site's project template.
