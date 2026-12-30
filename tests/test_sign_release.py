import sys
import unittest
from unittest.mock import patch
from tools.sign_release import main

class SignReleaseGuardrails(unittest.TestCase):
    def argv(self, approved=False):
        args = ["sign_release.py", "--profile", "fake", "--account", "111111111111", "--region", "us-east-1", "--bucket", "lab-retail-artifact-111111111111-us-east-1", "--signing-profile", "fake"]
        return args + (["--approved"] if approved else [])

    def test_no_aws_calls_without_separate_approval(self):
        with patch.object(sys, "argv", self.argv()), patch("subprocess.check_output") as call:
            with self.assertRaises(SystemExit):
                main()
            call.assert_not_called()

    def test_account_mismatch_stops_before_mutating_calls(self):
        with patch.object(sys, "argv", self.argv(True)), patch("subprocess.check_output", return_value='{"Account":"222222222222"}') as call:
            with self.assertRaisesRegex(SystemExit, "account mismatch"):
                main()
            self.assertEqual(call.call_count, 1)
            self.assertIn("get-caller-identity", call.call_args.args[0])
