#!/usr/bin/env python3
"""Microsoft Graph / Azure Claude Code connection — Part 3 of 3.

Run from the existing Azure lab1 directory:
    python 08_setup_claude_azure_mcp.py
    python 08_setup_claude_azure_mcp.py --grant-reader
    python 08_setup_claude_azure_mcp.py --launch

By default configures local project files without changing Azure permissions.
--grant-reader requires a signed-in identity authorized to assign Azure RBAC.
--launch reads the client secret from Key Vault into the Claude process's
memory-only environment; nothing writes that value to repository files.
"""
from __future__ import annotations

import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parent
CONFIG = ROOT / "lab1.env"
GRAPH_API_ID = "00000003-0000-0000-c000-000000000000"
GRAPH_ROLE_ID = "df021288-bdef-4463-88db-98f22de89214"


def heading(number: int, name: str) -> None:
    print(f"\n=== {number}. {name} ===", flush=True)


def load_config() -> dict[str, str]:
    valid = {"GRAPH_APP_ID", "GRAPH_APP_NAME", "GRAPH_RESOURCE_GROUP", "GRAPH_KV_NAME", "GRAPH_SECRET_NAME"}
    values = {key: os.environ.get(key, "") for key in valid}
    if CONFIG.exists():
        for idx, raw in enumerate(CONFIG.read_text(encoding="utf-8-sig").splitlines(), 1):
            line = raw.strip()
            if not line or line.startswith("#"):
                continue
            if line.startswith("export "):
                line = line[7:].strip()
            key, sep, value = line.partition("=")
            key = key.strip()
            if key.startswith(("FOUNDRY_", "LAB1_")):
                continue  # Settings for scripts 01-06 and 09
            if not sep or key not in valid:
                # The Part 1 file may contain additional non-secret options.
                if key == "GRAPH_CREATE_APP":
                    continue
                raise RuntimeError(f"Unexpected setting at {CONFIG.name}:{idx}")
            value = value.strip().strip('"').strip("'")
            values[key] = value
    required = ("GRAPH_APP_ID", "GRAPH_RESOURCE_GROUP", "GRAPH_KV_NAME", "GRAPH_SECRET_NAME")
    missing = [name for name in required if not values.get(name)]
    if missing:
        raise RuntimeError("Missing configuration: " + ", ".join(missing))
    if values["GRAPH_APP_ID"].lower() == GRAPH_API_ID:
        raise RuntimeError("GRAPH_APP_ID must be graph-connector CLIENT ID, not the Microsoft Graph API ID")
    return values


def cli(*args: str, sensitive: bool = False, optional: bool = False):
    exe = shutil.which("az")
    if not exe:
        raise RuntimeError("Azure CLI not installed. Install Azure CLI and run az login.")
    result = subprocess.run([exe, *args, "-o", "json"], capture_output=True, text=True, timeout=120,
                            env={**os.environ, "MSYS_NO_PATHCONV": "1"})
    if result.returncode != 0:
        if optional:
            return None
        # Avoid echoing commands or error payloads that might expose a credential.
        raise RuntimeError("Azure CLI operation failed" + (" (credential retrieval)" if sensitive else f" (exit {result.returncode})"))
    try:
        return json.loads(result.stdout) if result.stdout.strip() else None
    except json.JSONDecodeError:
        raise RuntimeError("Unexpected Azure CLI JSON response") from None


def safe_json(path: Path, obj: object) -> str:
    content = json.dumps(obj, indent=2, ensure_ascii=False) + "\n"
    if path.exists():
        previous = path.read_text(encoding="utf-8")
        if previous == content:
            return "unchanged"
        raise RuntimeError(f"Existing {path.relative_to(ROOT)} differs. Back up/review it before overwriting.")
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(content, encoding="utf-8")
    return "created"


def safe_text(path: Path, content: str) -> str:
    if path.exists():
        if path.read_text(encoding="utf-8") == content:
            return "unchanged"
        raise RuntimeError(f"Existing {path.relative_to(ROOT)} differs. Review before overwriting.")
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(content, encoding="utf-8")
    return "created"


