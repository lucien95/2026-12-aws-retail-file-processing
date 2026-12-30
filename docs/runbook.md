# Runbook

Status: **NOT YET EXECUTED**

## One-time repository setup (print these, then Lucien runs them)

Replace `<repo>` with the lab repository name. `120702469` is the GitHub user id of `lucien95`.

```sh
# Masked repository settings from the private registration (identifiers, not static credentials)
python3 tools/lab_settings.py gh-vars --repo lucien95/<repo>

# OIDC subject: include the branch, so lab-bootstrap's AWS roles can require main even for
# environment jobs (repo:lucien95/<repo>:environment:sandbox:ref:refs/heads/main). `check` must pass
# before the environments are created; it fails if the template is anything else.
bash tools/oidc_subject.sh set lucien95/<repo>
bash tools/oidc_subject.sh check lucien95/<repo>

# "sandbox": apply and manual destroy wait for Lucien's approval; main branch only
gh api -X PUT repos/lucien95/<repo>/environments/sandbox --input - <<'JSON'
{"reviewers":[{"type":"User","id":120702469}],"prevent_self_review":false,
 "deployment_branch_policy":{"protected_branches":false,"custom_branch_policies":true}}
JSON
gh api -X POST repos/lucien95/<repo>/environments/sandbox/deployment-branch-policies -f name=main -f type=branch

# "sandbox-ttl": no reviewers, main only; usable only by the scheduled destroy (destroy-only identity)
gh api -X PUT repos/lucien95/<repo>/environments/sandbox-ttl --input - <<'JSON'
{"deployment_branch_policy":{"protected_branches":false,"custom_branch_policies":true}}
JSON
gh api -X POST repos/lucien95/<repo>/environments/sandbox-ttl/deployment-branch-policies -f name=main -f type=branch

# Let the teardown job open its PR
gh api -X PUT repos/lucien95/<repo>/actions/permissions/workflow \
  -f default_workflow_permissions=read -F can_approve_pull_request_reviews=true
```

## Operate

- **Plan:** open a PR. plan.yml runs the plan with the plan identity.
  - **Where the plan goes:** the saved plan is written to `plans/<slug>/<run-id>.tfplan` in the private
    state bucket (S3 / GCS). Only the plan identity can write there and only the apply identity can read;
    a lifecycle rule deletes it after 1 day.
  - **What the PR sees:** one comment per cloud with **only** the action counts, the resource addresses
    and the plan's SHA-256. No attribute values, account/project IDs or plan text appear in comments,
    logs or artifacts, because the repository is public. Raw errors are not printed; reproduce privately.
  - **To read the values:** download the object with the plan identity's access, or plan locally against
    the sandbox with read-only credentials.
- **Apply:** merge the PR (it must be up to date with main), then approve the `sandbox` deployment in the
  apply run.
  - **What apply checks:** that the merged tree equals the PR's head tree, and takes the run id and
    SHA-256 from plan.yml's comment for that head commit. It downloads that object with the apply identity
    and recomputes the SHA-256.
  - **If the hash doesn't match, apply fails.** If it matches, it applies that file and nothing else.
  - **If apply fails:** a stale plan (state changed since), a plan older than 1 day, or a PR that wasn't up
    to date: open a new PR to re-plan. Infra changes pushed directly to main never apply.
  - **Outputs:** apply logs are suppressed; only status is public. No real account, resource, or artifact identifiers are committed.
- **Extend:** change `ttl` in `lab.json` in a PR, at most 14 days after `createdAt`
  (tools/lab_meta.py and the Terraform precondition both reject more). Longer means a new lab.
- **Destroy now:** use the two-stage preview/approved destroy/verify steps below.
- **TTL reminder:** warn 24 h before expiration; automatic deletion is disabled for this full lab
  until a safe both-stage destroy-only fallback is validated and explicitly approved. Never rely on
  a scheduled GitHub workflow as the sole safeguard. No automatic public teardown PR.

## Lab-specific procedures

NOT YET EXECUTED: how to check it works, where the dashboards are, and how to recover from the failure test.

