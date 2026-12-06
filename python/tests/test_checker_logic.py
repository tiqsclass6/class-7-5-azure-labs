"""Offline tests for checker decisions. CLI calls are stubbed; nothing reaches AWS or Azure."""
from __future__ import annotations

import importlib.util
import io
import json
import sys
import unittest
import urllib.parse
from contextlib import redirect_stdout
from pathlib import Path
from typing import Any, Dict, List

PYTHON_DIR = Path(__file__).resolve().parent.parent
POLICY_FILE = PYTHON_DIR.parent / "policies" / "balerica_operator_policy.json"


def load(filename: str, module_name: str):
    spec = importlib.util.spec_from_file_location(module_name, PYTHON_DIR / filename)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


FINAL = load("Final_All_Gates_Checker.py", "final_checker")
GATES15 = load("1-5GatesChecker.py", "gates_1_5_checker")


def make_checker(module, *argv: str):
    saved = sys.argv
    sys.argv = ["checker", *argv]
    try:
        args = module.parse_args()
    finally:
        sys.argv = saved
    checker = module.Checker(args)
    checker.results = []
    return checker


def quiet(fn, *a, **kw):
    with redirect_stdout(io.StringIO()):
        return fn(*a, **kw)


def statuses(checker) -> Dict[str, str]:
    return {r["check"]: r["status"] for r in checker.results}


P_KEY, E_KEY = "aws:ResourceTag/Project", "aws:ResourceTag/Environment"
INSTANCE_ARN = "arn:aws:ec2:us-east-1:111122223333:instance/*"


def scoped(op: str = "StringEquals", project: Any = "BalericaBank", env: Any = "SEIR",
           resource: Any = INSTANCE_ARN, action: Any = "ec2:StartInstances") -> Dict[str, Any]:
    return {"Sid": "Scoped", "Effect": "Allow", "Action": action, "Resource": resource,
            "Condition": {op: {P_KEY: project, E_KEY: env}}}


