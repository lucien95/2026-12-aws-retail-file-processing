import unittest
from tools.cleanup_plan import preview, inventory, check_state

SLUG="aws-retail-file-processing"
ACCOUNT="111111111111"
HEAD="a"*40

def resource(addr, kind, name, actions=None, tags=True, **fields):
    before={"id":name,**fields}
    if tags:
        before["tags_all"]={"lab":SLUG,"owner":"lucien"}
    return {"address":addr,"type":kind,"mode":"managed","change":{"actions":actions or ["delete"],"before":before,"after":None}}

def plan(*rs):
    return {"resource_changes":list(rs)}

class Cleanup(unittest.TestCase):
    def test_dual_stage_fingerprint_stable_and_id_changes_detected(self):
        w=plan(resource("aws_kms_key.input","aws_kms_key","key-1"))
        s=plan(resource("aws_kms_key.artifact","aws_kms_key","key-2"))
        a=preview(w,s,SLUG,ACCOUNT,"us-east-1",HEAD)
        self.assertEqual(a["counts"],{"workload":1,"signing":1})
        self.assertEqual(a,preview(w,s,SLUG,ACCOUNT,"us-east-1",HEAD))
        self.assertNotIn("key-1",str(a))
        b=preview(w,plan(resource("aws_kms_key.artifact","aws_kms_key","key-3")),SLUG,ACCOUNT,"us-east-1",HEAD)
        self.assertNotEqual(a["fingerprint"],b["fingerprint"])
        self.assertNotEqual(a["fingerprint"],preview(w,s,SLUG,ACCOUNT,"us-east-2",HEAD)["fingerprint"])

    def test_reject_create_update_replace_forget_and_foreign(self):
        for action in (["create"],["update"],["delete","create"],["forget"],["no-op"]):
            with self.subTest(action=action), self.assertRaises(ValueError):
                inventory(plan(resource("aws_kms_key.input","aws_kms_key","key-1",actions=action)),"workload",SLUG,ACCOUNT)
        with self.assertRaises(ValueError):
            inventory(plan(resource("aws_kms_key.input","aws_kms_key","unknown",tags=False)),"workload",SLUG,ACCOUNT)
        with self.assertRaises(ValueError):
            inventory(plan(resource("aws_budgets_budget.sandbox","aws_budgets_budget","budget")),"workload",SLUG,ACCOUNT)
    def test_exact_untaggable_child_and_foreign_bucket(self):
        r=resource("aws_s3_bucket_policy.tls","aws_s3_bucket_policy","id",tags=False,bucket="lab-test-"+ACCOUNT)
        self.assertEqual(len(inventory(plan(r),"workload",SLUG,ACCOUNT)),1)
        r["change"]["before"]["bucket"]="lab-state-"+ACCOUNT
        # bucket policy child must never point to state bucket.
        with self.assertRaises(ValueError):
            inventory(plan(r),"workload",SLUG,ACCOUNT)
    def test_empty_state_is_required(self):
        check_state({"values":{"root_module":{"resources":[]}}},"workload")
        with self.assertRaises(ValueError):
            check_state({"values":{"root_module":{"resources":[{"mode":"managed","address":"aws_kms_key.input"}]}}},"workload")
    def test_incomplete_and_duplicate_rejected(self):
        with self.assertRaises(ValueError):
            inventory({"complete":False,"resource_changes":[]},"workload",SLUG,ACCOUNT)
        r=resource("aws_kms_key.input","aws_kms_key","key-1")
        with self.assertRaises(ValueError):
            inventory(plan(r,r),"workload",SLUG,ACCOUNT)
