#!/usr/bin/env python3
"""Azure Lab 1 — Microsoft Foundry as Claude Code model provider (next lab stage).

Read-only preflight by default. Does not create Foundry resources/deployments,
assign RBAC roles, edit Claude project settings, or replace Azure MCP.

Usage:
  python 09_setup_claude_foundry.py
  python 09_setup_claude_foundry.py --launch

Configure in existing lab1.env (see lab1.env.example):
  FOUNDRY_RESOURCE=your-foundry-resource-name
  FOUNDRY_RESOURCE_GROUP=tiqs-resource-group
  FOUNDRY_OPUS_DEPLOYMENT=actual-deployment-name
  FOUNDRY_SONNET_DEPLOYMENT=actual-deployment-name
  FOUNDRY_HAIKU_DEPLOYMENT=actual-deployment-name

Uses the signed-in Azure CLI *user* for Microsoft Foundry inference. This is
separate from graph-connector, which Part 1 uses for Graph and Part 3 uses for
Azure MCP. Deployment names must be created in the Foundry portal first.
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
ALLOWED = {
    "GRAPH_APP_ID", "GRAPH_APP_NAME", "GRAPH_RESOURCE_GROUP", "GRAPH_KV_NAME",
    "GRAPH_SECRET_NAME", "GRAPH_CREATE_APP", "FOUNDRY_RESOURCE",
    "FOUNDRY_RESOURCE_GROUP", "FOUNDRY_BASE_URL", "FOUNDRY_OPUS_DEPLOYMENT",
    "FOUNDRY_SONNET_DEPLOYMENT", "FOUNDRY_HAIKU_DEPLOYMENT",
}


def heading(num: int, label: str) -> None:
    print(f"\n=== {num}. {label} ===", flush=True)


def load_env() -> dict[str, str]:
    values = {k: os.environ.get(k, "") for k in ALLOWED}
    if CONFIG.is_file():
        for n, raw in enumerate(CONFIG.read_text(encoding="utf-8-sig").splitlines(), 1):
            line = raw.strip()
            if not line or line.startswith("#"):
                continue
            if line.startswith("export "):
                line = line[7:].strip()
            key, sep, value = line.partition("=")
            key = key.strip()
            if sep and key.startswith("LAB1_"):
                continue  # Settings for scripts 01-06
            if not sep or key not in ALLOWED:
                raise ValueError(f"Unsupported entry at {CONFIG.name}:{n}: {key}")
            value = value.strip()
            if len(value) >= 2 and value[0] == value[-1] and value[0] in "\"'":
                value = value[1:-1]
            values[key] = value
    return values


def run_az(*args: str, optional: bool = False):
    exe = shutil.which("az")
    if not exe:
        raise RuntimeError("Azure CLI not found. Install Azure CLI and run az login.")
    result = subprocess.run(
        [exe, *args, "--output", "json"], cwd=ROOT, capture_output=True,
        text=True, timeout=90, env={**os.environ, "MSYS_NO_PATHCONV": "1"},
    )
    if result.returncode:
        if optional:
            return None
        raise RuntimeError(f"Azure CLI check failed ({args[0]} {args[1] if len(args)>1 else ''}); exit={result.returncode}. Check Azure login, resource, and RBAC.")
    try:
        return json.loads(result.stdout) if result.stdout.strip() else None
    except ValueError as exc:
        raise RuntimeError("Azure CLI returned invalid JSON") from exc


def model_names(env: dict[str, str]) -> dict[str, str]:
    return {
        "opus": env["FOUNDRY_OPUS_DEPLOYMENT"],
        "sonnet": env["FOUNDRY_SONNET_DEPLOYMENT"],
        "haiku": env["FOUNDRY_HAIKU_DEPLOYMENT"],
    }


def main() -> int:
    parser = argparse.ArgumentParser(description="Microsoft Foundry readiness for Claude Code")
    parser.add_argument("--launch", action="store_true", help="Launch Claude Code with Foundry provider, without editing settings")
    args = parser.parse_args()

    print("=" * 70)
    print("MICROSOFT FOUNDRY CLAUDE CODE CONNECTIVITY TEST — PART 4")
    print("=" * 70)
    env = load_env()

    heading(1, "PREREQUISITES / EXISTING LAB")
    for binary in ("python", "az", "claude"):
        available = bool(shutil.which(binary))
        print(f"{binary}: {'FOUND' if available else 'MISSING'}")
        if not available:
            return 3
    print("Existing Parts 1–3 configuration is left unchanged.")

    heading(2, "AZURE ACCOUNT / FOUNDRY RESOURCE")
    account = run_az("account", "show", optional=True)
    if not account:
        print("[FAIL] Azure CLI not signed in. Run az login.")
        return 3
    print(f"Subscription: {account.get('name')}\nTenant: {account.get('tenantId')}")
    resource = env["FOUNDRY_RESOURCE"].strip()
    group = (env["FOUNDRY_RESOURCE_GROUP"] or env["GRAPH_RESOURCE_GROUP"]).strip()
    base_url = env["FOUNDRY_BASE_URL"].strip()
    if not resource and not base_url:
        print("[CONFIG] Add FOUNDRY_RESOURCE to lab1.env after provisioning the Claude-capable Foundry resource.")
        return 3
    if resource and ("/" in resource or "." in resource or ":" in resource):
        print("[FAIL] FOUNDRY_RESOURCE must be a resource name, not a URL/hostname.")
        return 3
    if not group:
        print("[FAIL] Set FOUNDRY_RESOURCE_GROUP or GRAPH_RESOURCE_GROUP.")
        return 3
    if resource:
        foundry = run_az("cognitiveservices", "account", "show", "--name", resource,
                         "--resource-group", group, optional=True)
        if not foundry:
            print(f"[FAIL] Foundry resource {resource!r} not accessible in resource group {group!r}.")
            print("Provision/verify the resource in the Microsoft Foundry portal; do not assume an existing Foundry project has Claude models.")
            return 3
        print(f"Foundry resource: {foundry.get('name')} (kind={foundry.get('kind')}, location={foundry.get('location')})")
    else:
        print("Using configured FOUNDRY_BASE_URL; resource inventory validation skipped.")
    if base_url and (not base_url.startswith("https://") or not base_url.rstrip("/").endswith("/anthropic")):
        print("[FAIL] FOUNDRY_BASE_URL must be an HTTPS Foundry Anthropic endpoint ending in /anthropic.")
        return 3

    heading(3, "CLAUDE MODEL DEPLOYMENTS")
    names = model_names(env)
    configured = {k: v for k, v in names.items() if v}
    if not configured:
        print("[FAIL] No model deployment names configured. Create a Claude deployment in Foundry and set FOUNDRY_SONNET_DEPLOYMENT (or Opus/Haiku).")
        return 3
    for kind, deployment in names.items():
        print(f"{kind.capitalize()}: {deployment or 'NOT CONFIGURED'}")
    if resource:
        deployments = run_az("cognitiveservices", "account", "deployment", "list",
                             "--name", resource, "--resource-group", group, optional=True)
        if deployments is None:
            print("[WARN] Could not list deployments via Azure CLI; verify them in the Foundry portal. This is not proof of deployment availability.")
        else:
            existing = {d.get("name", "").lower() for d in deployments if isinstance(d, dict)}
            missing = [v for v in configured.values() if v.lower() not in existing]
            if missing:
                print("[FAIL] These configured deployment names were not returned by the Azure resource listing: " + ", ".join(missing))
                return 3
            print("[ OK ] Configured deployment names found in Azure resource listing (inference not yet tested).")

    heading(4, "AUTHENTICATION / ACCESS REVIEW")
    if os.environ.get("ANTHROPIC_FOUNDRY_API_KEY") or os.environ.get("ANTHROPIC_FOUNDRY_AUTH_TOKEN"):
        print("[WARN] Existing Foundry API key/token variables detected; launch will unset them to use Azure CLI user authentication.")
    print("Mode: Microsoft Entra ID default credential chain, using signed-in Azure CLI user.")
    print("Required: Azure AI User or Cognitive Services User on the appropriate Foundry resource/deployment.")
    print("No RBAC role assignments will be created or modified by this script.")

    heading(5, "PROJECT / MCP ISOLATION")
    print("Existing .mcp.json, CLAUDE.md, and .claude/settings.json: unchanged.")
    print("Foundry launches in a separate sibling workspace so the Azure MCP server cannot fall back to a more privileged az login identity.")
    print("Graph app-only permissions and Azure MCP Reader identity are separate from Foundry inference authentication.")

    heading(6, "LAUNCH OR VERIFY")
    if not args.launch:
        print("[PASS] Local Foundry preflight completed. To launch: python 09_setup_claude_foundry.py --launch")
        print("Inside Claude Code, run /status; provider must show Microsoft Foundry. Send a small prompt to verify inference.")
        return 0

    launch_env = os.environ.copy()
    # Prevent the Part 3 MCP app's client secret from becoming the Foundry inference identity.
    for key in ("ANTHROPIC_FOUNDRY_API_KEY", "ANTHROPIC_FOUNDRY_AUTH_TOKEN",
                "AZURE_CLIENT_SECRET", "AZURE_CLIENT_ID", "AZURE_CLIENT_CERTIFICATE_PATH",
                "AZURE_USERNAME", "AZURE_PASSWORD"):
        launch_env.pop(key, None)
    launch_env["CLAUDE_CODE_USE_FOUNDRY"] = "1"
    if resource:
        launch_env["ANTHROPIC_FOUNDRY_RESOURCE"] = resource
        launch_env.pop("ANTHROPIC_FOUNDRY_BASE_URL", None)
    else:
        launch_env["ANTHROPIC_FOUNDRY_BASE_URL"] = base_url
        launch_env.pop("ANTHROPIC_FOUNDRY_RESOURCE", None)
    for kind, variable in (("opus", "ANTHROPIC_DEFAULT_OPUS_MODEL"),
                           ("sonnet", "ANTHROPIC_DEFAULT_SONNET_MODEL"),
                           ("haiku", "ANTHROPIC_DEFAULT_HAIKU_MODEL")):
        if names[kind]:
            launch_env[variable] = names[kind]
        else:
            launch_env.pop(variable, None)
    # Claude Code discovers project .mcp.json from its working directory.
    # Never launch in lab1 with AZURE_CLIENT_SECRET stripped: its MCP server
    # could then fall back to the human az login with broader Azure RBAC.
    workspace = ROOT.parent / "lab1-foundry-provider"
    workspace.mkdir(parents=True, exist_ok=True)
    project_mcp = workspace / ".mcp.json"
    if project_mcp.exists():
        raise RuntimeError(f"Refusing to launch: {project_mcp} exists. Review MCP identity isolation first.")
    print(f"Foundry-only workspace: {workspace}")
    print("No MCP servers are loaded for this Foundry provider test (project or user scope).")
    print("Launching Claude Code using Microsoft Foundry. This may change the model billing provider.")
    print("No API key, client secret, or token is printed or saved.")
    # User-scope MCP servers (~/.claude.json) load in every folder; with no
    # --mcp-config given, --strict-mcp-config starts the session with none.
    code = subprocess.call([shutil.which("claude"), "--strict-mcp-config"], cwd=workspace, env=launch_env)
    return code


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, ValueError, RuntimeError, subprocess.TimeoutExpired) as exc:
        print(f"\n[FAIL] {exc}", file=sys.stderr)
        sys.exit(3)
