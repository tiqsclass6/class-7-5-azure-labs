"""Offline tests for the gate checker's logic. No cloud calls.

Run: python -m unittest discover -s python/tests -v
"""
import contextlib
import io
import re
import sys
import unittest
from datetime import datetime, timezone
from pathlib import Path
from types import SimpleNamespace

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import gate_checker as gc  # noqa: E402

TENANT = "11111111-2222-3333-4444-555555555555"


class ParsingTests(unittest.TestCase):
    def test_variable_defaults(self):
        text = '''variable "user_upn" {
  description = "x"
  type        = string
  default     = "entra-id-test-user@tiqs.net"
}

variable "user_in_group" {
  type    = bool
  default = true
}

variable "revoked_new_users" {
  type    = list(string)
  default = []
}

variable "new_user_1" {
  type = string
}
'''
        d = gc.parse_variable_defaults(text)
        self.assertEqual(d["user_upn"], "entra-id-test-user@tiqs.net")
        self.assertIs(d["user_in_group"], True)
        self.assertEqual(d["revoked_new_users"], [])
        self.assertNotIn("new_user_1", d)

    def test_tfvars(self):
        text = '''tenant_id = "abc" # comment
user_in_group = false
revoked_new_users = ["jane.doe"]
new_user_1 = ""
# new_user_2 = "commented.out"
gcp_role = "roles/editor#x"
'''
        d = gc.parse_tfvars(text)
        self.assertEqual(d["tenant_id"], "abc")
        self.assertIs(d["user_in_group"], False)
        self.assertEqual(d["revoked_new_users"], ["jane.doe"])
        self.assertEqual(d["new_user_1"], "")
        self.assertNotIn("new_user_2", d)
        self.assertEqual(d["gcp_role"], "roles/editor#x")

    def test_mask(self):
        out = gc.mask(f"tenant {TENANT} and {TENANT.replace('-', '')} acct 123456789012",
                      [(TENANT, "<TENANT_ID>"), (TENANT.replace("-", ""), "<TENANT_ID>"), ("123456789012", "############")])
        self.assertNotIn("1111", out)
        self.assertIn("<TENANT_ID>", out)
        self.assertIn("############", out)


class AddedUsersTests(unittest.TestCase):
    def test_from_tfvars_all_empty(self):
        cfg = {f"new_user_{i}": "" for i in range(1, 6)}
        self.assertEqual(gc.expected_added_users(cfg, None), [])

    def test_from_tfvars_names(self):
        cfg = {f"new_user_{i}": "" for i in range(1, 6)}
        cfg["new_user_2"] = " Jane.Doe "
        self.assertEqual(gc.expected_added_users(cfg, None), ["jane.doe"])

    def test_from_cli_when_not_in_tfvars(self):
        self.assertEqual(gc.expected_added_users({}, "a.b, c.d"), ["a.b", "c.d"])

    def test_unknown(self):
        self.assertIsNone(gc.expected_added_users({}, None))


class PlanTests(unittest.TestCase):
    def test_no_changes(self):
        self.assertEqual(gc.plan_result(0, "No changes.")[0], gc.PASS)

    def test_drift(self):
        status, detail = gc.plan_result(2, "Plan: 0 to add, 1 to change, 0 to destroy.")
        self.assertEqual(status, gc.FAIL)
        self.assertIn("1 to change", detail)

    def test_error(self):
        status, detail = gc.plan_result(1, "Error: No value for required variable")
        self.assertEqual(status, gc.ERROR)
        self.assertIn("required variable", detail)


def statuses(items):
    return {check: status for check, status, _ in items}


class MfaPolicyTests(unittest.TestCase):
    def policy(self, users, state="enabled", controls=("mfa",), groups=()):
        return {"state": state, "grantControls": {"builtInControls": list(controls)},
                "conditions": {"users": {"includeUsers": list(users), "includeGroups": list(groups), "includeRoles": []}}}

    def test_good(self):
        s = statuses(gc.evaluate_mfa_policy(self.policy(["u1"]), ["u1"], ["u1"]))
        self.assertTrue(all(v == gc.PASS for v in s.values()), s)

    def test_all_users_is_too_wide(self):
        s = statuses(gc.evaluate_mfa_policy(self.policy(["All"]), ["u1"], None))
        self.assertEqual(s["Policy covers no one else (no All, groups, or roles)"], gc.FAIL)
        self.assertEqual(s["Policy covers the project's users"], gc.FAIL)

    def test_leftover_user(self):
        s = statuses(gc.evaluate_mfa_policy(self.policy(["u1", "old"]), ["u1"], ["u1"]))
        self.assertEqual(s["Policy has no leftover users"], gc.FAIL)

    def test_report_only_is_not_on(self):
        s = statuses(gc.evaluate_mfa_policy(self.policy(["u1"], state="enabledForReportingButNotEnforced"), ["u1"], None))
        self.assertEqual(s["Policy is on"], gc.FAIL)


