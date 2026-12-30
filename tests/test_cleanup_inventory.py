import unittest
from tools.cleanup_inventory import classify

K="arn:aws:kms:us-east-1:111111111111:key/mock"
S="arn:aws:signer:us-east-1:111111111111:/signing-profiles/mock"
B="arn:aws:s3:::lab-mock"

class Inventory(unittest.TestCase):
    def test_no_remaining(self):
        self.assertEqual(classify([],lambda _: "",lambda _: "")["status"],"complete")
    def test_pending_not_complete_and_deduped(self):
        result=classify([K,K,S],lambda _: "PendingDeletion",lambda _: "Canceled")
        self.assertEqual(result["status"],"pending_final_verification")
        self.assertEqual(result["kms_pending"],1)
        self.assertEqual(result["signer_canceled"],1)
    def test_any_active_fails_closed(self):
        result=classify([K,B],lambda _: "PendingDeletion",lambda _: "Canceled")
        self.assertEqual(result["status"],"active_or_unknown")
        self.assertEqual(result["active_or_unknown"],1)
