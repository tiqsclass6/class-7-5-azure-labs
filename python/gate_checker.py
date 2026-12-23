#!/usr/bin/env python3
"""Gate checker for cross-cloud-iam-entra-id-user-deployment.

Checks each part of the project and reports PASS, FAIL, ERROR, or MANUAL per check.

- Standard library only. Shells out to terraform, az, aws, and gcloud.
- Read-only. It creates, changes, and deletes nothing. terraform plan runs with -lock=false.
- Never prints or saves passwords or tokens. It does not read the sensitive Terraform outputs.
- Masks the tenant, AWS account, and organization IDs in everything it prints or saves.
- Writes the results as JSON, text, and PDF (reports/gate_report.json, .txt, .pdf).

Settings come from terraform/2-variables.tf (defaults), then terraform/terraform.tfvars,
then the command line. Exit code 0 means no FAIL or ERROR; 2 means at least one.

Examples:
  python python/gate_checker.py                    # all gates
  python python/gate_checker.py --gates 3,4,5      # some gates
  python python/gate_checker.py --skip-plan        # skip the slow terraform plan
  python python/gate_checker.py --expect-revoked   # after user_in_group = false
  python python/gate_checker.py --color always     # if the terminal shows no colors
"""
from __future__ import annotations

import argparse
import json
import os
import re
import shutil
import subprocess
import sys
import textwrap
import zlib
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any, Dict, Iterable, List, Optional, Tuple
from urllib.parse import quote

PASS = "PASS"
FAIL = "FAIL"
ERROR = "ERROR"
MANUAL = "MANUAL"

GRAPH = "https://graph.microsoft.com/v1.0"
REPO_ROOT = Path(__file__).resolve().parent.parent
MFA_POLICY_NAME = "Require MFA for cross-cloud users"
LICENSE_SKUS = ("AAD_PREMIUM", "AAD_PREMIUM_P2")  # Entra ID P1 and P2
MSGRAPH_APP_ID = "00000003-0000-0000-c000-000000000000"  # Microsoft Graph, the same in every tenant

GATES = {
    1: "Tools and sign-in",
    2: "Terraform code and state",
    3: "Entra user",
    4: "Entra group and membership",
    5: "MFA policy and licensing",
    6: "Google Cloud app in Entra",
    7: "Google Cloud workforce federation",
    8: "AWS app assignment and SCIM",
    9: "AWS IAM Identity Center",
    10: "Sign-ins with MFA",
    11: "Added users",
    12: "Repository hygiene",
    13: "AI agent identity",
}


# ---------------------------------------------------------------------------
# Pure helpers (unit-tested offline in python/tests/test_gate_checker.py)
# ---------------------------------------------------------------------------

def _parse_value(raw: str) -> Any:
    raw = raw.strip()
    if raw in ("true", "false"):
        return raw == "true"
    if raw.startswith('"') and raw.endswith('"'):
        return raw[1:-1]
    if raw.isdigit():
        return int(raw)
    if raw.startswith("["):
        try:
            return json.loads(raw)
        except json.JSONDecodeError:
            return None
    return None


def parse_variable_defaults(text: str) -> Dict[str, Any]:
    """Default values of simple variables in a Terraform variables file."""
    out: Dict[str, Any] = {}
    for match in re.finditer(r'^variable\s+"(\w+)"\s*\{(.*?)^\}', text, re.S | re.M):
        default = re.search(r'^\s*default\s*=\s*(.+?)\s*$', match.group(2), re.M)
        if default:
            value = _parse_value(default.group(1))
            if value is not None:
                out[match.group(1)] = value
    return out


def parse_tfvars(text: str) -> Dict[str, Any]:
    """Simple key = value lines of a .tfvars file (strings, booleans, one-line lists)."""
    out: Dict[str, Any] = {}
    for line in text.splitlines():
        match = re.match(r'^\s*(\w+)\s*=\s*("(?:[^"\\]|\\.)*"|\[[^\]]*\]|true|false)', line)
        if match:
            value = _parse_value(match.group(2))
            if value is not None:
                out[match.group(1)] = value
    return out


def mask(text: str, secrets: Iterable[str]) -> str:
    """Replace each real identifier with a placeholder."""
    for secret, placeholder in secrets:
        if secret:
            text = re.sub(re.escape(secret), placeholder, text, flags=re.I)
    return text


def plan_result(returncode: int, output: str) -> Tuple[str, str]:
    """Map terraform plan -detailed-exitcode to a result."""
    summary = next((line.strip() for line in output.splitlines() if line.strip().startswith("Plan:")), "")
    if returncode == 0:
        return PASS, "No changes: the deployment matches the code."
    if returncode == 2:
        return FAIL, f"The deployment differs from the code ({summary or 'changes pending'}). Review terraform plan."
    errors = [line.strip() for line in output.splitlines() if line.strip().startswith("Error")]
    return ERROR, (errors[0] if errors else f"terraform plan exit code {returncode}")


def expected_added_users(cfg: Dict[str, Any], cli_names: Optional[str]) -> Optional[List[str]]:
    """Added usernames that should exist, or None when unknown."""
    keys = [f"new_user_{i}" for i in range(1, 6)]
    if all(key in cfg for key in keys):
        names = [str(cfg[key]).strip().lower() for key in keys]
        return [name for name in names if name]
    if cli_names is not None:
        return [name.strip().lower() for name in cli_names.split(",") if name.strip()]
    return None


def evaluate_mfa_policy(policy: Dict[str, Any], must_include: List[str],
                        expected_users: Optional[List[str]]) -> List[Tuple[str, str, str]]:
    """Checks on a Conditional Access policy. Returns (check, status, detail) tuples."""
    out: List[Tuple[str, str, str]] = []
    users = (policy.get("conditions") or {}).get("users") or {}
    included = [u for u in users.get("includeUsers") or []]
    controls = (policy.get("grantControls") or {}).get("builtInControls") or []

    state = policy.get("state")
    out.append(("Policy is on", PASS if state == "enabled" else FAIL, f"state = {state}"))
    out.append(("Policy requires MFA", PASS if "mfa" in controls else FAIL, f"grant controls = {controls}"))
    missing = [u for u in must_include if u not in included]
    out.append(("Policy covers the project's users", PASS if not missing else FAIL,
                "all covered" if not missing else f"{len(missing)} user(s) not covered"))
    wide = "All" in included or users.get("includeGroups") or users.get("includeRoles")
    out.append(("Policy covers no one else (no All, groups, or roles)", FAIL if wide else PASS,
                "scoped to named users only" if not wide else "the policy is wider than the project's users"))
    if expected_users is not None:
        extra = [u for u in included if u not in expected_users]
        out.append(("Policy has no leftover users", PASS if not extra else FAIL,
                    f"{len(included)} user(s) covered" if not extra else f"{len(extra)} user(s) not in this project"))
    return out


def evaluate_gcp_app(app: Dict[str, Any], redirect_uri: str) -> List[Tuple[str, str, str]]:
    out: List[Tuple[str, str, str]] = []
    web = app.get("web") or {}
    implicit = (web.get("implicitGrantSettings") or {}).get("enableIdTokenIssuance")
    out.append(("Single tenant", PASS if app.get("signInAudience") == "AzureADMyOrg" else FAIL,
                f"signInAudience = {app.get('signInAudience')}"))
    out.append(("ID tokens enabled (implicit flow)", PASS if implicit else FAIL, f"enableIdTokenIssuance = {implicit}"))
    uris = web.get("redirectUris") or []
    out.append(("Redirect URI points at the workforce provider", PASS if redirect_uri in uris else FAIL,
                f"{len(uris)} redirect URI(s); expected one ends with {redirect_uri.split('/providers/')[-1]}"))
    claims = app.get("groupMembershipClaims")
    out.append(("Token carries assigned groups only", PASS if claims == "ApplicationGroup" else FAIL,
                f"groupMembershipClaims = {claims}"))
    id_claims = [c.get("name") for c in ((app.get("optionalClaims") or {}).get("idToken") or [])]
    out.append(("groups claim in the ID token", PASS if "groups" in id_claims else FAIL, f"idToken claims = {id_claims}"))
    secrets = app.get("passwordCredentials") or []
    out.append(("No client secret", PASS if not secrets else FAIL, f"{len(secrets)} client secret(s)"))
    return out


