"""Read-only regional tag inventory after both reviewed destroy plans have succeeded.

Never deletes or schedules a resource. Exposes counts only. Pending KMS keys and canceled
Signer profile records are reported separately, never as permanent deletion. Other remaining
resources cause a failing status. Run only with the approved sandbox identity in the cleanup job.
"""
from __future__ import annotations
import argparse
import json
import subprocess

def classify(arns, read_key_state, read_signer_state):
    counts={"remaining":0,"kms_pending":0,"signer_canceled":0,"active_or_unknown":0}
    for arn in sorted(set(arns)):
        counts["remaining"]+=1
        parts=arn.split(":",5)
        if len(parts)!=6:
            counts["active_or_unknown"]+=1
            continue
        service=parts[2]
        if service=="kms" and parts[5].startswith("key/") and read_key_state(arn)=="PendingDeletion":
            counts["kms_pending"]+=1
        elif service=="signer" and read_signer_state(arn)=="Canceled":
            counts["signer_canceled"]+=1
        else:
            counts["active_or_unknown"]+=1
    counts["status"]="complete" if not counts["remaining"] else "pending_final_verification" if not counts["active_or_unknown"] else "active_or_unknown"
    return counts

def main():
    p=argparse.ArgumentParser()
    p.add_argument("--slug",required=True)
    p.add_argument("--account",required=True)
    a=p.parse_args()
    def aws(region,*args):
        return json.loads(subprocess.check_output(["aws","--region",region,"--output","json",*args],text=True,stderr=subprocess.DEVNULL))
    if aws("us-east-1","sts","get-caller-identity")["Account"]!=a.account:
        raise SystemExit("account mismatch")
    arns=[]
    for region in ("us-east-1","us-east-2"):
        out=aws(region,"resourcegroupstaggingapi","get-resources","--tag-filters",f"Key=lab,Values={a.slug}")
        arns.extend(r["ResourceARN"] for r in out["ResourceTagMappingList"])
    def key_state(arn):
        try:
            return aws(arn.split(":")[3],"kms","describe-key","--key-id",arn)["KeyMetadata"]["KeyState"]
        except (subprocess.CalledProcessError, KeyError, ValueError):
            return "Unknown"
    def signer_state(arn):
        try:
            return aws(arn.split(":")[3],"signer","get-signing-profile","--profile-name",arn.split("/")[-1])["status"]
        except (subprocess.CalledProcessError, KeyError, ValueError):
            return "Unknown"
    out=classify(arns,key_state,signer_state)
    print(json.dumps(out,indent=2))
    if out["status"]=="active_or_unknown":
        raise SystemExit(1)
if __name__=="__main__":
    main()
