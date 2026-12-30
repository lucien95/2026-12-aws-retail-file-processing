# Runbook

Status: **NOT YET EXECUTED**

## One-time repository setup (print these, then Lucien runs them)

Replace `<repo>` with the lab repository name. `120702469` is the GitHub user id of `lucien95`.

```sh
# Repository variables from LAB-SETTINGS.md (identifiers, not secrets)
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
    logs or artifacts, because the repository is public. Only errors are printed when a plan fails.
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
  - **Outputs:** apply prints resource IDs and non-sensitive outputs to the public log, so mark anything
    private `sensitive = true`.
- **Extend:** change `ttl` in `lab.json` in a PR, at most 14 days after `createdAt`
  (tools/lab_meta.py and the Terraform precondition both reject more). Longer means a new lab.
- **Destroy now:** Actions → destroy → Run workflow, then approve `sandbox`.
- **Automatic destroy:** the warning issue opens 24 h before `ttl` ends. After that, the hourly run
  destroys through `sandbox-ttl`, checks that nothing tagged `lab=<slug>` remains, and opens a PR
  recording `tornDownAt`. GitHub disables schedules in public repos after 60 days without
  activity, so a lab must not outlive that.

## Lab-specific procedures

NOT YET EXECUTED: how to check it works, where the dashboards are, and how to recover from the failure test.

### Retail proof (planned)
Upload app/sample-valid.csv to incoming/daily.csv after approval. Inspect DynamoDB for two rows, five units and revenue 37.00; record the exact version. Replay that event using the approved sandbox queue, verify the count remains one. Upload the invalid sample, observe DLQ and CloudWatch alarm. Capture evidence with timestamps. Upload corrected version. No cloud steps yet.

### Encryption and teardown — planned
The S3 input bucket defaults to the dedicated KMS key with S3 Bucket Keys. Use an approved uploader with scoped s3:PutObject and kms:GenerateDataKey (multipart also needs kms:Decrypt). Omitting encryption headers uses the default; if explicitly requesting SSE-KMS use the exact key ARN. Verify object encryption and version using an approved read-only check. Lambda decrypt is scoped to S3 and the input bucket encryption context. Terraform destroy schedules the customer key for deletion, with a minimum seven-day waiting period. Keep strict tag verification; it may fail while the key is PendingDeletion. Record the key state and deletion date with approved read-only access, separately verify other resources, and rerun teardown verification after permanent deletion. Never mark torn-down early.

The input lifecycle rule aborts abandoned multipart uploads after one day, but preserves completed object versions until approved lab teardown. Before live use, verify the bootstrap destroy role can remove bucket notification/encryption/versioning/lifecycle controls as required by the provider; do not broaden permissions or bypass the deploy gate without review.

Production-style prerequisites: complete AWS-only bootstrap with the dedicated sandbox and approved US East primary region, verify Signer permissions and separate signing root state, run approved signing job and review manifest. Main plan refuses an absent signed release. Confirm endpoints, encryption, replica object arrival, access/flow logs and unsigned-artifact rejection in sandbox. Keep strict teardown: destroy workload before artifact stage, verify both states and delayed KMS deletion, preserve evidence. Existing bootstrap destroy-role allowlist must be reviewed for all new resource/API delete operations; do not apply until compatible.

Cost discipline approved: build, deploy only after explicit approved plan, prove synthetic integration, record and export evidence, request immediate same-session teardown approval, destroy workload and signing stage, verify both regional inventories and KMS pending deletion and final deletion. Use saved plans and scoped cleanup roles only, never blanket account sweeps or unapproved deletes. Bootstrap state/roles/budget are separate reusable infrastructure; their retention is a separate owner decision. Review exact cleanup API permissions before applying anything.