class PolicyClassifierTests(unittest.TestCase):
    C = FINAL.Checker

    def classify(self, statements: List[Dict[str, Any]], action: str = "ec2:StartInstances") -> str:
        return self.C._classify_tag_scoped(statements, action, "BalericaBank", "SEIR")[0]

    def test_lab_policy_passes(self):
        doc = json.loads(POLICY_FILE.read_text(encoding="utf-8"))
        stmts = self.C._collect_allow_statements([("inline", doc)])
        for action in ("ec2:StartInstances", "ec2:StopInstances", "ec2:RebootInstances"):
            self.assertEqual(self.classify(stmts, action), "PASS", action)
        for action in ("ec2:TerminateInstances", "ec2:CreateTags", "ec2:DeleteTags"):
            self.assertFalse(any(self.C._statement_grants(s, action) for s in stmts), action)

    def test_second_unconditioned_allow_fails(self):
        broad = {"Sid": "Broad", "Effect": "Allow", "Action": "ec2:StartInstances", "Resource": "*"}
        self.assertEqual(self.classify([scoped(), broad]), "FAIL")

    def test_star_mixed_into_resource_list_fails(self):
        self.assertEqual(self.classify([scoped(resource=["*", INSTANCE_ARN])]), "FAIL")

    def test_bare_star_resource_fails(self):
        self.assertEqual(self.classify([scoped(resource="*")]), "FAIL")

    def test_if_exists_operator_fails(self):
        self.assertEqual(self.classify([scoped(op="StringEqualsIfExists")]), "FAIL")

    def test_for_all_values_operator_fails(self):
        self.assertEqual(self.classify([scoped(op="ForAllValues:StringEquals")]), "FAIL")

    def test_widened_value_list_fails(self):
        self.assertEqual(self.classify([scoped(project=["BalericaBank", "OtherProject"])]), "FAIL")

    def test_wrong_tag_value_fails(self):
        self.assertEqual(self.classify([scoped(env="PROD")]), "FAIL")

    def test_not_action_allow_grants_everything_else(self):
        not_action = {"Sid": "NotAction", "Effect": "Allow", "NotAction": "iam:*", "Resource": "*"}
        self.assertTrue(self.C._statement_grants(not_action, "ec2:TerminateInstances"))
        self.assertFalse(self.C._statement_grants(not_action, "iam:CreateRole"))
        self.assertEqual(self.classify([scoped(), not_action]), "FAIL")

    def test_not_action_that_excludes_only_the_denylist_is_not_a_boundary(self):
        not_action = {
            "Sid": "BroadNotAction",
            "Effect": "Allow",
            "NotAction": [
                "ec2:TerminateInstances", "ec2:CreateTags", "ec2:DeleteTags",
                "iam:CreateRole", "sso-admin:CreatePermissionSet", "organizations:CreateAccount",
            ],
            "Resource": INSTANCE_ARN,
            "Condition": {"StringEquals": {P_KEY: "BalericaBank", E_KEY: "SEIR"}},
        }
        self.assertTrue(self.C._statement_grants(not_action, "ec2:ModifyInstanceAttribute"))
        self.assertEqual(self.classify([not_action]), "FAIL")
        self.assertIn("NotAction", self.C._classify_tag_scoped(
            [not_action], "ec2:StartInstances", "BalericaBank", "SEIR")[1])

    def test_wildcard_action_counts(self):
        self.assertTrue(self.C._statement_grants({"Action": "ec2:*"}, "ec2:CreateTags"))
        self.assertTrue(self.C._statement_grants({"Action": "*"}, "ec2:TerminateInstances"))

    def test_managed_policy_statements_are_included(self):
        managed = {"Statement": [{"Effect": "Allow", "Action": "ec2:*", "Resource": "*"}]}
        inline = {"Statement": [scoped()]}
        stmts = self.C._collect_allow_statements([("inline", inline), ("managed:AmazonEC2FullAccess", managed)])
        self.assertEqual(self.classify(stmts), "FAIL")
        grantors = [s["_source"] for s in stmts if self.C._statement_grants(s, "ec2:TerminateInstances")]
        self.assertEqual(grantors, ["managed:AmazonEC2FullAccess/(no Sid)"])

    def test_deny_statements_are_not_grants(self):
        stmts = self.C._collect_allow_statements(
            [("inline", {"Statement": [{"Effect": "Deny", "Action": "*", "Resource": "*"}]})])
        self.assertEqual(stmts, [])

    def test_no_grant_at_all_fails(self):
        self.assertEqual(self.classify([]), "FAIL")


class OrgInstanceTests(unittest.TestCase):
    MGMT = "111111111111"
    ORG = {"InstanceArn": "arn:aws:sso:::instance/ssoins-org0000000000000",
           "OwnerAccountId": MGMT, "PrimaryRegion": "us-east-1"}
    ACCOUNT = {"InstanceArn": "arn:aws:sso:::instance/ssoins-acct000000000000",
               "OwnerAccountId": "222222222222", "PrimaryRegion": "us-east-1"}

    def check_both(self, instances, mgmt, expected_status, expected_arn=None):
        for module in (FINAL, GATES15):
            chosen, status, _ = module.Checker._select_org_instance(instances, mgmt, "us-east-1")
            self.assertEqual(status, expected_status, module.__name__)
            self.assertEqual((chosen or {}).get("InstanceArn"), expected_arn, module.__name__)

    def test_account_instance_alone_fails(self):
        self.check_both([self.ACCOUNT], self.MGMT, "FAIL")

    def test_org_instance_chosen_even_when_listed_second(self):
        self.check_both([self.ACCOUNT, self.ORG], self.MGMT, "PASS", self.ORG["InstanceArn"])

    def test_unknown_management_account_is_error(self):
        self.check_both([self.ORG], None, "ERROR")

    def test_no_instances_fails(self):
        self.check_both([], self.MGMT, "FAIL")


