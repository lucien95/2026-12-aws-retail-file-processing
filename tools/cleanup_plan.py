"""Fail closed unless the exact reviewed workload+signing deletion inventory matches.

This does NOT run Terraform or call AWS. It consumes saved destroy-plan JSON in a private
runner directory and emits only resource addresses/counts and a fingerprint. Raw identities
are included in the hash, never printed. It rejects creates, updates, replacements, forgets,
untracked/no-op managed resources and resources outside the lab's explicit scope.
"""
from __future__ import annotations
import argparse
import hashlib
import json
import re
from pathlib import Path

# Provider-managed child/configuration resources cannot all carry tags. Exact policy
# is intentionally restricted to resource addresses in THIS lab. Other labs must review
# their own manifest rather than adding broad type or prefix exceptions.
UNSUPPORTED_TAGS = {
    "workload": {
        "terraform_data.lab_metadata", "terraform_data.region_guard", "terraform_data.signed_release_guard",
        "aws_iam_role_policy.worker", "aws_iam_role_policy.replication", "aws_iam_role_policy.flow",
        "aws_sqs_queue_policy.s3_publish", "aws_sqs_queue_redrive_allow_policy.dead_letter",
        "aws_lambda_event_source_mapping.input", "aws_lambda_code_signing_config.worker",
        "aws_route_table_association.private[0]", "aws_route_table_association.private[1]",
        "aws_default_security_group.restrict",
    } | {f"{typ}.{name}" for typ, names in {
        "aws_s3_bucket_public_access_block": ("input", "replica", "audit_primary", "audit_replica"),
        "aws_s3_bucket_ownership_controls": ("input", "replica", "audit_primary", "audit_replica"),
        "aws_s3_bucket_versioning": ("input", "replica", "audit_primary", "audit_replica"),
        "aws_s3_bucket_server_side_encryption_configuration": ("input", "replica", "audit_primary", "audit_replica"),
        "aws_s3_bucket_lifecycle_configuration": ("input", "replica", "audit_primary", "audit_replica"),
        "aws_s3_bucket_policy": ("tls", "replica", "audit_primary", "audit_replica"),
        "aws_s3_bucket_notification": ("input",),
        "aws_s3_bucket_logging": ("input", "replica"),
        "aws_s3_bucket_replication_configuration": ("input",),
    }.items() for name in names},
    "signing": {f"{typ}.{name}" for typ, names in {
        "aws_s3_bucket_public_access_block": ("artifact", "audit"),
        "aws_s3_bucket_ownership_controls": ("artifact", "audit"),
        "aws_s3_bucket_versioning": ("artifact", "audit"),
        "aws_s3_bucket_server_side_encryption_configuration": ("artifact", "audit"),
        "aws_s3_bucket_lifecycle_configuration": ("artifact", "audit"),
        "aws_s3_bucket_policy": ("tls", "audit"),
        "aws_s3_bucket_logging": ("artifact",),
    }.items() for name in names},
}
NEVER = {"aws_budgets_budget", "aws_iam_openid_connect_provider"}
ADDRESS = re.compile(r"^[a-z_][a-z_0-9]*\.[a-z_][a-z_0-9]*(?:\[\d+\])?$")

def digest(data):
    return hashlib.sha256(json.dumps(data, sort_keys=True, separators=(",", ":")).encode()).hexdigest()

