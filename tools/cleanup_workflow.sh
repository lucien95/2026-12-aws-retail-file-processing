#!/usr/bin/env bash
# Runner-only, called behind the reviewed sandbox environment. No local execution.
set -euo pipefail
umask 077
: "${GITHUB_ACTIONS:?runner only}" "${RUNNER_TEMP:?runner only}" "${GITHUB_SHA:?revision required}" "${GITHUB_OUTPUT:?output required}"
: "${LAB_AWS_ACCOUNT_ID:?}" "${LAB_AWS_REGION:?}" "${SLUG:?}" "${CLEANUP_MODE:?}"
[ "$GITHUB_ACTIONS" = true ] || exit 1
[ "${GITHUB_REF:-}" = refs/heads/main ] || { echo "Only main is allowed"; exit 1; }
[[ "$SLUG" =~ ^[a-z0-9][a-z0-9-]{1,38}[a-z0-9]$ ]] || exit 1
case "$CLEANUP_MODE" in preview|destroy|verify) ;; *) exit 1;; esac
if [ "$CLEANUP_MODE" != preview ]; then
  [ "${CONFIRM_SLUG:-}" = "$SLUG" ] || { echo "Confirmed slug must match"; exit 1; }
fi
if [ "$CLEANUP_MODE" = destroy ]; then
  [[ "${EXPECTED_FINGERPRINT:-}" =~ ^[a-fA-F0-9]{64}$ ]] || { echo "A reviewed preview fingerprint is required"; exit 1; }
fi
actual=$(aws sts get-caller-identity --query Account --output text)
[ "$actual" = "$LAB_AWS_ACCOUNT_ID" ] || { echo "Sandbox account mismatch"; exit 1; }
tmp=$(mktemp -d "$RUNNER_TEMP/retail-cleanup.XXXXXX")
# No raw terraform plan, state or apply logs may be published as a public artifact.
python3 tools/lab_settings.py --env backend aws > "$tmp/workload.hcl"
sed "s#labs/$SLUG/aws/terraform.tfstate#labs/$SLUG/signing/terraform.tfstate#" "$tmp/workload.hcl" > "$tmp/signing.hcl"
grep -q "labs/$SLUG/signing/terraform.tfstate" "$tmp/signing.hcl" || exit 1
for stage in workload signing; do
  if [ "$stage" = workload ]; then dir=infra/aws; else dir=signing; fi
  if ! terraform -chdir="$dir" init -input=false -lockfile=readonly -backend-config="$tmp/$stage.hcl" >"$tmp/$stage-init.log" 2>&1; then
    echo "$stage backend initialization failed; no cleanup performed"; exit 1
  fi
  if ! terraform -chdir="$dir" show -json >"$tmp/$stage-state.json" 2>"$tmp/$stage-state.err"; then
    echo "$stage state read failed; no cleanup performed"; exit 1
  fi
done
common=(--slug "$SLUG" --account "$LAB_AWS_ACCOUNT_ID" --region "$LAB_AWS_REGION" --head "$GITHUB_SHA")
if [ "$CLEANUP_MODE" != verify ]; then
  for stage in workload signing; do
    if [ "$stage" = workload ]; then dir=infra/aws; else dir=signing; fi
    count=$(python3 -c 'import json,sys; from tools.cleanup_plan import managed_count; print(managed_count(json.load(open(sys.argv[1]))))' "$tmp/$stage-state.json")
    if [ "$count" = 0 ]; then
      printf '{"complete":true,"resource_changes":[]}\n' >"$tmp/$stage-plan.json"
      continue
    fi
    if ! terraform -chdir="$dir" plan -destroy -input=false -no-color -lock-timeout=5m -out="$tmp/$stage.tfplan" >"$tmp/$stage-plan.log" 2>&1; then
      echo "$stage destroy preview failed; no deletes performed"; exit 1
    fi
    terraform -chdir="$dir" show -json "$tmp/$stage.tfplan" >"$tmp/$stage-plan.json"
    python3 tools/plan_integrity.py sha256 "$tmp/$stage.tfplan" >"$tmp/$stage.sha256"
  done
  review=(--workload "$tmp/workload-plan.json" --signing "$tmp/signing-plan.json" "${common[@]}")
  if [ "$CLEANUP_MODE" = destroy ]; then review+=(--expected "$EXPECTED_FINGERPRINT"); fi
  python3 tools/cleanup_plan.py "${review[@]}" >"$tmp/review.json"
  cat "$tmp/review.json" >> "$GITHUB_STEP_SUMMARY"
  cat "$tmp/review.json"
  if [ "$CLEANUP_MODE" = preview ]; then
    echo "status=preview" >> "$GITHUB_OUTPUT"
    exit 0
  fi
  # Delete workload first (including references to the signed artifact), signing stage second.
  for stage in workload signing; do
    if [ "$stage" = workload ]; then dir=infra/aws; else dir=signing; fi
    [ -f "$tmp/$stage.tfplan" ] || continue
    python3 tools/plan_integrity.py verify --file "$tmp/$stage.tfplan" --sha256 "$(cat "$tmp/$stage.sha256")"
    if ! terraform -chdir="$dir" apply -input=false -no-color -lock-timeout=5m "$tmp/$stage.tfplan" >"$tmp/$stage-apply.log" 2>&1; then
      echo "$stage approved cleanup failed or incomplete; stop, inspect state and preview again before retry. Never claim completion."; exit 1
    fi
  done
fi
for stage in workload signing; do
  if [ "$stage" = workload ]; then dir=infra/aws; else dir=signing; fi
  terraform -chdir="$dir" show -json >"$tmp/$stage-state.json" 2>"$tmp/$stage-state.err"
done
python3 tools/cleanup_plan.py --state-only --workload "$tmp/workload-state.json" --signing "$tmp/signing-state.json" "${common[@]}"
# Eventual consistency: retry active/unknown inventory before refusing completion. Pending KMS
# keys and canceled signing records are separately disclosed and do not count as final deletion.
for n in 1 2 3 4 5 6; do
  if python3 tools/cleanup_inventory.py --slug "$SLUG" --account "$LAB_AWS_ACCOUNT_ID" >"$tmp/inventory.json"; then
    cat "$tmp/inventory.json" >>"$GITHUB_STEP_SUMMARY"
    status=$(python3 -c 'import json,sys;print(json.load(open(sys.argv[1]))["status"])' "$tmp/inventory.json")
    echo "status=$status" >> "$GITHUB_OUTPUT"
    exit 0
  fi
  [ "$n" != 6 ] && sleep 30 || true
done
echo "Tagged active/unknown resources remain or inventory read failed. Cleanup not verified."
exit 1