class GoogleTests(unittest.TestCase):
    REDIRECT = "https://auth.cloud.google/signin-callback/locations/global/workforcePools/p/providers/q"

    def app(self, **over):
        app = {"signInAudience": "AzureADMyOrg", "groupMembershipClaims": "ApplicationGroup",
               "web": {"redirectUris": [self.REDIRECT], "implicitGrantSettings": {"enableIdTokenIssuance": True}},
               "optionalClaims": {"idToken": [{"name": "groups"}]}, "passwordCredentials": []}
        app.update(over)
        return app

    def test_app_good(self):
        s = statuses(gc.evaluate_gcp_app(self.app(), self.REDIRECT))
        self.assertTrue(all(v == gc.PASS for v in s.values()), s)

    def test_app_with_secret(self):
        s = statuses(gc.evaluate_gcp_app(self.app(passwordCredentials=[{"keyId": "x"}]), self.REDIRECT))
        self.assertEqual(s["No client secret"], gc.FAIL)

    def test_provider(self):
        provider = {"state": "ACTIVE", "attributeCondition": f"assertion.tid == '{TENANT}'",
                    "attributeMapping": {"google.subject": "assertion.oid", "google.groups": "assertion.groups"},
                    "oidc": {"issuerUri": f"https://login.microsoftonline.com/{TENANT}/v2.0", "clientId": "app",
                             "webSsoConfig": {"responseType": "ID_TOKEN"}}}
        s = statuses(gc.evaluate_provider(provider, TENANT, "app"))
        self.assertTrue(all(v == gc.PASS for v in s.values()), s)
        s = statuses(gc.evaluate_provider(dict(provider, state="DELETED"), TENANT, "other"))
        self.assertEqual(s["Provider is active"], gc.FAIL)
        self.assertEqual(s["Client ID is the Google Cloud app"], gc.FAIL)



class ConsentGrantTests(unittest.TestCase):
    GRAPH = "graph-sp"
    SCOPES = ["openid", "profile", "email"]

    def grant(self, **over):
        g = {"consentType": "AllPrincipals", "resourceId": self.GRAPH, "scope": "openid profile email"}
        g.update(over)
        return g

    def test_scopes_read_from_terraform(self):
        tf = Path(__file__).resolve().parents[2] / "terraform" / "5-entra-gcp-app.tf"
        self.assertEqual(gc.parse_signin_scopes(tf.read_text(encoding="utf-8")), self.SCOPES)
        self.assertEqual(gc.parse_signin_scopes("locals {}"), [])

    def test_good(self):
        self.assertEqual(gc.evaluate_consent_grant([self.grant()], self.GRAPH, self.SCOPES)[0], gc.PASS)
        # Scopes may be split across grants or padded with spaces.
        two = [self.grant(scope=" openid profile"), self.grant(scope="email ")]
        self.assertEqual(gc.evaluate_consent_grant(two, self.GRAPH, self.SCOPES)[0], gc.PASS)

    def test_missing(self):
        self.assertEqual(gc.evaluate_consent_grant([], self.GRAPH, self.SCOPES)[0], gc.FAIL)
        status, detail = gc.evaluate_consent_grant([self.grant(scope="openid profile")], self.GRAPH, self.SCOPES)
        self.assertEqual(status, gc.FAIL)
        self.assertIn("email", detail)

    def test_wrong_kind_of_grant(self):
        # A single user's consent or a grant to another API does not stop "Need admin approval" for others.
        self.assertEqual(gc.evaluate_consent_grant([self.grant(consentType="Principal")], self.GRAPH, self.SCOPES)[0], gc.FAIL)
        self.assertEqual(gc.evaluate_consent_grant([self.grant(resourceId="other")], self.GRAPH, self.SCOPES)[0], gc.FAIL)
        self.assertEqual(gc.evaluate_consent_grant([self.grant()], "", self.SCOPES)[0], gc.FAIL)

    def test_extra_scope(self):
        status, detail = gc.evaluate_consent_grant([self.grant(scope="openid profile email User.Read.All")], self.GRAPH, self.SCOPES)
        self.assertEqual(status, gc.FAIL)
        self.assertIn("User.Read.All", detail)

    def test_scopes_unreadable(self):
        self.assertEqual(gc.evaluate_consent_grant([self.grant()], self.GRAPH, [])[0], gc.ERROR)

