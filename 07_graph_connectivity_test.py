"""Microsoft Graph Access on Azure — Part 2 of 3 (read-only).

Run from Git Bash or PowerShell:
    python 07_graph_connectivity_test.py
    python 07_graph_connectivity_test.py --top 10

Reads non-secret settings from lab1.env beside this file, retrieves the
client secret from Azure Key Vault through the signed-in Azure CLI, and uses
azure-identity EnvironmentCredential to acquire an app-only Graph token.

Exit codes: 0 success; 1 authentication; 2 Graph API; 3 configuration.
"""

import argparse
import base64
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys

EXIT_AUTH = 1
EXIT_GRAPH = 2
EXIT_CONFIG = 3
GRAPH_SCOPE = "https://graph.microsoft.com/.default"
GRAPH_URL = "https://graph.microsoft.com/v1.0/users"


def fail(message: str, code: int) -> int:
    print(f"[FAIL] {message}", file=sys.stderr)
    return code


def read_config() -> dict[str, str]:
    """Read only expected lab settings; do not execute the env file as Python."""
    path = Path(__file__).resolve().with_name("lab1.env")
    values: dict[str, str] = {}
    allowed = {"GRAPH_APP_ID", "GRAPH_APP_NAME", "GRAPH_RESOURCE_GROUP", "GRAPH_KV_NAME", "GRAPH_SECRET_NAME", "GRAPH_CREATE_APP"}
    if path.exists():
        for number, raw in enumerate(path.read_text(encoding="utf-8-sig").splitlines(), 1):
            line = raw.strip()
            if not line or line.startswith("#"):
                continue
            if line.startswith("export "):
                line = line[7:].strip()
            if "=" not in line:
                raise ValueError(f"Invalid lab1.env line {number}")
            key, value = (part.strip() for part in line.split("=", 1))
            if key.startswith(("FOUNDRY_", "LAB1_")):
                continue  # Settings for scripts 01-06 and 09
            if key not in allowed:
                raise ValueError(f"Unknown lab1.env variable: {key}")
            if len(value) >= 2 and value[0] == value[-1] and value[0] in ('"', "'"):
                value = value[1:-1]
            values[key] = value
    # Consistent with Part 1: file configuration wins over older shell exports.
    return {
        "tenant": os.environ.get("AZURE_TENANT_ID", ""),
        "client": values.get("GRAPH_APP_ID", os.environ.get("GRAPH_APP_ID", os.environ.get("AZURE_CLIENT_ID", ""))),
        "vault": values.get("GRAPH_KV_NAME", os.environ.get("GRAPH_KV_NAME", "")),
        "secret_name": values.get("GRAPH_SECRET_NAME", os.environ.get("GRAPH_SECRET_NAME", "graph-connector-client-secret")),
    }


def cli_json(*args: str):
    exe = shutil.which("az")
    if not exe:
        raise ValueError("Azure CLI not found. Install az and sign in with az login.")
    try:
        proc = subprocess.run([exe, *args, "--output", "json"], capture_output=True,
                              text=True, encoding="utf-8", errors="replace", timeout=90,
                              check=False)
    except (OSError, subprocess.TimeoutExpired) as exc:
        raise ValueError(f"Azure CLI could not complete ({type(exc).__name__}).") from exc
    if proc.returncode != 0:
        # Avoid echoing stderr: it may include sensitive resource or credential data.
        raise ValueError(f"Azure CLI {args[0]} operation failed (exit {proc.returncode}). Check az login and Key Vault access.")
    try:
        return json.loads(proc.stdout)
    except json.JSONDecodeError as exc:
        raise ValueError("Azure CLI returned invalid JSON.") from exc


def jwt_claims(token: str) -> dict:
    parts = token.split(".")
    if len(parts) != 3:
        raise ValueError("Token is not a three-part JWT.")
    part = parts[1]
    padded = part + "=" * (-len(part) % 4)
    decoded = base64.urlsafe_b64decode(padded)
    claims = json.loads(decoded)
    if not isinstance(claims, dict):
        raise ValueError("JWT claims are not an object.")
    return claims


