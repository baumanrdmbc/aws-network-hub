import unittest
from unittest.mock import patch
from scripts import verify


class VerificationTests(unittest.TestCase):
    def test_ssh_in_ranges_and_all_protocols(self):
        for rule in [{"IpProtocol": "-1"}, {"IpProtocol": "6", "FromPort": 1, "ToPort": 23}]:
            self.assertTrue(verify.allows_ssh(rule))
        self.assertFalse(verify.allows_ssh({"IpProtocol": "icmp"}))
        self.assertFalse(verify.allows_ssh({"IpProtocol": "tcp", "FromPort": 443, "ToPort": 443}))

    def test_fault_only_changes_hub_production_round_trips(self):
        normal = set(verify.expected_paths(False))
        fault = set(verify.expected_paths(True))
        self.assertEqual(len(normal), 6)
        self.assertEqual({pair for pair in normal if pair[2]} - fault,
                         {("hub", "prod", True), ("prod", "hub", True)})
        self.assertIn(("stage", "prod", False), normal)

    def test_command_failure_is_never_evidence_of_isolation(self):
        lab = {"probes": {"prod": {"id": "i-test"}, "stage": {"ip": "10.42.0.7"}}}
        for status, line in [("Success", "ping_rc=2"), ("Failed", "ping_rc=1")]:
            with patch.object(verify.time, "sleep"), patch.object(verify, "aws", side_effect=[
                    {"Command": {"CommandId": "test"}}, {"Status": status, "StandardOutputContent": line}]):
                with self.assertRaises(RuntimeError):
                    verify.check_path(lab, "prod", "stage", False)