def merge_mcp(path: Path, name: str, entry: dict) -> str:
    """Ensure .mcp.json has the expected server entry; preserve other servers (e.g. Atlassian, GitHub)."""
    if not path.exists():
        return safe_json(path, {"mcpServers": {name: entry}})
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except json.JSONDecodeError:
        raise RuntimeError(f"Existing {path.relative_to(ROOT)} is not valid JSON. Review it before rerunning.") from None
    servers = data.get("mcpServers") if isinstance(data, dict) else None
    if not isinstance(servers, dict) or servers.get(name) != entry:
        raise RuntimeError(f"Existing {path.relative_to(ROOT)} '{name}' entry is missing or differs. Review it before rerunning.")
    others = len(servers) - 1
    return "unchanged" + (f" ({name} entry matches; {others} other server(s) preserved)" if others else "")


def setup_files(cfg: dict[str, str], tenant: str, sub: str) -> None:
    heading(4, "PROJECT WORKSPACE / GUARDED CONFIGURATION")
    claude_md = f"""# Microsoft Graph and Azure operations — Lab 1

## Environment
- Tenant: {tenant}
- Subscription: {sub}
- Entra app: {cfg.get('GRAPH_APP_NAME') or 'graph-connector'} ({cfg['GRAPH_APP_ID']})
- Azure resource group: {cfg['GRAPH_RESOURCE_GROUP']}
- App-only Microsoft Graph role: User.Read.All

## Ground rules
- Read before changing; explain proposed changes and get explicit approval.
- Treat shell `az` commands as the **human's Azure CLI identity**, which may have write access.
- Prefer the Azure MCP server for Azure resource inspection; configure it read-only.
- Never echo, print, read or commit secrets, access tokens, `.env` files, or private keys.
- Do not run resource creation, deletion, credential rotation, or permission escalation without explicit approval.
- When troubleshooting, redact secrets and display only non-sensitive request/correlation IDs.

## Part 1 / Part 2 validation
- `python 06_setup_graph_connector.py`
- `python 07_graph_connectivity_test.py`

## Authentication boundaries
- The `graph-connector` app has Microsoft Graph User.Read.All, not Azure resource access by default.
- `08_setup_claude_azure_mcp.py --launch` supplies the app credential in the Claude process environment.
- The Microsoft-hosted Graph MCP preview, if enabled separately, uses delegated user auth, not the Part 1 app credential.
"""
    settings = {"permissions": {
        "allow": ["Bash(az account show *)", "Bash(az account list *)", "Bash(az group list *)", "Bash(az resource list *)", "Bash(az role assignment list *)", "Bash(python 07_graph_connectivity_test.py *)"],
        "ask": ["Bash(az * create *)", "Bash(az * update *)", "Bash(az * set *)", "Bash(az * start *)", "Bash(az * stop *)", "Bash(az * restart *)", "Bash(az role *)", "Bash(az rest *)"],
        "deny": ["Bash(az * delete*)", "Bash(az * purge*)", "Bash(az keyvault secret show *)", "Bash(az ad app credential *)", "Bash(az ad sp credential *)", "Read(./lab1.env)", "Read(./.env)", "Read(./*.pem)", "Read(./*.key)"]
    }}
    # Azure MCP read-only is independent of Claude's prompt-level permissions.
    azure_mcp = {"type": "stdio", "command": "npx", "args": ["-y", "@azure/mcp@3.0.0", "server", "start", "--read-only"]}
    for path, method, value in (
        (ROOT / "CLAUDE.md", safe_text, claude_md),
        (ROOT / ".claude" / "settings.json", safe_json, settings),
    ):
        print(f"{path.relative_to(ROOT)}: {method(path, value)}")
    print(f".mcp.json: {merge_mcp(ROOT / '.mcp.json', 'azure', azure_mcp)}")
    ignore = ROOT / ".gitignore"
    needed = ["lab1.env", ".env", ".env.*", "!.env.example", "!*.env.example", ".venv/", "__pycache__/", "*.pyc", "*.pem", "*.key", ".claude/settings.local.json"]
    if ignore.exists():
        lines = ignore.read_text(encoding="utf-8").splitlines()
        extra = [entry for entry in needed if entry not in lines]
        if extra:
            with ignore.open("a", encoding="utf-8") as f:
                f.write(("\n" if lines else "") + "\n".join(extra) + "\n")
        print(".gitignore: checked/extended")
    else:
        ignore.write_text("\n".join(needed) + "\n", encoding="utf-8")
        print(".gitignore: created")