def parse_signin_scopes(text: str) -> List[str]:
    """Read local.gcp_signin_scopes from terraform/5-entra-gcp-app.tf, so the check follows the code."""
    match = re.search(r"gcp_signin_scopes\s*=\s*\[([^\]]*)\]", text)
    return re.findall(r'"([^"]+)"', match.group(1)) if match else []


def evaluate_consent_grant(grants: List[Dict[str, Any]], graph_sp_id: str,
                           scopes: List[str]) -> Tuple[str, str]:
    """Admin consent from 5-entra-gcp-app.tf: one tenant-wide (AllPrincipals) grant to Microsoft
    Graph with exactly the sign-in scopes. Without it users see "Need admin approval"."""
    if not scopes:
        return ERROR, "could not read gcp_signin_scopes from 5-entra-gcp-app.tf"
    tenant_wide = [g for g in grants if g.get("consentType") == "AllPrincipals" and g.get("resourceId") == graph_sp_id]
    if not tenant_wide:
        return FAIL, f"no tenant-wide grant to Microsoft Graph ({len(grants)} grant(s) in all): apply stage 1"
    granted = sorted({w for g in tenant_wide for w in (g.get("scope") or "").split()})
    missing = [w for w in scopes if w not in granted]
    extra = [w for w in granted if w not in scopes]
    if missing:
        return FAIL, f"missing scope(s) {missing}; granted {granted}"
    if extra:
        return FAIL, f"grants more than sign-in: extra scope(s) {extra}"
    return PASS, f"AllPrincipals: {' '.join(granted)}"


def parse_agent_roles(text: str) -> List[str]:
    """Read local.ai_agent_graph_roles from terraform/11-ai-agent.tf, so the check follows the code."""
    match = re.search(r"ai_agent_graph_roles\s*=\s*\[([^\]]*)\]", text)
    return re.findall(r'"([^"]+)"', match.group(1)) if match else []


def evaluate_agent_roles(assignments: List[Dict[str, Any]], graph_sp: Dict[str, Any],
                         wanted: List[str]) -> List[Tuple[str, str, str]]:
    """The agent holds exactly the Graph permissions in the code, all of them read-only."""
    check = "Exactly the Microsoft Graph permissions in the code"
    if not wanted:
        return [(check, ERROR, "could not read ai_agent_graph_roles from 11-ai-agent.tf")]
    names = {role["id"]: role.get("value") or role["id"] for role in graph_sp.get("appRoles") or []}
    on_graph = [a for a in assignments if a.get("resourceId") == graph_sp.get("id")]
    granted = sorted(names.get(a.get("appRoleId"), "unknown permission") for a in on_graph)
    missing, extra = sorted(set(wanted) - set(granted)), sorted(set(granted) - set(wanted))
    detail = " ".join(granted) or "none"
    out = [(check, FAIL if missing or extra else PASS,
            detail + (f"; missing {missing}" if missing else "") + (f"; extra {extra}" if extra else ""))]
    writes = [n for n in granted if not re.search(r"\.Read(Basic)?(\.|$)", n)]
    out.append(("Every permission is read-only", FAIL if writes or not granted else PASS,
                f"not read-only: {writes}" if writes else f"{len(granted)} permission(s)"))
    other = len(assignments) - len(on_graph)
    out.append(("No permissions on other apps", FAIL if other else PASS, f"{other} found"))
    return out


def evaluate_agent_secret(credentials: List[Dict[str, Any]], max_days: int, now: datetime) -> Tuple[str, str]:
    """One client secret, not expired, that ends within ai_agent_secret_days."""
    if len(credentials) != 1:
        return FAIL, f"{len(credentials)} client secrets; expected 1 (from Terraform)"
    end = datetime.strptime(credentials[0]["endDateTime"][:19], "%Y-%m-%dT%H:%M:%S").replace(tzinfo=timezone.utc)
    days = (end - now).total_seconds() / 86400
    if days <= 0:
        return FAIL, "expired: terraform apply makes a new one"
    return (PASS if days <= max_days else FAIL), f"expires in {days:.0f} day(s); limit {max_days}"


def evaluate_provider(provider: Dict[str, Any], tenant_id: str, client_id: str) -> List[Tuple[str, str, str]]:
    out: List[Tuple[str, str, str]] = []
    oidc = provider.get("oidc") or {}
    sso = oidc.get("webSsoConfig") or {}
    mapping = provider.get("attributeMapping") or {}
    out.append(("Provider is active", PASS if provider.get("state") == "ACTIVE" else FAIL, f"state = {provider.get('state')}"))
    issuer = f"https://login.microsoftonline.com/{tenant_id}/v2.0"
    out.append(("Issuer is the Entra tenant", PASS if oidc.get("issuerUri") == issuer else FAIL, "issuerUri checked"))
    out.append(("Client ID is the Google Cloud app", PASS if oidc.get("clientId") == client_id else FAIL, "clientId checked"))
    out.append(("Sign-in uses ID tokens", PASS if sso.get("responseType") == "ID_TOKEN" else FAIL,
                f"responseType = {sso.get('responseType')}"))
    wanted = {"google.subject": "assertion.oid", "google.groups": "assertion.groups"}
    wrong = [k for k, v in wanted.items() if mapping.get(k) != v]
    out.append(("Attribute mapping (subject = oid, groups = groups)", PASS if not wrong else FAIL,
                "as expected" if not wrong else f"wrong: {wrong}"))
    condition = provider.get("attributeCondition") or ""
    out.append(("Only this tenant's tokens accepted", PASS if tenant_id in condition else FAIL, "attributeCondition checked"))
    return out


def split_deleted(names: Iterable[str]) -> Tuple[List[str], List[str]]:
    """Split usernames into live ones and users deleted in Entra. When Entra soft-deletes a user,
    it puts the object ID (32 hex characters) in front of the UPN, and SCIM copies that to AWS."""
    live, deleted = [], []
    for name in names:
        match = re.match(r"^[0-9a-f]{32}(.+@.+)$", name)
        (deleted if match else live).append(match.group(1) if match else name)
    return sorted(live), sorted(deleted)


def latest(records: List[Dict[str, Any]], key: str) -> Optional[Dict[str, Any]]:
    return max(records, key=lambda r: r.get(key) or "", default=None)


# AADSTS50105: the user is not assigned to the app, which is what removing them
# from the group causes. Other errors (wrong password 50126, MFA not completed
# 50074/50076, throttling) do not prove revocation.
NOT_ASSIGNED_CODE = 50105


def revoked_signin_result(last: Optional[Dict[str, Any]]) -> Tuple[str, str]:
    """Result and detail for a revoked user's latest sign-in to one app."""
    if not last:
        return MANUAL, "no sign-in yet: try one in a fresh private window"
    code = (last.get("status") or {}).get("errorCode")
    when = last.get("createdDateTime")
    if code == NOT_ASSIGNED_CODE:
        return PASS, f"{when} error {code} (not assigned to the app)"
    if code in (0, None):
        # It may predate the revocation, so this is not proof either way.
        return MANUAL, f"{when} succeeded: if that was after revocation the user still has access; try again in a fresh private window"
    return MANUAL, f"{when} error {code} is not {NOT_ASSIGNED_CODE} (not assigned): sign in again in a fresh private window"


