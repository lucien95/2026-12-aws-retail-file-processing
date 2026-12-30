"""Process versioned retail CSV objects; one immutable result per object version."""
import csv
import hashlib
import io
import json
import logging
import os
from decimal import Decimal, InvalidOperation
from urllib.parse import unquote_plus

LOG = logging.getLogger(__name__)
LOG.setLevel(logging.INFO)
MAX_BYTES = 1_048_576
REQUIRED_HEADERS = ["store_id", "sku", "quantity", "unit_price"]
MAX_ROWS = 10_000

def summarize(data):
    if len(data) > MAX_BYTES:
        raise ValueError("file exceeds size limit")
    reader = csv.DictReader(io.StringIO(data.decode("utf-8-sig"), newline=""), strict=True)
    if reader.fieldnames != REQUIRED_HEADERS:
        raise ValueError("invalid CSV schema")
    rows = units = 0
    revenue = Decimal("0")
    for row in reader:
        if None in row or any(v is None or not v.strip() for v in row.values()):
            raise ValueError("missing or extra fields")
        try:
            quantity = int(row["quantity"])
            price = Decimal(row["unit_price"])
            if not price.is_finite() or price < 0 or price > Decimal("1000000") or price.as_tuple().exponent < -2:
                raise ValueError("invalid price")
            if quantity < 0 or quantity > 1_000_000:
                raise ValueError("invalid quantity")
        except (InvalidOperation, ValueError):
            raise ValueError("invalid numeric fields") from None
        rows += 1
        if rows > MAX_ROWS:
            raise ValueError("too many rows")
        units += quantity
        revenue += quantity * price
    if rows == 0:
        raise ValueError("empty CSV")
    return {"row_count": rows, "unit_count": units, "revenue": str(revenue.quantize(Decimal("0.01")))}

def process_message(message, s3, ddb, bucket, table):
    event = json.loads(message["body"])
    if event.get("Event") == "s3:TestEvent":
        return 0
    records = event.get("Records")
    if not isinstance(records, list) or not records:
        raise ValueError("missing S3 records")
    completed = 0
    for record in records:
        if record.get("eventSource") != "aws:s3" or not record.get("eventName", "").startswith("ObjectCreated:"):
            raise ValueError("unexpected event")
        source = record["s3"]["bucket"]["name"]
        obj = record["s3"]["object"]
        key = unquote_plus(obj["key"])
        version = obj.get("versionId")
        if source != bucket or not key.startswith("incoming/") or not key.endswith(".csv") or not version or version == "null":
            raise ValueError("unexpected bucket, key or version")
        identity = hashlib.sha256(json.dumps([source, key, version], separators=(",", ":")).encode()).hexdigest()
        response = s3.get_object(Bucket=source, Key=key, VersionId=version)
        body = response["Body"]
        try:
            summary = summarize(body.read(MAX_BYTES + 1))
        finally:
            body.close()
        item = {"object_version_id": {"S": identity}, "bucket": {"S": source}, "key": {"S": key}, "version_id": {"S": version},
                "rows": {"N": str(summary["row_count"])}, "units": {"N": str(summary["unit_count"])}, "revenue": {"N": summary["revenue"]}}
        try:
            ddb.put_item(TableName=table, Item=item, ConditionExpression="attribute_not_exists(object_version_id)")
            LOG.info("file result created")
            completed += 1
        except Exception as exc:
            if getattr(exc, "response", {}).get("Error", {}).get("Code") != "ConditionalCheckFailedException":
                raise
            LOG.info("duplicate result suppressed")
    return completed

def handle(event, s3, ddb, bucket, table):
    failures = []
    for message in event["Records"]:
        try:
            process_message(message, s3, ddb, bucket, table)
        except Exception as exc:
            # Log only the exception class, never file contents or potentially sensitive keys.
            LOG.warning("message processing failed: %s", type(exc).__name__)
            failures.append({"itemIdentifier": message["messageId"]})
    return {"batchItemFailures": failures}

def lambda_handler(event, context):
    import boto3
    return handle(event, boto3.client("s3"), boto3.client("dynamodb"),
                  os.environ["INPUT_BUCKET"], os.environ["RESULTS_TABLE"])