def inventory(show, stage, slug, account):
    if stage not in UNSUPPORTED_TAGS:
        raise ValueError("unexpected stage")
    if show.get("errored") or show.get("complete") is False or show.get("deferred_changes"):
        raise ValueError("incomplete or deferred plan")
    seen = set()
    rows = []
    for r in show.get("resource_changes", []):
        addr = r.get("address", "")
        change = r.get("change", {})
        actions = change.get("actions")
        before = change.get("before")
        if r.get("mode") == "data":
            if actions not in (["read"], ["no-op"], ["delete"]):
                raise ValueError("unexpected data action")
            continue
        if actions == ["no-op"] and before is None:
            continue
        if r.get("mode") != "managed" or actions != ["delete"] or change.get("after") is not None:
            raise ValueError(f"non-delete managed action: {addr}")
        if not ADDRESS.fullmatch(addr) or addr in seen or r.get("type") in NEVER:
            raise ValueError("unexpected/duplicate address or protected resource type")
        if not isinstance(before, dict):
            raise ValueError(f"missing prior state: {addr}")
        tags = before.get("tags_all") or before.get("tags") or {}
        if not isinstance(tags, dict):
            raise ValueError("malformed tags")
        if tags.get("lab") != slug:
            if tags.get("lab") is not None or addr not in UNSUPPORTED_TAGS[stage]:
                raise ValueError(f"resource is outside the lab or not an approved untaggable child: {addr}")
        # Bucket config child must target a lab bucket with the intended account in its name.
        bucket = before.get("bucket")
        if bucket is not None and (not isinstance(bucket, str) or not bucket.startswith("lab-") or account not in bucket or bucket.startswith("lab-state-") or bucket.startswith("lab-log-")):
            raise ValueError(f"bucket child points outside expected lab scope: {addr}")
        if r.get("type") == "aws_s3_bucket":
            name = before.get("bucket") or before.get("id")
            if not isinstance(name, str) or not name.startswith("lab-") or account not in name or name.startswith("lab-state-"):
                raise ValueError(f"protected or foreign bucket: {addr}")
        if r.get("type") == "aws_iam_role" and (before.get("path") != "/lab/" or not str(before.get("name", "")).startswith("lab-") or str(before.get("name", "")).startswith("lab-bootstrap")):
            raise ValueError(f"protected or foreign IAM role: {addr}")
        role = before.get("role")
        if r.get("type") == "aws_iam_role_policy" and (not isinstance(role, str) or not role.startswith("lab-") or role.startswith("lab-bootstrap")):
            raise ValueError(f"foreign role: {addr}")
        identifier = before.get("id") or before.get("arn") or before.get("name")
        if not isinstance(identifier, str) or not identifier:
            raise ValueError(f"missing resource identity: {addr}")
        seen.add(addr)
        rows.append({"address": addr, "identity_hash": digest([r.get("type"), identifier])})
    return sorted(rows, key=lambda row: row["address"])

def preview(workload, signing, slug, account, region, head):
    if not re.fullmatch(r"[a-z0-9][a-z0-9-]{1,38}[a-z0-9]", slug):
        raise ValueError("invalid lab slug")
    if not re.fullmatch(r"\d{12}", account) or account == "000000000000":
        raise ValueError("invalid account")
    if region not in {"us-east-1","us-east-2"} or not re.fullmatch(r"[a-f0-9]{40}", head):
        raise ValueError("invalid region or revision")
    inventories={stage: inventory(plan, stage, slug, account) for stage, plan in (("workload",workload),("signing",signing))}
    fingerprint=digest({"slug":slug,"account":account,"region":region,"head":head,"inventories":inventories})
    return {"fingerprint":fingerprint,"counts":{s:len(rows) for s,rows in inventories.items()},"addresses":{s:[row["address"] for row in rows] for s,rows in inventories.items()}}

def managed_count(show):
    def managed(mod):
        own=[r for r in mod.get("resources",[]) if r.get("mode")=="managed"]
        return own+sum([managed(m) for m in mod.get("child_modules",[])],[])
    root=(show.get("values") or {}).get("root_module") or {}
    return len(managed(root))

def check_state(show, stage):
    count=managed_count(show)
    if count:
        raise ValueError(f"{stage} still has {count} managed state resources")

def main():
    p=argparse.ArgumentParser()
    p.add_argument("--workload",required=True)
    p.add_argument("--signing",required=True)
    p.add_argument("--slug",required=True)
    p.add_argument("--account",required=True)
    p.add_argument("--region",required=True)
    p.add_argument("--head",required=True)
    p.add_argument("--expected")
    p.add_argument("--state-only",action="store_true")
    args=p.parse_args()
    files=[json.loads(Path(name).read_text()) for name in (args.workload,args.signing)]
    try:
        if args.state_only:
            check_state(files[0],"workload")
            check_state(files[1],"signing")
            print("Verified both Terraform states contain no managed resources.")
            return
        out=preview(*files,args.slug,args.account,args.region,args.head)
        if args.expected and args.expected.lower()!=out["fingerprint"]:
            raise ValueError("reviewed deletion inventory fingerprint differs; preview again")
        print(json.dumps(out,indent=2))
    except ValueError as exc:
        raise SystemExit(f"Cleanup halted: {exc}") from None

if __name__=="__main__":
    main()