def gate_counts(results: List[Dict[str, Any]], gate: Optional[int] = None) -> Dict[str, int]:
    rows = [r for r in results if gate is None or r["gate"] == gate]
    return {s: sum(r["status"] == s for r in rows) for s in (PASS, FAIL, ERROR, MANUAL)}


def gate_status(counts: Dict[str, int]) -> str:
    """The gate's overall result: its worst check, or NO CHECKS if nothing ran."""
    if not any(counts.values()):
        return "NO CHECKS"
    return next((s for s in (ERROR, FAIL, MANUAL) if counts[s]), PASS)


def scoreboard(results: List[Dict[str, Any]], gates: List[int]) -> Tuple[List[str], int]:
    """FINAL SCOREBOARD lines and the exit code (0 = no FAIL or ERROR, 2 otherwise)."""
    width = 96
    first, last = min(gates), max(gates)
    span = f"GATES {first:02d}-{last:02d}" if len(gates) > 1 else f"GATE {first:02d}"
    lines = ["", "=" * width, f"FINAL SCOREBOARD - CROSS-CLOUD ENTRA ID USER DEPLOYMENT {span}", "=" * width]
    for gate in gates:
        c = gate_counts(results, gate)
        lines.append(f"Gate {gate:02d}: {GATES[gate]:<34} PASS={c[PASS]:02d}  FAIL={c[FAIL]:02d}  "
                     f"ERROR={c[ERROR]:02d}  MANUAL={c[MANUAL]:02d}  -> {gate_status(c)}")
    total = gate_counts(results)
    lines.append("-" * width)
    for status in (PASS, FAIL, ERROR, MANUAL):
        lines.append(f"{status:<7}: {total[status]}")
    passed = sum(gate_status(gate_counts(results, g)) == PASS for g in gates)
    lines.append(f"Gates fully passed: {passed} of {len(gates)}")
    if total[FAIL] or total[ERROR]:
        lines.append("\nRESULT: NOT READY - resolve FAIL/ERROR items before sign-off.")
        return lines, 2
    if total[MANUAL]:
        lines.append("\nRESULT: AUTOMATED CHECKS PASSED - complete the remaining MANUAL items.")
    elif len(gates) == len(GATES):
        lines.append(f"\nRESULT: ALL {len(GATES)} GATES PASSED.")
    else:
        lines.append(f"\nRESULT: SELECTED GATES PASSED ({span}).")
    return lines, 0


def report_lines(results: List[Dict[str, Any]], gates: List[int], meta: Dict[str, Any]) -> List[str]:
    """The text report: a header, every check by gate, then the FINAL SCOREBOARD."""
    lines = [
        "GATE CHECK REPORT - CROSS-CLOUD ENTRA ID USER DEPLOYMENT",
        f"Generated (UTC): {meta['generated_at_utc']}",
        f"Gates run: {', '.join(f'{g:02d}' for g in gates)}",
        f"Expect revoked: {'yes' if meta.get('expect_revoked') else 'no'}",
        "Read-only run. Tenant, account, and organization IDs are masked.",
    ]
    for gate in gates:
        lines += ["", f"=== Gate {gate:02d}: {GATES[gate]} ==="]
        for row in (r for r in results if r["gate"] == gate):
            lines.append(f"[GATE {gate:02d}] {row['status']:<6} {row['check']}")
            lines.append(f"           {row['detail']}")
    lines += scoreboard(results, gates)[0]
    return lines


def _pdf_text(text: str) -> str:
    text = text.encode("latin-1", "replace").decode("latin-1")
    return text.replace("\\", "\\\\").replace("(", "\\(").replace(")", "\\)")


def _line_style(line: str) -> Tuple[str, Tuple[float, float, float]]:
    """Font and color for one report line: headings bold, statuses colored."""
    black, green, red, amber, blue = (0, 0, 0), (0.0, 0.5, 0.1), (0.8, 0.0, 0.0), (0.75, 0.45, 0.0), (0.1, 0.2, 0.55)
    status = re.match(r"^\[GATE \d+\] (\w+)", line) or re.search(r"-> (PASS|FAIL|ERROR|MANUAL|NO CHECKS)$", line)
    if status:
        word = status.group(1)
        return "F2", {"PASS": green, "FAIL": red, "ERROR": red, "MANUAL": amber}.get(word, black)
    if line.startswith("RESULT:"):
        return "F2", red if "NOT READY" in line else green
    if line.startswith(("===", "GATE CHECK REPORT", "FINAL SCOREBOARD")):
        return "F2", blue
    return "F1", black