class DryRunParserTests(unittest.TestCase):
    def run_dry(self, output: str, operation: str = "start-instances"):
        checker = make_checker(FINAL)
        seen: Dict[str, Any] = {}

        def fake_command(cmd, timeout=None):
            seen["cmd"] = cmd
            return 254, "", output

        checker.command = fake_command
        allowed, _ = checker._dry_run_ec2("profile", "i-0123", operation=operation)
        return allowed, seen["cmd"]

    def test_dry_run_operation_is_allowed(self):
        self.assertIs(self.run_dry("An error occurred (DryRunOperation): Request would have succeeded")[0], True)

    def test_unauthorized_is_denied(self):
        self.assertIs(self.run_dry("An error occurred (UnauthorizedOperation): You are not authorized")[0], False)

    def test_other_error_is_unknown(self):
        self.assertIsNone(self.run_dry("An error occurred (InvalidInstanceID.NotFound)")[0])

    def test_every_call_is_a_dry_run(self):
        for op in ("start-instances", "terminate-instances", "create-tags", "delete-tags"):
            _, cmd = self.run_dry("DryRunOperation", op)
            self.assertIn("--dry-run", cmd, op)

    def test_tag_operations_target_resources(self):
        _, cmd = self.run_dry("DryRunOperation", "create-tags")
        self.assertIn("--resources", cmd)
        self.assertNotIn("--instance-ids", cmd)


class RevocationScoringTests(unittest.TestCase):
    def gate10(self, *argv: str, sts_ok: bool, sts_err: str = "", dry: str = "DryRunOperation"):
        checker = make_checker(FINAL, "--operator-profile", "balerica-operator", *argv)
        checker.balerica_instance_id = "i-0123"
        arn = "arn:aws:sts::111122223333:assumed-role/AWSReservedSSO_BalericaBank-Operator_abc/user"
        checker.json_command = lambda cmd, timeout=None: (
            (True, {"Arn": arn}, "") if sts_ok else (False, None, sts_err))
        checker.command = lambda cmd, timeout=None: (254, "", dry)
        quiet(checker.gate10)
        return statuses(checker)

    def test_working_session_fails_when_revocation_is_expected(self):
        result = self.gate10("--expect-revoked", sts_ok=True)
        self.assertEqual(result["Federated Operator CLI session"], "FAIL")
        self.assertNotIn("PASS", result.values())

    def test_forbidden_is_manual_when_revocation_is_expected(self):
        result = self.gate10("--expect-revoked", sts_ok=False,
                             sts_err="An error occurred (ForbiddenException) when calling GetRoleCredentials: No access")
        self.assertEqual(result, {"Federated Operator CLI session": "MANUAL"})

    def test_expired_token_is_manual_not_pass_when_revocation_is_expected(self):
        # A revoked user cannot log in again, so ERROR would be a dead end. It is still not proof.
        result = self.gate10("--expect-revoked", sts_ok=False,
                             sts_err="Error when retrieving token from sso: Token has expired and refresh failed")
        self.assertEqual(result, {"Federated Operator CLI session": "MANUAL"})

    def test_missing_session_token_is_manual_when_revocation_is_expected(self):
        result = self.gate10(
            "--expect-revoked", sts_ok=False,
            sts_err=("An error occurred (UnauthorizedException) when calling the "
                     "GetRoleCredentials operation: Session token not found or invalid"))
        self.assertEqual(result, {"Federated Operator CLI session": "MANUAL"})

    def test_missing_token_in_revoked_mode_skips_gate11_without_error(self):
        checker = make_checker(FINAL, "--operator-profile", "balerica-operator", "--expect-revoked")
        checker.control_instance_id = "i-0456"
        checker.command = lambda cmd, timeout=None: (
            255, "", "Error loading SSO Token: Token for balerica-operator does not exist")
        quiet(checker.gate11)
        result = statuses(checker)
        self.assertEqual(list(result.values()), ["MANUAL"])

    def test_expired_token_is_error_before_revocation(self):
        result = self.gate10(sts_ok=False, sts_err="Token has expired and refresh failed")
        self.assertEqual(result, {"Federated Operator CLI session": "ERROR"})

    def test_positive_run_checks_start_stop_reboot(self):
        result = self.gate10(sts_ok=True)
        for api in ("StartInstances", "StopInstances", "RebootInstances"):
            self.assertEqual(result[f"Positive dry-run {api} on BALBANK-APP01"], "PASS")

    def test_permission_set_name_follows_argument(self):
        result = self.gate10("--permission-set-name", "Other-Operator", sts_ok=True)
        self.assertEqual(result["Federated Operator CLI session"], "FAIL")

    def gate11(self, responses: Dict[str, str]):
        checker = make_checker(FINAL, "--operator-profile", "balerica-operator")
        checker.control_instance_id = "i-0456"
        checker.command = lambda cmd, timeout=None: (254, "", responses.get(cmd[2], "UnauthorizedOperation"))
        quiet(checker.gate11)
        return statuses(checker)

    def test_negative_run_checks_every_action(self):
        result = self.gate11({})
        self.assertEqual(len(result), 6)
        self.assertEqual(set(result.values()), {"PASS"})

    def test_any_allowed_action_on_control_fails(self):
        result = self.gate11({"terminate-instances": "DryRunOperation"})
        self.assertEqual(result["Negative dry-run TerminateInstances on NOT-BALERICA-TEST01"], "FAIL")