class GateSelectionTests(unittest.TestCase):
    def test_ranges(self):
        self.assertEqual(gc.select_gates("1-3,7"), [1, 2, 3, 7])
        self.assertEqual(gc.select_gates("all"), list(range(1, 14)))
        with self.assertRaises(ValueError):
            gc.select_gates("14")

    def test_split_deleted(self):
        live, deleted = gc.split_deleted(["a.b@x.net", "189a859307304afc9d4f2ebf1d08185asarah.allison@x.net"])
        self.assertEqual(live, ["a.b@x.net"])
        self.assertEqual(deleted, ["sarah.allison@x.net"])

    def test_latest(self):
        rows = [{"t": "2026-12-19T01:00:00Z"}, {"t": "2026-12-20T01:00:00Z"}]
        self.assertEqual(gc.latest(rows, "t")["t"], "2026-12-20T01:00:00Z")
        self.assertIsNone(gc.latest([], "t"))


class ScoreboardTests(unittest.TestCase):
    def rows(self, *items):
        return [{"gate": g, "status": s} for g, s in items]

    def test_all_pass(self):
        results = self.rows(*[(g, gc.PASS) for g in range(1, 14)])
        lines, code = gc.scoreboard(results, list(range(1, 14)))
        self.assertEqual(code, 0)
        self.assertIn("RESULT: ALL 13 GATES PASSED.", "\n".join(lines))
        self.assertIn("FINAL SCOREBOARD", lines[2])
        self.assertIn("Gates fully passed: 13 of 13", lines)

    def test_manual_only(self):
        lines, code = gc.scoreboard(self.rows((9, gc.PASS), (9, gc.MANUAL)), [9])
        self.assertEqual(code, 0)
        self.assertTrue(any("-> MANUAL" in l for l in lines))
        self.assertIn("AUTOMATED CHECKS PASSED", "\n".join(lines))

    def test_fail_not_ready(self):
        lines, code = gc.scoreboard(self.rows((2, gc.FAIL), (3, gc.PASS)), [2, 3])
        self.assertEqual(code, 2)
        self.assertIn("NOT READY", "\n".join(lines))
        self.assertTrue(any(l.startswith("Gate 02") and "FAIL=01" in l and "-> FAIL" in l for l in lines))

    def test_selected_and_empty_gate(self):
        lines, code = gc.scoreboard(self.rows((3, gc.PASS)), [3, 4])
        self.assertEqual(code, 0)
        self.assertTrue(any("-> NO CHECKS" in l for l in lines))
        self.assertIn("SELECTED GATES PASSED (GATES 03-04)", "\n".join(lines))


class ReportFileTests(unittest.TestCase):
    def results(self):
        return [{"gate": 3, "gate_name": "Entra user", "check": "User exists", "status": gc.PASS, "detail": "found (ok)"},
                {"gate": 9, "gate_name": "AWS", "check": "Leftovers", "status": gc.MANUAL, "detail": "x " * 120}]

    def test_text_report(self):
        lines = gc.report_lines(self.results(), [3, 9], {"generated_at_utc": "2026-12-20T07:00:00Z"})
        text = "\n".join(lines)
        self.assertIn("=== Gate 03: Entra user ===", text)
        self.assertIn("[GATE 09] MANUAL Leftovers", text)
        self.assertIn("FINAL SCOREBOARD", text)

    def test_pdf(self):
        import tempfile
        lines = gc.report_lines(self.results(), [3, 9], {"generated_at_utc": "2026-12-20T07:00:00Z"}) * 12
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "r.pdf"
            pages = gc.write_pdf(path, lines + ["caf\u00e9 \u2013 (parens) back\\slash"], "Test")
            data = path.read_bytes()
        self.assertTrue(data.startswith(b"%PDF-1.4"))
        self.assertTrue(data.rstrip().endswith(b"%%EOF"))
        self.assertGreater(pages, 1)
        self.assertIn(b"/Count %d" % pages, data)
        import re, zlib
        drawn = [line for m in re.finditer(rb"stream\n(.*?)\nendstream", data, re.S)
                 for line in re.findall(r"\((.*?)\) Tj", zlib.decompress(m.group(1)).decode("latin-1"))]
        self.assertTrue(any(line.startswith("RESULT:") for line in drawn))
        self.assertFalse(any("\n" in line for line in drawn))
        xref = int(data.rsplit(b"startxref", 1)[1].split()[0])
        self.assertTrue(data[xref:].startswith(b"xref"))

    def test_line_style(self):
        self.assertEqual(gc._line_style("[GATE 01] FAIL   x")[1], (0.8, 0.0, 0.0))
        self.assertEqual(gc._line_style("Gate 01: Tools  PASS=01  -> PASS")[0], "F2")
        self.assertEqual(gc._line_style("           detail")[0], "F1")


