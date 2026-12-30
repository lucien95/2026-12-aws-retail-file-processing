import io
import json
import unittest
from pathlib import Path
from zipfile import ZipFile
from app.handler import summarize, handle, process_message, MAX_BYTES

ROOT = Path(__file__).resolve().parents[1]
VALID = (ROOT / "app/sample-valid.csv").read_bytes()
INVALID = (ROOT / "app/sample-invalid.csv").read_bytes()

class FakeS3:
    def __init__(self, objects):
        self.objects = objects
        self.calls = []
    def get_object(self, **kw):
        self.calls.append(kw)
        return {"Body": io.BytesIO(self.objects[kw["VersionId"]])}

class Duplicate(Exception):
    response = {"Error": {"Code": "ConditionalCheckFailedException"}}

class FakeDDB:
    def __init__(self):
        self.items = {}
    def put_item(self, **kw):
        assert kw["ConditionExpression"] == "attribute_not_exists(object_version_id)"
        key = kw["Item"]["object_version_id"]["S"]
        if key in self.items:
            raise Duplicate()
        self.items[key] = kw["Item"]

def msg(version="v1", message_id="m1", bucket="test-input"):
    return {"messageId": message_id, "body": json.dumps({"Records": [{"eventSource": "aws:s3", "eventName": "ObjectCreated:Put",
        "s3": {"bucket": {"name": bucket}, "object": {"key": "incoming%2Fdaily.csv", "versionId": version}}}]})}

class Retail(unittest.TestCase):
    def setUp(self):
        self.s3 = FakeS3({"v1": VALID, "v2": INVALID, "v3": VALID})
        self.db = FakeDDB()

    def test_valid_aggregates(self):
        self.assertEqual(summarize(VALID), {"row_count": 2, "unit_count": 5, "revenue": "37.00"})

    def test_malformed_rejected(self):
        for data in [INVALID, b"", b"x,y\n1,2", b"store_id,sku,quantity,unit_price\na,b,1,NaN", b"a"* (MAX_BYTES+1)]:
            with self.subTest(size=len(data)), self.assertRaises(ValueError):
                summarize(data)

    def test_versioned_read_and_duplicate(self):
        self.assertEqual(process_message(msg(), self.s3, self.db, "test-input", "results"), 1)
        self.assertEqual(process_message(msg(), self.s3, self.db, "test-input", "results"), 0)
        self.assertEqual(len(self.db.items), 1)
        self.assertEqual(self.s3.calls[0], {"Bucket": "test-input", "Key": "incoming/daily.csv", "VersionId": "v1"})
        self.assertEqual(process_message(msg("v3"), self.s3, self.db, "test-input", "results"), 1)
        self.assertEqual(len(self.db.items), 2)

    def test_only_failed_message_retries(self):
        result = handle({"Records": [msg(), msg("v2", "bad"), msg("v3", "good")]}, self.s3, self.db, "test-input", "results")
        self.assertEqual(result, {"batchItemFailures": [{"itemIdentifier": "bad"}]})
        self.assertEqual(len(self.db.items), 2)

    def test_foreign_bucket_rejected_without_io(self):
        result = handle({"Records": [msg(bucket="foreign")]}, self.s3, self.db, "test-input", "results")
        self.assertEqual(result, {"batchItemFailures": [{"itemIdentifier": "m1"}]})
        self.assertEqual(self.s3.calls, [])

    def test_packaged_source_matches(self):
        with ZipFile(ROOT / "app/lambda.zip") as artifact:
            self.assertEqual(artifact.namelist(), ["handler.py"])
            self.assertEqual(artifact.read("handler.py"), (ROOT / "app/handler.py").read_bytes())