class LookupAndNamingTests(unittest.TestCase):
    def test_duplicate_name_tags_are_not_guessed(self):
        checker = make_checker(FINAL)
        data = {"Reservations": [{"Instances": [{"InstanceId": "i-1"}]},
                                 {"Instances": [{"InstanceId": "i-2"}]}]}
        checker.aws_json = lambda *a, **kw: (True, data, "")
        ok, inst, err = checker.lookup_instance("BALBANK-APP01")
        self.assertFalse(ok)
        self.assertIsNone(inst)
        self.assertIn("i-1", err)

    def test_revoked_markers(self):
        denied = FINAL.Checker._no_operator_credentials
        session = FINAL.Checker._session_not_loaded
        self.assertTrue(denied("ForbiddenException: No access"))
        self.assertTrue(denied("UnauthorizedException: No access"))
        self.assertFalse(denied("Error loading SSO Token: Token for x does not exist"))
        self.assertTrue(session("Error loading SSO Token: Token for x does not exist"))
        self.assertTrue(session("Token has expired and refresh failed"))
        self.assertTrue(session("UnauthorizedException: Session token not found or invalid"))
        self.assertFalse(denied("UnauthorizedException: Session token not found or invalid"))
        self.assertFalse(denied("ThrottlingException: Rate exceeded"))
        self.assertFalse(session("ThrottlingException: Rate exceeded"))

    def test_identity_center_lookup_uses_the_graph_upn(self):
        checker = make_checker(FINAL, "--user-upn", "chewbacca@example.com")
        checker.identity_store_id = "d-1"
        seen: Dict[str, str] = {}

        def fake_rest(uri, timeout=None):
            return True, {"id": "entra-user", "userPrincipalName": "Chewbacca@Example.com"}, ""

        checker.az_rest = fake_rest
        checker.get_entra_group = lambda name: (True, {"id": "entra-" + name}, "")
        checker.app_assignments = lambda: (True, [], "")
        checker.get_aws_group_id = lambda name: (True, "aws-" + name, "")
        checker.get_aws_user_id = lambda username: seen.update(username=username) or (True, "aws-user", "")
        checker.entra_direct_group_membership = lambda name, member: (name.endswith("Operators"), "")
        checker.aws_group_contains_user = lambda gid, uid: (gid.endswith("Operators"), "")
        quiet(checker.gate07)
        self.assertEqual(seen["username"], "Chewbacca@Example.com")

        revoked = make_checker(FINAL, "--user-upn", "chewbacca@example.com", "--expect-revoked")
        revoked.canonical_upn = "Chewbacca@Example.com"
        revoked.test_user_id = "entra-user"
        revoked.permission_set_arn = "arn:ps"
        revoked.operator_assignment_found = True
        revoked.get_aws_user_id = lambda username: seen.update(gate12=username) or (True, "aws-user", "")
        revoked.entra_direct_group_membership = lambda name, member: (False, "")
        revoked.get_aws_group_id = lambda name: (True, "aws-" + name, "")
        revoked.aws_group_contains_user = lambda gid, uid: (False, "")
        quiet(revoked.gate12)
        self.assertEqual(seen["gate12"], "Chewbacca@Example.com")

    def test_signin_filter_uses_the_graph_upn(self):
        checker = make_checker(FINAL, "--user-upn", "chewbacca@example.com")
        checker.entra_app_id = "app-1"
        checker.canonical_upn = "Chewbacca@Example.com"
        seen: Dict[str, str] = {}

        def fake_rest(uri, timeout=None):
            seen["uri"] = uri
            return True, {"value": []}, ""

        checker.az_rest = fake_rest
        quiet(checker.check_entra_signin_logs)
        decoded = urllib.parse.unquote(seen["uri"])
        self.assertIn("Chewbacca@Example.com", decoded)
        self.assertNotIn("chewbacca@example.com", decoded)

    def test_directory_name_validation(self):
        for module in (FINAL, GATES15):
            make_checker(module, "--directory-name", "corp.balericabank.com")
            for bad in ("corp.balericabank.com; whoami", "corp.balericabank.com$(x)", "corp"):
                with self.assertRaises(SystemExit, msg=f"{module.__name__}: {bad}"), \
                        redirect_stdout(io.StringIO()), _quiet_stderr():
                    make_checker(module, "--directory-name", bad)

    def test_entra_app_found_by_name_and_duplicates_refused(self):
        one = [{"displayName": "AWS IAM Identity Center (successor to AWS Single Sign-On)",
                "appId": "app-1", "id": "sp-1"}]
        two = one + [{"displayName": "AWS IAM Identity Center copy", "appId": "app-2", "id": "sp-2"}]
        for module in (FINAL, GATES15):
            checker = make_checker(module)
            checker.az_json = lambda cmd, timeout=None: (True, one, "")
            self.assertEqual([x["appId"] for x in quiet(checker.find_entra_app, 4)], ["app-1"])
            checker = make_checker(module)
            checker.az_json = lambda cmd, timeout=None: (True, two, "")
            self.assertEqual(quiet(checker.find_entra_app, 4), [])
            self.assertEqual(checker.results[-1]["status"], "ERROR")