class ColorTests(unittest.TestCase):
    RESULTS = [{"gate": g, "gate_name": "x", "check": "c", "status": s, "detail": "d"}
               for g, s in ((3, gc.PASS), (4, gc.FAIL), (5, gc.ERROR), (9, gc.MANUAL))]

    def test_only_colors_are_added(self):
        lines = gc.report_lines(self.RESULTS, [3, 4, 5, 9], {"generated_at_utc": "2026-12-20T07:00:00Z"})
        for line in "\n".join(lines).split("\n"):
            self.assertEqual(re.sub(r"\x1b\[\d+m", "", gc.paint(line)), line)
            self.assertNotIn("\x1b", line)  # the reports stay plain text

    def test_status_colors(self):
        for status, color in ((gc.PASS, gc.GREEN), (gc.FAIL, gc.RED), (gc.ERROR, gc.YELLOW), (gc.MANUAL, gc.YELLOW)):
            self.assertIn(f"{color}{gc.BOLD}{status}{gc.RESET}", gc.paint(f"[GATE 01] {status:<6} a check"))

    def test_scoreboard_line(self):
        line = gc.paint("Gate 09: AWS  PASS=07  FAIL=00  ERROR=00  MANUAL=01  -> MANUAL")
        self.assertIn(f"{gc.GREEN}PASS=07{gc.RESET}", line)
        self.assertIn("  FAIL=00  ", line)  # zero counts are not colored
        self.assertTrue(line.endswith(f"-> {gc.YELLOW}{gc.BOLD}MANUAL{gc.RESET}"))

    def test_result_colors(self):
        for text, color in (("ALL 13 GATES PASSED.", gc.GREEN), ("NOT READY - resolve", gc.RED),
                            ("AUTOMATED CHECKS PASSED - complete the remaining MANUAL items.", gc.YELLOW)):
            self.assertTrue(gc.paint(f"RESULT: {text}").startswith(color))

    def test_modes(self):
        with contextlib.redirect_stdout(io.StringIO()):  # not a terminal
            self.assertFalse(gc.use_color("auto"))
            self.assertTrue(gc.use_color("always"))
            self.assertFalse(gc.use_color("never"))


class RevokedSigninTests(unittest.TestCase):
    def signin(self, code):
        return {"createdDateTime": "2026-12-20T05:42:00Z", "status": {"errorCode": code}}

    def test_not_assigned_passes(self):
        self.assertEqual(gc.revoked_signin_result(self.signin(50105))[0], gc.PASS)

    def test_other_errors_are_manual(self):
        for code in (50126, 50074, 50076, 50053):
            self.assertEqual(gc.revoked_signin_result(self.signin(code))[0], gc.MANUAL, code)

    def test_success_is_manual(self):
        # The success may predate the revocation.
        self.assertEqual(gc.revoked_signin_result(self.signin(0))[0], gc.MANUAL)

    def test_no_signin_is_manual(self):
        self.assertEqual(gc.revoked_signin_result(None)[0], gc.MANUAL)