def parse_args():
    parser = argparse.ArgumentParser(description="Read-only Microsoft Graph app-only users connectivity test")
    parser.add_argument("--top", type=int, default=5, help="Number of users to request (1-100, default: 5)")
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    if not 1 <= args.top <= 100:
        return fail("--top must be between 1 and 100.", EXIT_CONFIG)

    try:
        from azure.identity import EnvironmentCredential
        from azure.core.exceptions import ClientAuthenticationError
        import requests
    except ImportError:
        return fail("Install dependencies: python -m pip install -r requirements.txt", EXIT_CONFIG)

    print("=" * 70)
    print("MICROSOFT GRAPH PYTHON CONNECTIVITY TEST — PART 2")
    print("=" * 70)

    try:
        cfg = read_config()
        account = cli_json("account", "show")
        tenant = cfg["tenant"] or account.get("tenantId", "")
        client = cfg["client"]
        vault = cfg["vault"]
        secret_name = cfg["secret_name"]
        if not all((tenant, client, vault, secret_name)):
            return fail("Missing tenant/client/Key Vault settings. Check lab1.env and az login.", EXIT_CONFIG)
        if tenant.lower() != account.get("tenantId", "").lower():
            return fail("AZURE_TENANT_ID does not match the current Azure CLI tenant.", EXIT_CONFIG)
        print("[ OK ] Config found (auth: Key Vault client secret)")

        secret = cli_json("keyvault", "secret", "show", "--vault-name", vault, "--name", secret_name)
        secret_value = secret.get("value", "")
        if not secret_value:
            return fail("Key Vault returned an empty secret.", EXIT_CONFIG)
    except (ValueError, TypeError) as exc:
        return fail(str(exc), EXIT_CONFIG)

    credential = None
    try:
        # EnvironmentCredential is the exact authentication flow specified by the runbook.
        # These values exist only in the Python process; no .env credential is written.
        os.environ["AZURE_TENANT_ID"] = tenant
        os.environ["AZURE_CLIENT_ID"] = client
        os.environ["AZURE_CLIENT_SECRET"] = secret_value
        del secret_value
        credential = EnvironmentCredential()
        access_token = credential.get_token(GRAPH_SCOPE).token
        claims = jwt_claims(access_token)
        token_client = claims.get("appid") or claims.get("azp")
        if claims.get("tid", "").lower() != tenant.lower() or token_client != client:
            return fail("Token tenant/client does not match Part 1 configuration.", EXIT_AUTH)
        if claims.get("aud") not in ("https://graph.microsoft.com", "00000003-0000-0000-c000-000000000000"):
            return fail("Token audience does not target Microsoft Graph.", EXIT_AUTH)
        roles = claims.get("roles") or []
        print(f"[ OK ] Token acquired  tenant={tenant}  app={client}")
        print(f"       roles={roles}")
        if "User.Read.All" not in roles:
            return fail("Missing User.Read.All application role in token; verify Part 1 consent.", EXIT_AUTH)
    except (ClientAuthenticationError, ValueError, TypeError, json.JSONDecodeError) as exc:
        # Auth-library exceptions may contain request details. Avoid echoing tokens/secrets.
        return fail(f"Token acquisition or validation failed ({type(exc).__name__}); verify Part 1 credential and consent.", EXIT_AUTH)
    finally:
        os.environ.pop("AZURE_CLIENT_SECRET", None)
        if credential is not None:
            credential.close()

    try:
        response = requests.get(
            GRAPH_URL,
            headers={"Authorization": f"Bearer {access_token}", "Accept": "application/json"},
            params={"$top": args.top, "$select": "displayName,userPrincipalName"},
            timeout=30,
        )
    except requests.RequestException as exc:
        return fail(f"GET /users transport error ({type(exc).__name__}).", EXIT_GRAPH)
    finally:
        access_token = ""  # Drop the request token reference after use.

    if response.status_code != 200:
        request_id = response.headers.get("request-id", "")
        try:
            body = response.json()
            err = body.get("error", {})
            message = err.get("message", "")
            code = err.get("code", "")
            request_id = request_id or err.get("innerError", {}).get("request-id", "")
        except (ValueError, AttributeError):
            message, code = "Unexpected Graph response", ""
        return fail(f"GET /users -> HTTP {response.status_code}; code={code}; {message[:250]}; request-id={request_id}", EXIT_GRAPH)

    try:
        users = response.json()["value"]
        if not isinstance(users, list):
            raise ValueError("Graph users value is not a list")
    except (ValueError, KeyError, TypeError):
        return fail("Graph returned HTTP 200 but the JSON users payload is invalid.", EXIT_GRAPH)

    print(f"[ OK ] GET /users -> HTTP 200, {len(users)} user(s) returned")
    for user in users:
        name = user.get("displayName") or "(unnamed)"
        upn = user.get("userPrincipalName") or "(no UPN)"
        print(f"       - {name} <{upn}>")
    print("[PASS] Microsoft Graph connectivity verified")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except KeyboardInterrupt:
        sys.exit(fail("Interrupted.", EXIT_CONFIG))