class Gate06Tests(unittest.TestCase):
    def run_gate06(self, job_status: str, groups: Dict[str, Any]):
        checker = make_checker(FINAL)
        checker.entra_sp_id = "sp-1"
        checker.identity_store_id = "d-123"
        jobs = {"value": [{"id": "job", "status": {"code": job_status}, "schedule": {"state": "Active"}}]}
        checker.az_rest = lambda uri, timeout=None: (True, jobs, "")
        checker.get_aws_group_id = lambda name: (True, name if name in groups else None, "")
        checker.aws_json = lambda args, region=None, timeout=None: (
            True, {"DisplayName": args[-1], "GroupId": args[-1], "ExternalIds": groups[args[-1]]}, "")
        quiet(checker.gate06)
        return statuses(checker)

    SCIM = [{"Issuer": "arn:aws:identitystore::1:identitystore/d-123/provisioningtenant/x", "Id": "e"}]
    ALL = {"AWS_Balerica_ReadOnly": SCIM, "AWS_Balerica_Operators": SCIM, "AWS_Balerica_Admins": SCIM}

    def test_healthy_sync_passes(self):
        result = self.run_gate06("Active", self.ALL)
        self.assertEqual(result["Entra provisioning job"], "PASS")
        self.assertEqual(result["SCIM-provisioned AWS identity objects"], "PASS")

    def test_quarantined_job_fails_even_with_active_schedule(self):
        self.assertEqual(self.run_gate06("Quarantine", self.ALL)["Entra provisioning job"], "FAIL")

    def test_one_group_is_not_enough(self):
        result = self.run_gate06("Active", {"AWS_Balerica_ReadOnly": self.SCIM})
        self.assertEqual(result["SCIM-provisioned AWS identity objects"], "FAIL")

    def test_group_without_external_ids_is_not_scim(self):
        groups = {**self.ALL, "AWS_Balerica_Admins": []}
        self.assertEqual(self.run_gate06("Active", groups)["SCIM-provisioned AWS identity objects"], "FAIL")