def write_pdf(path: Path, lines: List[str], title: str) -> int:
    """Write the report lines to a PDF (US Letter, Courier 8.5 pt). Returns the page count."""
    width, height, margin, size, leading, cols = 612, 792, 40, 8.5, 10.5, 104
    wrapped: List[str] = []
    for line in (part for line in lines for part in line.split("\n")):
        if len(line) <= cols:
            wrapped.append(line)
            continue
        indent = " " * (len(line) - len(line.lstrip()) or 11)
        wrapped += textwrap.wrap(line, cols, subsequent_indent=indent, break_long_words=True) or [""]
    per_page = int((height - 2 * margin - 20) // leading)
    pages = [wrapped[i:i + per_page] for i in range(0, len(wrapped), per_page)] or [[]]

    objects: List[bytes] = []

    def add(obj: bytes) -> int:
        objects.append(obj)
        return len(objects)

    catalog = add(b"")  # filled in below
    pages_obj = add(b"")
    font1 = add(b"<< /Type /Font /Subtype /Type1 /BaseFont /Courier /Encoding /WinAnsiEncoding >>")
    font2 = add(b"<< /Type /Font /Subtype /Type1 /BaseFont /Courier-Bold /Encoding /WinAnsiEncoding >>")
    kids = []
    for number, page_lines in enumerate(pages, 1):
        ops = []
        y = height - margin
        for line in page_lines:
            font, (cr, cg, cb) = _line_style(line)
            ops.append(f"BT /{font} {size} Tf {cr} {cg} {cb} rg {margin} {y:.1f} Td ({_pdf_text(line)}) Tj ET")
            y -= leading
        footer = f"{title} - page {number} of {len(pages)}"
        ops.append(f"BT /F1 7.5 Tf 0.4 0.4 0.4 rg {margin} {margin - 18} Td ({_pdf_text(footer)}) Tj ET")
        stream = zlib.compress("\n".join(ops).encode("latin-1"))
        content = add(b"<< /Length %d /Filter /FlateDecode >>\nstream\n" % len(stream) + stream + b"\nendstream")
        kids.append(add((f"<< /Type /Page /Parent {pages_obj} 0 R /MediaBox [0 0 {width} {height}] "
                         f"/Resources << /Font << /F1 {font1} 0 R /F2 {font2} 0 R >> >> "
                         f"/Contents {content} 0 R >>").encode()))
    objects[catalog - 1] = f"<< /Type /Catalog /Pages {pages_obj} 0 R >>".encode()
    objects[pages_obj - 1] = f"<< /Type /Pages /Kids [{' '.join(f'{k} 0 R' for k in kids)}] /Count {len(kids)} >>".encode()
    info = add(f"<< /Title ({_pdf_text(title)}) /Producer (gate_checker.py) >>".encode("latin-1"))

    out = bytearray(b"%PDF-1.4\n%\xe2\xe3\xcf\xd3\n")
    offsets = []
    for index, obj in enumerate(objects, 1):
        offsets.append(len(out))
        out += f"{index} 0 obj\n".encode() + obj + b"\nendobj\n"
    xref = len(out)
    out += f"xref\n0 {len(objects) + 1}\n0000000000 65535 f \n".encode()
    out += b"".join(f"{offset:010d} 00000 n \n".encode() for offset in offsets)
    out += f"trailer\n<< /Size {len(objects) + 1} /Root {catalog} 0 R /Info {info} 0 R >>\nstartxref\n{xref}\n%%EOF\n".encode()
    path.write_bytes(bytes(out))
    return len(pages)


# ---------------------------------------------------------------------------
# Terminal colors, the same as the earlier labs' checkers. The reports stay plain text.
# ---------------------------------------------------------------------------

GREEN, RED, YELLOW, CYAN, BOLD, RESET = "\033[92m", "\033[91m", "\033[93m", "\033[96m", "\033[1m", "\033[0m"
STATUS_COLORS = {PASS: GREEN, FAIL: RED, ERROR: YELLOW, MANUAL: YELLOW}


def use_color(mode: str) -> bool:
    """--color auto: only in a terminal, and not when NO_COLOR is set."""
    if mode == "auto":
        return sys.stdout.isatty() and not os.getenv("NO_COLOR")
    return mode == "always"


def paint(line: str) -> str:
    """One console line with colors: headings cyan, statuses and nonzero counts in their status color."""
    if line.startswith(("===", "---", "FINAL SCOREBOARD", "Reports:")):
        return f"{CYAN}{BOLD}{line}{RESET}"
    if line.startswith("RESULT:"):
        color = RED if "NOT READY" in line else YELLOW if "MANUAL" in line else GREEN
        return f"{color}{BOLD}{line}{RESET}"
    fully = re.match(r"Gates fully passed: (\d+) of (\d+)$", line)
    if fully:
        return f"{GREEN if fully.group(1) == fully.group(2) else YELLOW}{BOLD}{line}{RESET}"
    total = re.match(r"(PASS|FAIL|ERROR|MANUAL) *: (\d+)$", line)
    if total:
        return f"{STATUS_COLORS[total.group(1)]}{line}{RESET}" if int(total.group(2)) else line
    check = re.match(r"(\[GATE \d+\] )(PASS|FAIL|ERROR|MANUAL)\b(.*)$", line)
    if check:
        return f"{check.group(1)}{STATUS_COLORS[check.group(2)]}{BOLD}{check.group(2)}{RESET}{check.group(3)}"
    if re.match(r"Gate \d+: .* -> ", line):
        line = re.sub(r"\b(PASS|FAIL|ERROR|MANUAL)=(\d+)",
                      lambda m: f"{STATUS_COLORS[m.group(1)]}{m.group(0)}{RESET}" if int(m.group(2)) else m.group(0), line)
        return re.sub(r"-> (.+)$", lambda m: f"-> {STATUS_COLORS.get(m.group(1), YELLOW)}{BOLD}{m.group(1)}{RESET}", line)
    return line


# ---------------------------------------------------------------------------
# Checker
# ---------------------------------------------------------------------------

class Checker:
    def __init__(self, args: argparse.Namespace, cfg: Dict[str, Any]) -> None:
        self.args = args
        self.color = use_color(args.color)
        self.cfg = cfg
        self.results: List[Dict[str, Any]] = []
        self.cache: Dict[str, Any] = {}
        tenant = str(cfg.get("tenant_id", ""))
        self.secrets = [
            (tenant, "<TENANT_ID>"),
            (tenant.replace("-", ""), "<TENANT_ID>"),
            (str(cfg.get("aws_account_id", "")), "############"),
            (str(cfg.get("gcp_organization_id", "")), "<GCP_ORGANIZATION_ID>"),
        ]
        self.upn = str(cfg["user_upn"]).lower()
        self.domain = self.upn.split("@")[1]
        self.added = expected_added_users(cfg, args.added_users)
        self.revoked = [str(n).strip().lower() for n in (cfg.get("revoked_new_users") or [])]
        self.first_in_group = bool(cfg.get("user_in_group", True)) and not args.expect_revoked

    # -- output -------------------------------------------------------------
    def say(self, text: str) -> None:
        for line in text.split("\n"):
            print(paint(line) if self.color else line)

    def add(self, gate: int, check: str, status: str, detail: str) -> None:
        detail = mask(str(detail), self.secrets)
        self.results.append({"gate": gate, "gate_name": GATES[gate], "check": check, "status": status, "detail": detail})
        self.say(f"[GATE {gate:02d}] {status:<6} {check}")
        self.say(f"           {detail}")

    def add_all(self, gate: int, items: List[Tuple[str, str, str]]) -> None:
        for check, status, detail in items:
            self.add(gate, check, status, detail)

    # -- commands -----------------------------------------------------------
    def command(self, cmd: List[str], cwd: Optional[Path] = None, timeout: Optional[int] = None) -> Tuple[int, str, str]:
        exe = shutil.which(cmd[0]) or cmd[0]
        if cmd[0] == "az" and exe.lower().endswith(".cmd"):
            # az.cmd runs through cmd.exe, which splits Graph URLs at "&". Run az's own Python instead.
            bundled = Path(exe).parent.parent / "python.exe"
            if bundled.exists():
                cmd = [str(bundled), "-IBm", "azure.cli", *cmd[1:]]
                exe = cmd[0]
        try:
            proc = subprocess.run([exe, *cmd[1:]], cwd=cwd, text=True, capture_output=True, check=False,
                                  timeout=timeout or self.args.timeout, encoding="utf-8", errors="replace",
                                  env={**os.environ, "AWS_PAGER": ""})
            return proc.returncode, proc.stdout.strip(), proc.stderr.strip()
        except FileNotFoundError:
            return 127, "", f"command not found: {cmd[0]}"
        except subprocess.TimeoutExpired:
            return 124, "", f"timed out after {timeout or self.args.timeout}s: {cmd[0]} {cmd[1] if len(cmd) > 1 else ''}"

    def json_cmd(self, cmd: List[str]) -> Any:
        rc, out, err = self.command(cmd)
        if rc != 0:
            raise RuntimeError((err or out or f"exit code {rc}").splitlines()[-1][:300])
        return json.loads(out or "null")

    def graph(self, path: str) -> Any:
        return self.json_cmd(["az", "rest", "--method", "get", "--url", f"{GRAPH}{path}", "--only-show-errors"])

    def graph_list(self, path: str, pages: int = 10, base: str = GRAPH) -> List[Dict[str, Any]]:
        url, items = f"{base}{path}", []
        for _ in range(pages):
            data = self.json_cmd(["az", "rest", "--method", "get", "--url", url, "--only-show-errors"])
            items.extend(data.get("value", []))
            url = data.get("@odata.nextLink")
            if not url:
                break
        return items

    def aws(self, *args: str) -> Any:
        cmd = ["aws", *args, "--output", "json", "--region", str(self.cfg.get("aws_region", "us-east-1"))]
        if self.cfg.get("aws_profile"):
            cmd += ["--profile", str(self.cfg["aws_profile"])]
        return self.json_cmd(cmd)

    def gcloud(self, *args: str) -> Any:
        return self.json_cmd(["gcloud", *args, "--format=json"])

    # -- cached lookups -------------------------------------------------------
    def cached(self, key: str, fn):
        if key not in self.cache:
            self.cache[key] = fn()
        return self.cache[key]

    def entra_user(self, upn: str) -> Optional[Dict[str, Any]]:
        def fetch():
            try:
                return self.graph(f"/users/{quote(upn)}?$select=id,userPrincipalName,accountEnabled,givenName,surname,mail")
            except RuntimeError as exc:
                if "does not exist" in str(exc) or "Request_ResourceNotFound" in str(exc) or "NotFound" in str(exc):
                    return None
                raise
        return self.cached(f"user:{upn}", fetch)

    def entra_group(self) -> Dict[str, Any]:
        def fetch():
            name = self.cfg["group_name"]
            groups = self.graph_list(f"/groups?$filter=displayName eq '{name}'&$select=id,displayName,securityEnabled")
            if len(groups) != 1:
                raise RuntimeError(f"expected one group named {name}, found {len(groups)}")
            return groups[0]
        return self.cached("group", fetch)

    def group_members(self) -> List[Dict[str, Any]]:
        gid = self.entra_group()["id"]
        return self.cached("members", lambda: self.graph_list(f"/groups/{gid}/members?$select=id,userPrincipalName"))

    def service_principal(self, name: str) -> Dict[str, Any]:
        def fetch():
            sps = self.graph_list(f"/servicePrincipals?$filter=displayName eq '{name}'&$select=id,appId,displayName,appRoleAssignmentRequired")
            if len(sps) != 1:
                raise RuntimeError(f"expected one enterprise app named {name}, found {len(sps)}")
            return sps[0]
        return self.cached(f"sp:{name}", fetch)

    def gcp_app(self) -> Dict[str, Any]:
        def fetch():
            name = self.cfg["gcp_app_name"]
            apps = self.graph_list(f"/applications?$filter=displayName eq '{name}'"
                                   "&$select=id,appId,signInAudience,web,groupMembershipClaims,optionalClaims,passwordCredentials")
            if len(apps) != 1:
                raise RuntimeError(f"expected one app registration named {name}, found {len(apps)}")
            return apps[0]
        return self.cached("gcp_app", fetch)

    def expected_member_upns(self) -> Optional[List[str]]:
        if self.added is None:
            return None
        upns = [self.upn] if self.first_in_group else []
        upns += [f"{n}@{self.domain}" for n in self.added if n not in self.revoked]
        return upns

    def sso(self) -> Dict[str, str]:
        def fetch():
            inst = self.aws("sso-admin", "list-instances")["Instances"][0]
            return {"arn": inst["InstanceArn"], "store": inst["IdentityStoreId"]}
        return self.cached("sso", fetch)

    def aws_user(self, upn: str) -> Optional[Dict[str, Any]]:
        def fetch():
            users = self.aws("identitystore", "list-users", "--identity-store-id", self.sso()["store"],
                             "--filters", f"AttributePath=UserName,AttributeValue={upn}")["Users"]
            return users[0] if users else None
        return self.cached(f"aws_user:{upn}", fetch)

    def run_gate(self, gate: int, fn) -> None:
        self.say(f"\n=== Gate {gate:02d}: {GATES[gate]} ===")
        try:
            fn()
        except Exception as exc:  # one broken lookup must not stop the other gates
            self.add(gate, "Gate could not finish", ERROR, f"{type(exc).__name__}: {exc}")

    # -- gates ----------------------------------------------------------------
    def gate01(self) -> None:
        for tool in ("terraform", "az", "aws", "gcloud", "git"):
            self.add(1, f"{tool} installed", PASS if shutil.which(tool) else FAIL, "found" if shutil.which(tool) else "not on PATH")
        rc, out, err = self.command(["az", "account", "show", "--query", "tenantId", "-o", "tsv"])
        ok = rc == 0 and out.strip().lower() == str(self.cfg["tenant_id"]).lower()
        self.add(1, "Azure CLI signed in to the lab tenant", PASS if ok else FAIL,
                 "tenant matches" if ok else (err.splitlines()[-1] if rc else "signed in to another tenant: run az login --tenant"))
        try:
            account = self.aws("sts", "get-caller-identity")["Account"]
            ok = account == str(self.cfg["aws_account_id"])
            self.add(1, "AWS CLI signed in to the lab account", PASS if ok else FAIL, "account matches" if ok else "another account")
        except RuntimeError as exc:
            self.add(1, "AWS CLI signed in to the lab account", FAIL, str(exc))
        rc, out, _ = self.command(["gcloud", "config", "get-value", "account"])
        self.add(1, "gcloud signed in", PASS if rc == 0 and out else FAIL, "an account is active" if out else "run gcloud auth login")
        rc, _, _ = self.command(["gcloud", "auth", "application-default", "print-access-token"])  # output discarded
        self.add(1, "Application Default Credentials for Terraform", PASS if rc == 0 else FAIL,
                 "available" if rc == 0 else "run gcloud auth application-default login")
        domain = self.graph(f"/domains/{self.domain}")
        self.add(1, f"Domain {self.domain} verified", PASS if domain.get("isVerified") else FAIL, f"isVerified = {domain.get('isVerified')}")

    def gate02(self) -> None:
        tf = self.args.terraform_dir
        self.add(2, "terraform.tfvars exists", PASS if (tf / "terraform.tfvars").exists() else FAIL, "local settings file")
        rc, out, err = self.command(["terraform", "validate", "-no-color"], cwd=tf)
        self.add(2, "terraform validate", PASS if rc == 0 else FAIL, (out or err).splitlines()[0] if (out or err) else f"exit {rc}")
        if self.args.skip_plan:
            self.add(2, "terraform plan shows no changes", MANUAL, "skipped (--skip-plan)")
            return
        cmd = ["terraform", "plan", "-detailed-exitcode", "-input=false", "-lock=false", "-no-color"]
        if not all(f"new_user_{i}" in self.cfg for i in range(1, 6)):
            names = (self.added or []) + [""] * 5
            cmd += [f"-var=new_user_{i}={names[i - 1]}" for i in range(1, 6)]
        rc, out, err = self.command(cmd, cwd=tf, timeout=max(self.args.timeout, 600))
        status, detail = plan_result(rc, out + "\n" + err)
        self.add(2, "terraform plan shows no changes", status, detail)

    def gate03(self) -> None:
        user = self.entra_user(self.upn)
        self.add(3, f"User {self.upn} exists", PASS if user else FAIL, "found" if user else "not found: apply stage 1")
        if not user:
            return
        self.add(3, "Account enabled", PASS if user.get("accountEnabled") else FAIL, f"accountEnabled = {user.get('accountEnabled')}")
        names = user.get("givenName") and user.get("surname")
        self.add(3, "First and last name set (AWS SCIM needs both)", PASS if names else FAIL,
                 f"{user.get('givenName')} {user.get('surname')}")
        self.add(3, "mail set to the sign-in name (SAML and SCIM read it)",
                 PASS if (user.get("mail") or "").lower() == self.upn else FAIL, f"mail = {user.get('mail')}")

    def gate04(self) -> None:
        group = self.entra_group()
        self.add(4, f"Group {group['displayName']} exists", PASS, "found")
        self.add(4, "Security group", PASS if group.get("securityEnabled") else FAIL, f"securityEnabled = {group.get('securityEnabled')}")
        upns = sorted((m.get("userPrincipalName") or "").lower() for m in self.group_members())
        in_group = self.upn in upns
        want = "member" if self.first_in_group else "not a member (revoked)"
        self.add(4, f"{self.upn} is {want}", PASS if in_group == self.first_in_group else FAIL,
                 "as expected" if in_group == self.first_in_group else ("missing" if self.first_in_group else "still a member"))
        expected = self.expected_member_upns()
        if expected is None:
            self.add(4, "Members match the code", MANUAL, f"{len(upns)} member(s); pass --added-users to compare")
        else:
            extra, missing = sorted(set(upns) - set(expected)), sorted(set(expected) - set(upns))
            self.add(4, "Members match the code", PASS if not extra and not missing else FAIL,
                     f"{len(upns)} member(s)" + (f"; unexpected {extra}" if extra else "") + (f"; missing {missing}" if missing else ""))

    def gate05(self) -> None:
        policies = self.graph_list("/identity/conditionalAccess/policies")
        policy = next((p for p in policies if p.get("displayName") == self.args.mfa_policy_name), None)
        self.add(5, f"Policy '{self.args.mfa_policy_name}' exists", PASS if policy else FAIL, "found" if policy else "not found")
        if not policy:
            return
        first = self.entra_user(self.upn)
        must = [first["id"]] if first else []
        expected_ids: Optional[List[str]] = None
        if self.added is not None:
            expected_ids = list(must)
            for name in self.added:  # revoked users stay covered by MFA
                user = self.entra_user(f"{name}@{self.domain}")
                if user:
                    expected_ids.append(user["id"])
                    must.append(user["id"])
        self.add_all(5, evaluate_mfa_policy(policy, must, expected_ids))
        covered = len(((policy.get("conditions") or {}).get("users") or {}).get("includeUsers") or [])
        skus = self.graph_list("/subscribedSkus")
        licenses = sum((s.get("prepaidUnits") or {}).get("enabled", 0) for s in skus if s.get("skuPartNumber") in LICENSE_SKUS)
        self.add(5, "Enough Entra ID P1/P2 licenses for the covered users", PASS if covered <= licenses else FAIL,
                 f"{covered} covered user(s), {licenses} license(s)")

    def gate06(self) -> None:
        app = self.gcp_app()
        self.add(6, f"App registration '{self.cfg['gcp_app_name']}' exists", PASS, "found")
        pool, prov = self.cfg["workforce_pool_id"], self.cfg["workforce_provider_id"]
        redirect = f"https://auth.cloud.google/signin-callback/locations/global/workforcePools/{pool}/providers/{prov}"
        self.add_all(6, evaluate_gcp_app(app, redirect))
        sp = self.service_principal(self.cfg["gcp_app_name"])
        self.add(6, "Only assigned users and groups can sign in", PASS if sp.get("appRoleAssignmentRequired") else FAIL,
                 f"appRoleAssignmentRequired = {sp.get('appRoleAssignmentRequired')}")
        assigned = self.graph_list(f"/servicePrincipals/{sp['id']}/appRoleAssignedTo")
        gid = self.entra_group()["id"]
        self.add(6, "Group assigned to the Google Cloud app", PASS if any(a.get("principalId") == gid for a in assigned) else FAIL,
                 f"{len(assigned)} assignment(s)")
        scopes = parse_signin_scopes((self.args.terraform_dir / "5-entra-gcp-app.tf").read_text(encoding="utf-8"))
        graph_sp = self.graph_list(f"/servicePrincipals?$filter=appId eq '{MSGRAPH_APP_ID}'&$select=id", pages=1)
        grants = self.graph_list(f"/oauth2PermissionGrants?$filter=clientId eq '{sp['id']}'", pages=1)
        status, detail = evaluate_consent_grant(grants, graph_sp[0]["id"] if graph_sp else "", scopes)
        self.add(6, "Admin consent for the sign-in scopes", status, detail)

    def gate07(self) -> None:
        pool_id, prov_id = self.cfg["workforce_pool_id"], self.cfg["workforce_provider_id"]
        pool = self.gcloud("iam", "workforce-pools", "describe", pool_id, "--location=global")
        self.add(7, f"Workforce pool {pool_id} is active", PASS if pool.get("state") == "ACTIVE" else FAIL, f"state = {pool.get('state')}")
        self.add(7, "Pool belongs to the organization",
                 PASS if pool.get("parent") == f"organizations/{self.cfg['gcp_organization_id']}" else FAIL, f"parent = {pool.get('parent')}")
        self.add(7, "Session lasts one hour", PASS if pool.get("sessionDuration") == "3600s" else FAIL,
                 f"sessionDuration = {pool.get('sessionDuration')}")
        provider = self.gcloud("iam", "workforce-pools", "providers", "describe", prov_id,
                               f"--workforce-pool={pool_id}", "--location=global")
        self.add_all(7, evaluate_provider(provider, str(self.cfg["tenant_id"]), self.gcp_app()["appId"]))
        policy = self.gcloud("projects", "get-iam-policy", str(self.cfg["gcp_project_id"]))
        principal = f"principalSet://iam.googleapis.com/locations/global/workforcePools/{pool_id}/group/{self.entra_group()['id']}"
        role = self.cfg["gcp_role"]
        bound = any(b.get("role") == role and principal in (b.get("members") or []) for b in policy.get("bindings", []))
        self.add(7, f"Group has {role} on {self.cfg['gcp_project_id']}", PASS if bound else FAIL,
                 "binding found" if bound else "no binding for the group's principalSet")

    def gate08(self) -> None:
        sp = self.service_principal(self.cfg["aws_app_name"])
        self.add(8, "AWS app found (from the AWS lab)", PASS, self.cfg["aws_app_name"])
        assigned = self.graph_list(f"/servicePrincipals/{sp['id']}/appRoleAssignedTo")
        gid = self.entra_group()["id"]
        self.add(8, "Group assigned to the AWS app (in SCIM scope)", PASS if any(a.get("principalId") == gid for a in assigned) else FAIL,
                 "assigned" if any(a.get("principalId") == gid for a in assigned) else "not assigned: apply stage 1")
        jobs = self.graph(f"/servicePrincipals/{sp['id']}/synchronization/jobs").get("value", [])
        if not jobs:
            self.add(8, "SCIM provisioning job exists", FAIL, "no job: set up provisioning in the AWS lab")
            return
        status = jobs[0].get("status") or {}
        self.add(8, "SCIM job running", PASS if status.get("code") == "Active" else FAIL, f"status = {status.get('code')}")
        self.add(8, "SCIM job not in quarantine", PASS if not status.get("quarantine") else FAIL,
                 "no quarantine" if not status.get("quarantine") else str((status.get("quarantine") or {}).get("reason")))
        upns = self.expected_member_upns() or ([self.upn] if self.first_in_group else [])
        since = (datetime.now(timezone.utc) - timedelta(days=30)).strftime("%Y-%m-%dT%H:%M:%SZ")
        for upn in upns:
            user = self.entra_user(upn)
            if not user:
                self.add(8, f"Last SCIM result for {upn}", FAIL, "user not in Entra")
                continue
            logs = self.graph_list(f"/auditLogs/provisioning?$filter=servicePrincipal/id eq '{sp['id']}' "
                                   f"and sourceIdentity/id eq '{user['id']}' and activityDateTime ge {since}&$top=20", pages=1)
            last = latest(logs, "activityDateTime")
            if not last:
                self.add(8, f"Last SCIM result for {upn}", MANUAL, "no provisioning events in 30 days; check AWS (gate 09)")
            else:
                result = (last.get("provisioningStatusInfo") or {}).get("status")
                reason = ((last.get("provisioningStatusInfo") or {}).get("errorInformation") or {}).get("reason") or ""
                self.add(8, f"Last SCIM result for {upn}", PASS if result in ("success", "skipped") else FAIL,
                         f"{last.get('activityDateTime')} {last.get('provisioningAction')} {result} {reason[:150]}".strip())

    def gate09(self) -> None:
        sso = self.sso()
        self.add(9, "IAM Identity Center instance found", PASS, "found")
        try:
            gid = self.aws("identitystore", "get-group-id", "--identity-store-id", sso["store"], "--alternate-identifier",
                           json.dumps({"UniqueAttribute": {"AttributePath": "DisplayName", "AttributeValue": self.cfg["group_name"]}}))["GroupId"]
        except RuntimeError as exc:
            self.add(9, f"Group {self.cfg['group_name']} synced to AWS", FAIL, f"not found: wait for SCIM ({exc})")
            return
        self.add(9, f"Group {self.cfg['group_name']} synced to AWS", PASS, "found")
        expected = self.expected_member_upns()
        check_upns = expected if expected is not None else ([self.upn] if self.first_in_group else [])
        for upn in check_upns:
            user = self.aws_user(upn)
            ok = bool(user and (user.get("Name") or {}).get("GivenName") and (user.get("Name") or {}).get("FamilyName"))
            self.add(9, f"{upn} in AWS with first and last name", PASS if ok else FAIL, "found" if ok else "missing: wait for SCIM or provision on demand")
        memberships = self.aws("identitystore", "list-group-memberships", "--identity-store-id", sso["store"], "--group-id", gid)
        member_ids = {m["MemberId"].get("UserId") for m in memberships.get("GroupMemberships", [])}
        names = set()
        for uid in member_ids:
            names.add(self.aws("identitystore", "describe-user", "--identity-store-id", sso["store"], "--user-id", uid)["UserName"].lower())
        first_ok = (self.upn in names) == self.first_in_group
        self.add(9, f"{self.upn} {'in' if self.first_in_group else 'removed from'} the AWS group", PASS if first_ok else FAIL,
                 "as expected" if first_ok else "not yet: SCIM runs every 40 minutes")
        if expected is not None:
            live, deleted = split_deleted(names - set(expected))
            missing = sorted(set(expected) - names)
            self.add(9, "AWS group members match Entra", PASS if not live and not missing else FAIL,
                     f"{len(names) - len(deleted)} current member(s)" + (f"; unexpected {live}" if live else "")
                     + (f"; missing {missing} (SCIM runs every 40 minutes)" if missing else ""))
            if deleted:
                self.add(9, "No users deleted in Entra left in the AWS group", MANUAL,
                         f"{len(deleted)} left: {deleted}. They cannot sign in (no Entra account). SCIM should remove them "
                         "once Entra deletes them permanently (30 days after deletion, or sooner from Deleted users).")
        sets = self.aws("sso-admin", "list-permission-sets", "--instance-arn", sso["arn"])["PermissionSets"]
        ps_arn = None
        for arn in sets:
            ps = self.aws("sso-admin", "describe-permission-set", "--instance-arn", sso["arn"], "--permission-set-arn", arn)["PermissionSet"]
            if ps["Name"] == self.cfg["aws_permission_set_name"]:
                ps_arn = arn
                break
        self.add(9, f"Permission set {self.cfg['aws_permission_set_name']} exists", PASS if ps_arn else FAIL, "found" if ps_arn else "not found")
        if not ps_arn:
            return
        assignments = self.aws("sso-admin", "list-account-assignments", "--instance-arn", sso["arn"],
                               "--account-id", str(self.cfg["aws_account_id"]), "--permission-set-arn", ps_arn)["AccountAssignments"]
        ok = any(a["PrincipalType"] == "GROUP" and a["PrincipalId"] == gid for a in assignments)
        self.add(9, "Permission set assigned to the group on the account (stage 2)", PASS if ok else FAIL,
                 "assigned" if ok else "not assigned: set aws_group_synced = true and apply")

    def gate10(self) -> None:
        since = (datetime.now(timezone.utc) - timedelta(days=self.args.signin_days)).strftime("%Y-%m-%dT%H:%M:%SZ")
        upns = [self.upn] + [f"{n}@{self.domain}" for n in (self.added or [])]
        apps = [("Google Cloud", self.cfg["gcp_app_name"]), ("AWS", self.cfg["aws_app_name"])]
        for upn in upns:
            user = self.entra_user(upn)
            if not user:
                self.add(10, f"Sign-ins of {upn}", FAIL, "user not in Entra")
                continue
            # By ID, not name: a rebuilt user has the same name as the deleted one, whose sign-ins stay in the log.
            # beta: v1.0 sign-ins do not include authenticationRequirement.
            logs = self.graph_list(f"/auditLogs/signIns?$filter=userId eq '{user['id']}' and createdDateTime ge {since}&$top=100",
                                   pages=2, base="https://graph.microsoft.com/beta")
            revoked = (upn == self.upn and not self.first_in_group) or upn.split("@")[0] in self.revoked
            for label, app in apps:
                mine = [s for s in logs if s.get("appDisplayName") == app]
                if revoked:
                    result, detail = revoked_signin_result(latest(mine, "createdDateTime"))
                    self.add(10, f"{upn}: latest {label} sign-in blocked (revoked)", result, detail)
                    continue
                good = [s for s in mine if ((s.get("status") or {}).get("errorCode") == 0)
                        and s.get("authenticationRequirement") == "multiFactorAuthentication"]
                last = latest(good, "createdDateTime")
                self.add(10, f"{upn}: {label} sign-in with MFA in the last {self.args.signin_days} days",
                         PASS if last else MANUAL,
                         f"latest {last.get('createdDateTime')}" if last else "none found: sign in, then run this gate again")

    def gate11(self) -> None:
        if self.added is None:
            self.add(11, "Added users known", MANUAL, "set new_user_1..5 in terraform.tfvars or pass --added-users")
            return
        self.add(11, "Added users in the code", PASS, f"{len(self.added)} expected" + (f", {len(self.revoked)} revoked" if self.revoked else ""))
        bad = [r for r in self.revoked if r not in self.added]
        if bad:
            self.add(11, "revoked_new_users names are added users", FAIL, f"unknown: {bad}")
        for name in self.added:
            upn = f"{name}@{self.domain}"
            user = self.entra_user(upn)
            first, last = (part.title() for part in name.split(".", 1))  # same as title() in Terraform
            ok = bool(user and user.get("accountEnabled") and user.get("givenName") == first and user.get("surname") == last)
            self.add(11, f"{upn} in Entra, enabled, named {first} {last}", PASS if ok else FAIL,
                     f"{user.get('givenName')} {user.get('surname')}" if user else "not found: apply")
        if not self.added:
            others = [m for m in self.group_members() if (m.get("userPrincipalName") or "").lower() != self.upn]
            self.add(11, "No added users left in the group", PASS if not others else FAIL, f"{len(others)} other member(s)")
            for line in self.args.removed_users.split(",") if self.args.removed_users else []:
                upn = f"{line.strip().lower()}@{self.domain}"
                gone = self.entra_user(upn) is None
                self.add(11, f"{upn} removed from Entra", PASS if gone else FAIL, "deleted" if gone else "still exists")

    def gate12(self) -> None:
        # Tracked plus untracked-but-not-ignored: everything a commit could publish.
        rc, out, err = self.command(["git", "ls-files", "-co", "--exclude-standard"], cwd=REPO_ROOT)
        if rc != 0:
            self.add(12, "Git repository", ERROR, err or "git ls-files failed")
            return
        files = out.splitlines()
        self.add(12, "terraform.tfvars not committable (ignored)", FAIL if any(f.endswith("terraform.tfvars") for f in files) else PASS, "checked")
        state = [f for f in files if re.search(r"\.tfstate(\.|$)|\.tfplan$", f)]
        self.add(12, "No state or plan files committable", FAIL if state else PASS, f"{len(state)} found")
        self.add(12, "Provider lock file kept in Git", PASS if "terraform/.terraform.lock.hcl" in files else FAIL, "terraform/.terraform.lock.hcl")
        rc, _, _ = self.command(["git", "check-ignore", "-q", "reports/gate_report.json"], cwd=REPO_ROOT)
        self.add(12, "Checker reports ignored by Git", PASS if rc == 0 else FAIL, "reports/ is in .gitignore" if rc == 0 else "add reports/ to .gitignore")
        needles = [s.encode().lower() for s, _ in self.secrets if s and len(s) >= 8]
        leaks = []
        for name in files:
            try:
                data = (REPO_ROOT / name).read_bytes().lower()
            except OSError:
                continue
            if any(n in data for n in needles):
                leaks.append(name)
        self.add(12, "No real tenant, account, or organization ID in committable files", FAIL if leaks else PASS,
                 f"found in: {leaks}" if leaks else f"{len(files)} files searched")

    def gate13(self) -> None:
        name = self.cfg["ai_agent_app_name"]
        apps = self.graph_list(f"/applications?$filter=displayName eq '{name}'"
                               "&$select=id,appId,signInAudience,passwordCredentials,keyCredentials")
        if len(apps) != 1:
            self.add(13, f"App registration '{name}' exists", FAIL, f"expected one, found {len(apps)}: apply stage 1")
            return
        app = apps[0]
        self.add(13, f"App registration '{name}' exists", PASS, "found")
        self.add(13, "Single tenant", PASS if app.get("signInAudience") == "AzureADMyOrg" else FAIL,
                 f"signInAudience = {app.get('signInAudience')}")
        status, detail = evaluate_agent_secret(app.get("passwordCredentials") or [], int(self.cfg["ai_agent_secret_days"]),
                                               datetime.now(timezone.utc))
        self.add(13, "Client secret is short-lived", status, detail)
        sps = self.graph_list(f"/servicePrincipals?$filter=appId eq '{app['appId']}'&$select=id,accountEnabled", pages=1)
        if not sps:
            self.add(13, "Service principal exists", FAIL, "not found: apply stage 1")
            return
        sp, want = sps[0], bool(self.cfg["ai_agent_enabled"])
        self.add(13, f"Agent is {'enabled' if want else 'stopped'}", PASS if sp.get("accountEnabled") == want else FAIL,
                 f"accountEnabled = {sp.get('accountEnabled')}")
        graph_sp = self.graph_list(f"/servicePrincipals?$filter=appId eq '{MSGRAPH_APP_ID}'&$select=id,appRoles", pages=1)
        wanted = parse_agent_roles((self.args.terraform_dir / "11-ai-agent.tf").read_text(encoding="utf-8"))
        assignments = self.graph_list(f"/servicePrincipals/{sp['id']}/appRoleAssignments")
        self.add_all(13, evaluate_agent_roles(assignments, graph_sp[0] if graph_sp else {}, wanted))
        memberships = self.graph_list(f"/servicePrincipals/{sp['id']}/transitiveMemberOf?$select=id")
        self.add(13, "No directory roles or group memberships", FAIL if memberships else PASS, f"{len(memberships)} found")

    # -- run ------------------------------------------------------------------
    def run(self, gates: List[int]) -> int:
        for gate in gates:
            self.run_gate(gate, getattr(self, f"gate{gate:02d}"))
        per_gate = {f"Gate{g:02d}": gate_counts(self.results, g) for g in gates}
        report = {
            "project": "cross-cloud-iam-entra-id-user-deployment",
            "script": "gate_checker.py",
            "generated_at_utc": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
            "expect_revoked": self.args.expect_revoked,
            "gates": gates,
            "summary": gate_counts(self.results),
            "per_gate": per_gate,
            "results": self.results,
        }
        json_path = self.args.report.with_suffix(".json")
        text_path, pdf_path = json_path.with_suffix(".txt"), json_path.with_suffix(".pdf")
        json_path.parent.mkdir(parents=True, exist_ok=True)
        json_path.write_text(json.dumps(report, indent=2), encoding="utf-8")
        text = report_lines(self.results, gates, report)
        text_path.write_text("\n".join(text) + "\n", encoding="utf-8")
        pages = write_pdf(pdf_path, text, "Gate check report - cross-cloud-iam-entra-id-user-deployment")
        lines, code = scoreboard(self.results, gates)
        self.say("\n".join(lines))
        self.say("\nReports:")
        self.say(f"  JSON: {json_path}")
        self.say(f"  Text: {text_path}")
        self.say(f"  PDF:  {pdf_path} ({pages} page{'s' if pages != 1 else ''})")
        return code


def load_config(args: argparse.Namespace) -> Dict[str, Any]:
    tf = args.terraform_dir
    cfg = parse_variable_defaults((tf / "2-variables.tf").read_text(encoding="utf-8"))
    tfvars = tf / "terraform.tfvars"
    if tfvars.exists():
        cfg.update(parse_tfvars(tfvars.read_text(encoding="utf-8")))
    for key in ("tenant_id", "aws_account_id", "aws_profile", "user_upn"):
        value = getattr(args, key, None)
        if value:
            cfg[key] = value
    missing = [k for k in ("tenant_id", "aws_account_id", "gcp_organization_id", "gcp_project_id") if not cfg.get(k)]
    if missing:
        sys.exit(f"Missing settings {missing}: fill in terraform/terraform.tfvars or pass them as options.")
    return cfg


def parse_args(argv: Optional[List[str]] = None) -> argparse.Namespace:
    p = argparse.ArgumentParser(description="Read-only gate checks for cross-cloud-iam-entra-id-user-deployment.")
    p.add_argument("--gates", default="all", help="Gates to run, for example 3,4,5 or 1-6 (default: all)")
    p.add_argument("--terraform-dir", type=Path, default=REPO_ROOT / "terraform")
    p.add_argument("--report", type=Path, default=REPO_ROOT / "reports" / "gate_report.json",
                   help="JSON report path; the .txt and .pdf go next to it with the same name")
    p.add_argument("--tenant-id", dest="tenant_id")
    p.add_argument("--aws-account-id", dest="aws_account_id")
    p.add_argument("--aws-profile", dest="aws_profile")
    p.add_argument("--user-upn", dest="user_upn")
    p.add_argument("--added-users", help="Comma-separated first.last names, when they are not in terraform.tfvars")
    p.add_argument("--removed-users", help="Comma-separated first.last names that should no longer exist in Entra (gate 11)")
    p.add_argument("--expect-revoked", action="store_true", help="Expect the first user to be out of the group")
    p.add_argument("--skip-plan", action="store_true", help="Skip terraform plan in gate 02 (it takes about a minute)")
    p.add_argument("--signin-days", type=int, default=7, help="How far back gate 10 looks (default 7)")
    p.add_argument("--mfa-policy-name", default=MFA_POLICY_NAME)
    p.add_argument("--color", choices=("auto", "always", "never"), default="auto",
                   help="Terminal colors (default auto: on in a terminal unless NO_COLOR is set)")
    p.add_argument("--timeout", type=int, default=120, help="Seconds per command (default 120)")
    return p.parse_args(argv)


def select_gates(spec: str) -> List[int]:
    if spec == "all":
        return sorted(GATES)
    gates = set()
    for part in spec.split(","):
        part = part.strip()
        if "-" in part:
            lo, hi = (int(x) for x in part.split("-", 1))
            gates.update(range(lo, hi + 1))
        elif part:
            gates.add(int(part))
    unknown = sorted(g for g in gates if g not in GATES)
    if unknown:
        raise ValueError(f"unknown gate(s): {unknown}; gates are 1 to {max(GATES)}")
    return sorted(gates)


def main(argv: Optional[List[str]] = None) -> int:
    args = parse_args(argv)
    try:
        gates = select_gates(args.gates)
    except ValueError as exc:
        print(exc, file=sys.stderr)
        return 2
    cfg = load_config(args)
    if os.name == "nt" and use_color(args.color):
        os.system("")  # turns on color codes in older Windows consoles
    print("Gate checker: read-only. IDs are masked in the output and the report.")
    return Checker(args, cfg).run(gates)


if __name__ == "__main__":
    sys.exit(main())