### Retail proof (planned)
Upload app/sample-valid.csv to incoming/daily.csv after approval. Inspect DynamoDB for two rows, five units and revenue 37.00; record the exact version. Replay that event using the approved sandbox queue, verify the count remains one. Upload the invalid sample, observe DLQ and CloudWatch alarm. Capture evidence with timestamps. Upload corrected version. No cloud steps yet.

### Encryption and teardown — planned
The S3 input bucket defaults to the dedicated KMS key with S3 Bucket Keys. Use an approved uploader with scoped s3:PutObject and kms:GenerateDataKey (multipart also needs kms:Decrypt). Omitting encryption headers uses the default; if explicitly requesting SSE-KMS use the exact key ARN. Verify object encryption and version using an approved read-only check. Lambda decrypt is scoped to S3 and the input bucket encryption context. Terraform destroy schedules the customer key for deletion, with a minimum seven-day waiting period. Keep strict tag verification; it may fail while the key is PendingDeletion. Record the key state and deletion date with approved read-only access, separately verify other resources, and rerun teardown verification after permanent deletion. Never mark torn-down early.

The input lifecycle rule aborts abandoned multipart uploads after one day, but preserves completed object versions until approved lab teardown. Before live use, verify the bootstrap destroy role can remove bucket notification/encryption/versioning/lifecycle controls as required by the provider; do not broaden permissions or bypass the deploy gate without review.

Production-style prerequisites: complete AWS-only bootstrap with the dedicated sandbox and approved US East primary region, verify Signer permissions and separate signing root state, run approved signing job and review manifest. Main plan refuses an absent signed release. Confirm endpoints, encryption, replica object arrival, access/flow logs and unsigned-artifact rejection in sandbox. Keep strict teardown: destroy workload before artifact stage, verify both states and delayed KMS deletion, preserve evidence. Existing bootstrap destroy-role allowlist must be reviewed for all new resource/API delete operations; do not apply until compatible.

Cost discipline approved: build, deploy only after explicit approved plan, prove synthetic integration, record and export evidence, request immediate same-session teardown approval, destroy workload and signing stage, verify both regional inventories and KMS pending deletion and final deletion. Use saved plans and scoped cleanup roles only, never blanket account sweeps or unapproved deletes. Bootstrap state/roles/budget are separate reusable infrastructure; their retention is a separate owner decision. Review exact cleanup API permissions before applying anything.

### Same-session reviewed cleanup (supersedes the legacy teardown instructions above)
1. Capture live synthetic sample results, event replay/duplicates, observed DLQ and alarm, signed-code and KMS/replica evidence, timings and relevant logs; keep data sanitized.
2. From the approved main branch of this lab's repo, use Actions → destroy → Run workflow → mode preview. Protected sandbox approval allows read-only planning of both workload and signer states. The run summary shows delete counts, addresses and a 64-character inventory fingerprint. No raw plan, credentials, resource IDs or state are published.
3. Review the resource set and approve this separately. Dispatch mode destroy with exact lab slug and reviewed fingerprint, then approve protected environment. The runner refreshes both states, rejects all non-delete actions, wrong account, foreign objects and changed deletion inventory, verifies saved plan file hashes, then applies its reviewed deletion scope workload first, signing second. A changed fingerprint forces a fresh preview. Never run a blanket account-wide destroy.
4. Verify both states are empty and query tags in both Virginia and Ohio. If active/unknown resources remain, fail and investigate; if only keys pending deletion or canceled Signer records remain, record pending final verification without falsely claiming zero resources. Use mode verify to recheck later. KMS keys scheduled for deletion have a waiting period; record scheduled states and final observed absence.
5. No automatic public PR after teardown. Atlas prepares documentation and case-study changes; Lucien approves publishing. Keep the hourly TTL warning as backstop; auto-delete TTL is disabled in this full lab until BOTH stage cleanup roles and explicit fallback approval are validated. Do not leave a workload running while waiting for this. The account-level bootstrap is separate.

**Immutable OIDC and public-log gate:** New GitHub repositories use immutable owner/repository IDs. Register exactly one active repo via the private bootstrap registration helper and approve its reviewed trust plan. Keep cloud workflows disabled while reviewing repository settings. Use masked Actions secrets (not static AWS keys) for identifiers, including the state CMK ARN and privately reviewed signed release manifest. Never commit real AWS manifests or state.