class Gate09UnreadPolicyTests(unittest.TestCase):
    def test_unread_policy_downgrades_a_discovery_pass(self):
        checker = make_checker(FINAL)
        checker.sso_instance_arn = "arn:aws:sso:::instance/ssoins-1"
        checker.identity_store_id = "d-1"
        checker.account_id = "111122223333"
        inline = {
            "Version": "2012-10-17",
            "Statement": [{
                "Effect": "Allow",
                "Action": [
                    "ec2:DescribeInstances", "ec2:DescribeInstanceStatus", "ec2:DescribeTags",
                    "ec2:StartInstances", "ec2:StopInstances", "ec2:RebootInstances",
                ],
                "Resource": INSTANCE_ARN,
                "Condition": {"StringEquals": {P_KEY: "BalericaBank", E_KEY: "SEIR"}},
            }],
        }

        def fake_aws(args, region=None, timeout=None):
            op = args[1]
            if op == "list-permission-sets":
                return True, {"PermissionSets": ["arn:ps"]}, ""
            if op == "describe-permission-set":
                return True, {"PermissionSet": {
                    "Name": "BalericaBank-Operator",
                    "PermissionSetArn": "arn:ps",
                    "SessionDuration": "PT1H",
                }}, ""
            if op == "get-inline-policy-for-permission-set":
                return True, {"InlinePolicy": json.dumps(inline)}, ""
            if op == "list-managed-policies-in-permission-set":
                return True, {"AttachedManagedPolicies": []}, ""
            if op == "list-customer-managed-policy-references-in-permission-set":
                return True, {"CustomerManagedPolicyReferences": [{"Name": "Hidden", "Path": "/"}]}, ""
            if op == "list-account-assignments":
                return True, {"AccountAssignments": [
                    {"PrincipalType": "GROUP", "PrincipalId": "g-ops"}]}, ""
            if op == "list-permission-sets-provisioned-to-account":
                return True, {"PermissionSets": ["arn:ps"]}, ""
            if op == "list-roles":
                return True, {"Roles": [{
                    "RoleName": "AWSReservedSSO_BalericaBank-Operator_x",
                    "Arn": "arn:role",
                }]}, ""
            return False, None, f"unstubbed {op}"

        checker.aws_json = fake_aws
        checker.read_iam_policy_document = lambda arn: (None, "AccessDenied")
        checker.get_aws_group_id = lambda name: (True, "g-ops", "")
        quiet(checker.gate09)
        result = statuses(checker)
        self.assertEqual(result["All permission-set policies evaluated"], "MANUAL")
        self.assertEqual(result["Policy allows ec2:DescribeInstances"], "MANUAL")
        self.assertEqual(result["Tag-scoped ec2:StartInstances"], "MANUAL")


class _quiet_stderr:
    def __enter__(self):
        self._saved = sys.stderr
        sys.stderr = io.StringIO()

    def __exit__(self, *exc):
        sys.stderr = self._saved
        return False


if __name__ == "__main__":
    unittest.main()
