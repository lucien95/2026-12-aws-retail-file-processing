"""Stage a signed release only after explicit external-action approval.

No automatic execution. Use a dedicated short-lived sandbox signing profile
with only the required S3, KMS and Signer permissions.
"""
import argparse
import hashlib
import json
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]

def main():
    p = argparse.ArgumentParser()
    p.add_argument("--profile", required=True)
    p.add_argument("--account", required=True)
    p.add_argument("--region", required=True)
    p.add_argument("--bucket", required=True)
    p.add_argument("--signing-profile", required=True)
    p.add_argument("--approved", action="store_true")
    a = p.parse_args()
    if not a.approved:
        p.error("requires separate explicit approval before AWS calls")
    def aws(*args):
        return json.loads(subprocess.check_output(["aws", "--profile", a.profile, "--region", a.region, "--output", "json", *args], text=True))
    identity = aws("sts", "get-caller-identity")
    if identity["Account"] != a.account:
        raise SystemExit("account mismatch; stopped")
    if a.region not in {"us-east-1", "us-east-2"}:
        raise SystemExit("review region before signing")
    expected_bucket = f"lab-retail-artifact-{a.account}-{a.region}"
    if a.bucket != expected_bucket:
        raise SystemExit("unexpected artifact bucket")
    profile = aws("signer", "get-signing-profile", "--profile-name", a.signing_profile)
    if profile.get("status") != "Active" or profile.get("platformId") != "AWSLambda-SHA384-ECDSA":
        raise SystemExit("signing profile is not active for Lambda")
    archive = ROOT / "app/lambda.zip"
    digest = hashlib.sha256(archive.read_bytes()).hexdigest()
    key = f"unsigned/{digest}.zip"
    put = aws("s3api", "put-object", "--bucket", a.bucket, "--key", key, "--body", str(archive))
    version = put.get("VersionId")
    if not version or version == "null":
        raise SystemExit("artifact bucket versioning is required")
    job = aws("signer", "start-signing-job", "--profile-name", a.signing_profile,
              "--source", json.dumps({"s3": {"bucketName": a.bucket, "key": key, "version": version}}),
              "--destination", json.dumps({"s3": {"bucketName": a.bucket, "prefix": f"signed/{digest}/"}}))
    subprocess.run(["aws", "--profile", a.profile, "--region", a.region, "signer", "wait", "successful-signing-job", "--job-id", job["jobId"]], check=True)
    result = aws("signer", "describe-signing-job", "--job-id", job["jobId"])
    if result.get("status") != "Succeeded" or result.get("profileVersion") != profile.get("profileVersion"):
        raise SystemExit("signing failed or profile version changed")
    obj = result["signedObject"]["s3"]
    if obj["bucketName"] != a.bucket or not obj["key"].startswith(f"signed/{digest}/"):
        raise SystemExit("unexpected signed object")
    head = aws("s3api", "head-object", "--bucket", a.bucket, "--key", obj["key"])
    signed_version = head.get("VersionId")
    if not signed_version or signed_version == "null":
        raise SystemExit("signed artifact must be immutable by version")
    manifest = {"signed_release": {"bucket": a.bucket, "key": obj["key"], "version": signed_version,
                                    "signing_profile_arn": profile["profileVersionArn"]}}
    # Print for separate human review; no automatic change to release manifest or Git.
    print(json.dumps(manifest, indent=2))

if __name__ == "__main__":
    main()