class Gate10Tests(unittest.TestCase):
    """Only the current user's sign-ins count: a rebuilt user keeps its name but gets a new ID."""
    UPN = "test-user@example.com"

    def run_gate(self, user, signins, expect_revoked=False):
        args = SimpleNamespace(added_users="", expect_revoked=expect_revoked, signin_days=7, color="never")
        cfg = {"user_upn": self.UPN, "gcp_app_name": "GCP app", "aws_app_name": "AWS app"}
        checker = gc.Checker(args, cfg)
        checker.entra_user = lambda upn: user

        def graph_list(path, pages=10, base=""):
            # Apply the filter as Microsoft Graph would.
            field, value = re.search(r"(userId|userPrincipalName) eq '([^']+)'", path).groups()
            return [s for s in signins if s[field] == value]
        checker.graph_list = graph_list
        with contextlib.redirect_stdout(io.StringIO()):
            checker.gate10()
        return [r["status"] for r in checker.results]

    def signin(self, user_id, app, code=0):
        return {"userId": user_id, "userPrincipalName": self.UPN, "appDisplayName": app,
                "createdDateTime": "2026-12-22T22:16:40Z", "status": {"errorCode": code},
                "authenticationRequirement": "multiFactorAuthentication"}

    def test_current_user_passes(self):
        signins = [self.signin("new", "GCP app"), self.signin("new", "AWS app")]
        self.assertEqual(self.run_gate({"id": "new"}, signins), [gc.PASS, gc.PASS])

    def test_deleted_users_signins_do_not_count(self):
        signins = [self.signin("old", "GCP app"), self.signin("old", "AWS app"), self.signin("new", "AWS app")]
        self.assertEqual(self.run_gate({"id": "new"}, signins), [gc.MANUAL, gc.PASS])

    def test_deleted_users_refusals_do_not_prove_a_revocation(self):
        signins = [self.signin("old", "GCP app", 50105), self.signin("old", "AWS app", 50105)]
        self.assertEqual(self.run_gate({"id": "new"}, signins, expect_revoked=True), [gc.MANUAL, gc.MANUAL])

    def test_missing_user_fails(self):
        signins = [self.signin("old", "GCP app"), self.signin("old", "AWS app")]
        self.assertEqual(self.run_gate(None, signins), [gc.FAIL])


class AgentIdentityTests(unittest.TestCase):
    TF = Path(__file__).resolve().parents[2] / "terraform"
    NOW = datetime(2026, 12, 22, tzinfo=timezone.utc)
    GRAPH_SP = {"id": "graph", "appRoles": [{"id": "r1", "value": "User.Read.All"}, {"id": "r2", "value": "AuditLog.Read.All"},
                                            {"id": "w1", "value": "User.ReadWrite.All"}]}

    def statuses(self, *roles, resource="graph"):
        rows = [{"appRoleId": r, "resourceId": resource} for r in roles]
        return [s for _, s, _ in gc.evaluate_agent_roles(rows, self.GRAPH_SP, ["User.Read.All", "AuditLog.Read.All"])]

    def test_roles_and_settings_read_from_the_code(self):
        roles = gc.parse_agent_roles((self.TF / "11-ai-agent.tf").read_text(encoding="utf-8"))
        self.assertEqual(len(roles), 5)
        self.assertTrue(all(".Read." in r for r in roles))
        defaults = gc.parse_variable_defaults((self.TF / "2-variables.tf").read_text(encoding="utf-8"))
        self.assertEqual(defaults["ai_agent_secret_days"], 30)
        self.assertIs(defaults["ai_agent_enabled"], True)

    def test_exact_read_only_roles_pass(self):
        self.assertEqual(self.statuses("r1", "r2"), [gc.PASS] * 3)

    def test_missing_role_fails(self):
        self.assertEqual(self.statuses("r1")[0], gc.FAIL)

    def test_write_role_fails_both_checks(self):
        self.assertEqual(self.statuses("r1", "r2", "w1")[:2], [gc.FAIL, gc.FAIL])

    def test_unknown_role_and_other_app_fail(self):
        self.assertEqual(self.statuses("r1", "r2", "zz")[:2], [gc.FAIL, gc.FAIL])
        self.assertEqual(self.statuses("r1", resource="other")[2], gc.FAIL)

    def test_roles_unreadable_is_an_error(self):
        self.assertEqual(gc.evaluate_agent_roles([], self.GRAPH_SP, [])[0][1], gc.ERROR)

    def test_secret_lifetime(self):
        def status(*ends):
            return gc.evaluate_agent_secret([{"endDateTime": e} for e in ends], 30, self.NOW)[0]
        self.assertEqual(status("2027-01-20T00:00:00Z"), gc.PASS)
        self.assertEqual(status("2028-12-22T00:00:00Z"), gc.FAIL)   # too long
        self.assertEqual(status("2026-12-21T00:00:00Z"), gc.FAIL)   # expired
        self.assertEqual(status(), gc.FAIL)
        self.assertEqual(status("2027-01-20T00:00:00Z", "2027-01-20T00:00:00Z"), gc.FAIL)  # one added by hand


if __name__ == "__main__":
    unittest.main()