def launch(cfg: dict[str, str], tenant: str) -> None:
    heading(7, "LAUNCH CLAUDE CODE")
    if not shutil.which("claude"):
        raise RuntimeError("Claude Code not on PATH. Install/sign in using official Claude Code setup first.")
    value = cli("keyvault", "secret", "show", "--vault-name", cfg["GRAPH_KV_NAME"],
                "--name", cfg["GRAPH_SECRET_NAME"], "--query", "value", sensitive=True)
    if not isinstance(value, str) or not value:
        raise RuntimeError("Key Vault returned no client secret")
    env = os.environ.copy()
    env.update({"AZURE_TENANT_ID": tenant, "AZURE_CLIENT_ID": cfg["GRAPH_APP_ID"], "AZURE_CLIENT_SECRET": value})
    print("Launching Claude Code with Key Vault credential in process environment (not printed).")
    try:
        exit_code = subprocess.call([shutil.which("claude")], cwd=ROOT, env=env)
    finally:
        env.pop("AZURE_CLIENT_SECRET", None)
        value = None
    if exit_code:
        raise RuntimeError(f"Claude exited with status {exit_code}")


def main() -> int:
    print("=" * 70)
    print("MICROSOFT GRAPH PYTHON CONNECTIVITY TEST — PART 3")
    print("=" * 70)
    parser = argparse.ArgumentParser(description="Configure Claude Code Azure MCP in the current lab1 repository")
    parser.add_argument("--grant-reader", action="store_true", help="Explicitly grant graph-connector Reader on lab resource group (requires Azure RBAC admin)")
    parser.add_argument("--launch", action="store_true", help="Launch Claude Code using Key Vault secret in process environment")
    args = parser.parse_args()
    cfg = load_config()

    heading(1, "PREREQUISITES / PARTS 1 AND 2")
    print("Parts 1/2 were previously verified in this lab; rerun their Python scripts for fresh verification.")
    for tool in ("python", "az", "node", "npx", "claude"):
        print(f"{tool}: {'FOUND' if shutil.which(tool) else 'NOT FOUND'}")
    heading(2, "VERIFY AZURE CONTEXT AND APP")
    account = cli("account", "show")
    tenant, sub = account.get("tenantId"), account.get("id")
    if not tenant or not sub:
        raise RuntimeError("No tenant/subscription in Azure CLI context")
    app = cli("ad", "app", "show", "--id", cfg["GRAPH_APP_ID"])
    sp = cli("ad", "sp", "show", "--id", cfg["GRAPH_APP_ID"])
    if not app or not sp:
        raise RuntimeError("App registration or service principal missing")
    print(f"Subscription: {account.get('name')}\nTenant: {tenant}\nClient app: {app.get('displayName')} ({cfg['GRAPH_APP_ID']})")

    heading(3, "AZURE RESOURCE ROLE (READ-ONLY)")
    scope = f"/subscriptions/{sub}/resourceGroups/{cfg['GRAPH_RESOURCE_GROUP']}"
    roles = cli("role", "assignment", "list", "--assignee", sp["id"], "--scope", scope,
                "--include-inherited", "--subscription", sub) or []
    readers = [r for r in roles if r.get("roleDefinitionName") == "Reader"]
    print(f"Scope: {scope}\nReader role: {'FOUND' if readers else 'NOT ASSIGNED'}")
    if args.grant_reader and not readers:
        cli("role", "assignment", "create", "--assignee-object-id", sp["id"],
            "--assignee-principal-type", "ServicePrincipal", "--role", "Reader",
            "--scope", scope, "--subscription", sub)
        print("Reader role assignment created at resource group scope.")
    elif not readers:
        print("No RBAC changes made. To grant read-only access explicitly rerun with --grant-reader.")

    setup_files(cfg, tenant, sub)
    heading(5, "AZURE MCP SERVER CONFIGURATION")
    print(".mcp.json configured with Azure MCP Server --read-only. Approval is required in Claude Code on first use.")
    heading(6, "OPTIONAL MICROSOFT GRAPH MCP PREVIEW")
    print("Not installed automatically: delegated sign-in and custom-client registration must be verified separately.")
    if args.launch:
        launch(cfg, tenant)
    else:
        heading(7, "LAUNCH AND VERIFY")
        print("Run: python 08_setup_claude_azure_mcp.py --launch")
        print("Then inside Claude Code: /mcp; ask to list resource groups and run 07_graph_connectivity_test.py")
    heading(8, "PART 3 STATUS")
    print("[PASS] Local Part 3 configuration completed. Claude MCP connectivity and guardrails require an interactive live test.")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (RuntimeError, OSError, subprocess.TimeoutExpired) as exc:
        print(f"\n[FAIL] {exc}", file=sys.stderr)
        sys.exit(1)
