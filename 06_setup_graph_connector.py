"""Microsoft Graph Access on Azure — Part 1 of 3.

Run from Git Bash UCRT64 or PowerShell: python 06_setup_graph_connector.py
Requires Azure CLI (az), Python 3.10+, and an existing Azure Key Vault.
Configuration is supplied through environment variables; never logs credentials or tokens.
"""

import base64
import json
import os
import shutil
import subprocess
import sys
import urllib.error
import urllib.parse
import urllib.request
from typing import Any


# Load non-secret configuration from lab1.env beside this script.
# Values in the file take precedence over old exported Git Bash variables.
def load_lab_env() -> None:
    env_file = __import__("pathlib").Path(__file__).resolve().with_name("lab1.env")
    if not env_file.is_file():
        return
    allowed = {
        "GRAPH_APP_ID", "GRAPH_APP_NAME", "GRAPH_RESOURCE_GROUP",
        "GRAPH_KV_NAME", "GRAPH_SECRET_NAME", "GRAPH_CREATE_APP",
        "LAB1_TENANT_ID",
    }
    for line_number, line in enumerate(env_file.read_text(encoding="utf-8-sig").splitlines(), 1):
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        if line.startswith("export "):
            line = line[7:].strip()
        if "=" not in line:
            raise ValueError(f"Invalid configuration line {line_number} in lab1.env")
        key, value = line.split("=", 1)
        key, value = key.strip(), value.strip()
        if key not in allowed and key.startswith(("FOUNDRY_", "LAB1_")):
            continue  # Settings for scripts 01-05 and 09
        if key not in allowed:
            raise ValueError(f"Unexpected configuration key {key!r} on line {line_number}")
        if len(value) >= 2 and value[0] == value[-1] and value[0] in ('\"', "'"):
            value = value[1:-1]
        os.environ[key] = value


load_lab_env()

# All deployment-specific values are supplied through environment variables.
# Microsoft Graph's well-known API/permission IDs are protocol constants, not tenant secrets.
APP_NAME = os.environ.get("GRAPH_APP_NAME", "graph-connector")
APP_ID = os.environ.get("GRAPH_APP_ID", "").strip()
RESOURCE_GROUP = os.environ.get("GRAPH_RESOURCE_GROUP", "").strip()
KV_NAME = os.environ.get("GRAPH_KV_NAME", "").strip()
SECRET_NAME = os.environ.get("GRAPH_SECRET_NAME", "graph-connector-client-secret").strip()
ALLOW_CREATE_APP = os.environ.get("GRAPH_CREATE_APP", "false").strip().lower() == "true"
EXPECTED_TENANT_ID = os.environ.get("LAB1_TENANT_ID", "").strip()
GRAPH_API_APP_ID = "00000003-0000-0000-c000-000000000000"
INCORRECT_API_APP_ID = "14d82eec-204b-4c2f-b7e8-296a70dab67e"
USER_READ_ALL_ROLE = "df021288-bdef-4463-88db-98f22de89214"
USER_READ_SCOPE = "e1fe6dd8-ba31-4d61-89e7-88639da4683d"
GRAPH_URL = "https://graph.microsoft.com/v1.0"


class SetupError(Exception):
    """A safely reportable setup failure."""


def section(number: int, description: str) -> None:
    print(f"\n=== {number}. {description} ===", flush=True)


def az(*args: str, allow_failure: bool = False) -> Any:
    """Execute Azure CLI with argument lists: no shell/path conversion or token logging."""
    executable = shutil.which("az")
    if not executable:
        raise SetupError("Azure CLI 'az' is not on PATH. Install it and run az login.")
    try:
        result = subprocess.run(
            [executable, *args, "--output", "json"],
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            check=False,
            timeout=90,
        )
    except (OSError, subprocess.TimeoutExpired) as exc:
        raise SetupError(f"Azure CLI did not complete: {type(exc).__name__}") from exc
    if result.returncode != 0:
        if allow_failure:
            return None
        # Avoid displaying the full error: Azure CLI can occasionally echo arguments.
        raise SetupError(f"Azure CLI command failed: az {' '.join(args[:3])} (exit {result.returncode}). Review your Azure sign-in and permissions.")
    raw = result.stdout.strip()
    if not raw:
        return None
    try:
        return json.loads(raw)
    except json.JSONDecodeError as exc:
        raise SetupError("Azure CLI returned an unexpected response format.") from exc


def graph_directory(*args: str, allow_failure: bool = False) -> Any:
    return az("rest", *args, allow_failure=allow_failure)


def permission_present(entries: list[dict], api_id: str, role_id: str, kind: str) -> bool:
    return any(
        p.get("resourceAppId", "").lower() == api_id.lower()
        and any(r.get("id", "").lower() == role_id.lower() and r.get("type") == kind
                for r in p.get("resourceAccess", []))
        for p in entries
    )


def assigned_role(app_object_id: str, resource_object_id: str) -> bool:
    response = graph_directory(
        "--method", "GET", "--url",
        f"{GRAPH_URL}/servicePrincipals/{app_object_id}/appRoleAssignments",
    )
    return any(
        a.get("appRoleId", "").lower() == USER_READ_ALL_ROLE
        and a.get("resourceId", "").lower() == resource_object_id.lower()
        for a in response.get("value", [])
    )


def https_json(url: str, *, form: dict[str, str] | None = None,
               bearer: str | None = None) -> tuple[int, dict]:
    headers = {"Accept": "application/json"}
    body = None
    if form is not None:
        body = urllib.parse.urlencode(form).encode("utf-8")
        headers["Content-Type"] = "application/x-www-form-urlencoded"
    if bearer is not None:
        headers["Authorization"] = f"Bearer {bearer}"
    request = urllib.request.Request(url, data=body, headers=headers)
    try:
        with urllib.request.urlopen(request, timeout=30) as response:
            status = response.status
            data = response.read()
    except urllib.error.HTTPError as exc:
        status = exc.code
        data = exc.read()
    except (urllib.error.URLError, TimeoutError, OSError) as exc:
        raise SetupError(f"HTTPS connection failed ({type(exc).__name__}). Check DNS, proxy, and certificate trust.") from exc
    try:
        payload = json.loads(data)
    except (ValueError, UnicodeError) as exc:
        raise SetupError(f"HTTP {status}: unexpected non-JSON response.") from exc
    return status, payload


def token_claims(token: str) -> dict:
    try:
        encoded = token.split(".")[1]
        padded = encoded + "=" * (-len(encoded) % 4)
        return json.loads(base64.urlsafe_b64decode(padded))
    except (IndexError, ValueError, UnicodeError) as exc:
        raise SetupError("Access token payload could not be decoded as Base64URL JSON.") from exc


def validate_configuration() -> None:
    missing = [name for name, value in (
        ("GRAPH_RESOURCE_GROUP", RESOURCE_GROUP),
        ("GRAPH_KV_NAME", KV_NAME),
        ("GRAPH_SECRET_NAME", SECRET_NAME),
    ) if not value]
    if not APP_ID and not ALLOW_CREATE_APP:
        missing.append("GRAPH_APP_ID (or explicitly set GRAPH_CREATE_APP=true)")
    if missing:
        raise SetupError("Missing environment configuration: " + ", ".join(missing))
    if not APP_ID and not APP_NAME:
        raise SetupError("GRAPH_APP_NAME is required when creating an application.")


def main() -> None:
    print("=" * 70)
    print("MICROSOFT GRAPH PYTHON CONNECTIVITY TEST — PART 1")
    print("=" * 70)
    validate_configuration()
    section(1, "AZURE SIGN-IN / SUBSCRIPTION")
    account = az("account", "show", allow_failure=True)
    if not account:
        raise SetupError("Not signed in. Run 'az login' in this terminal, then retry.")
    tenant_id, subscription_id = account.get("tenantId"), account.get("id")
    if not tenant_id or not subscription_id:
        raise SetupError("Could not determine tenant or subscription.")
    if EXPECTED_TENANT_ID and tenant_id.lower() != EXPECTED_TENANT_ID.lower():
        raise SetupError(f"Azure CLI is signed in to tenant {tenant_id}, but LAB1_TENANT_ID is "
                         f"{EXPECTED_TENANT_ID}. Run 'az login --tenant {EXPECTED_TENANT_ID}', then retry.")
    identity = az("ad", "signed-in-user", "show")
    user_object_id = identity.get("id")
    if not user_object_id:
        raise SetupError("Signed-in user object ID unavailable.")
    print(f"Subscription: {account.get('name')}\nTenant: {tenant_id}\nSubscriptionId: {subscription_id}")

    section(2, "APPLICATION REGISTRATION")
    app_id = APP_ID
    if app_id:
        app = az("ad", "app", "show", "--id", app_id, allow_failure=True)
        if not app:
            raise SetupError("Existing app registration was not found; check GRAPH_APP_ID / tenant.")
        print(f"Reusing existing app: {app_id}")
    else:
        print("GRAPH_CREATE_APP=true: creating a new application registration...")
        app = az("ad", "app", "create", "--display-name", APP_NAME,
                 "--sign-in-audience", "AzureADMyOrg")
        app_id = app["appId"]
        print(f"Created app: {app_id}")
    app_sp = az("ad", "sp", "show", "--id", app_id, allow_failure=True)
    if not app_sp:
        az("ad", "sp", "create", "--id", app_id)
        app_sp = az("ad", "sp", "show", "--id", app_id)
    graph_sp = az("ad", "sp", "show", "--id", GRAPH_API_APP_ID)
    app_sp_id, graph_sp_id = app_sp["id"], graph_sp["id"]

    section(3, "CONFIGURE MICROSOFT GRAPH API PERMISSIONS")
    permissions = az("ad", "app", "permission", "list", "--id", app_id) or []
    if any(p.get("resourceAppId", "").lower() == INCORRECT_API_APP_ID for p in permissions):
        az("ad", "app", "permission", "delete", "--id", app_id,
           "--api", INCORRECT_API_APP_ID)
        print("Removed incorrect API permission request.")
        permissions = az("ad", "app", "permission", "list", "--id", app_id) or []
    for role_id, kind in ((USER_READ_ALL_ROLE, "Role"), (USER_READ_SCOPE, "Scope")):
        if not permission_present(permissions, GRAPH_API_APP_ID, role_id, kind):
            az("ad", "app", "permission", "add", "--id", app_id,
               "--api", GRAPH_API_APP_ID,
               "--api-permissions", f"{role_id}={kind}")
            permissions = az("ad", "app", "permission", "list", "--id", app_id) or []
    print("Configured User.Read.All (application) and User.Read (delegated request).")

    section(4, "ENSURE GRAPH APPLICATION ROLE IS ACTUALLY ASSIGNED")
    if assigned_role(app_sp_id, graph_sp_id):
        print("User.Read.All already assigned.")
    else:
        print("Attempting administrative consent for Microsoft Graph permissions...")
        az("ad", "app", "permission", "admin-consent", "--id", app_id,
           allow_failure=True)
        if not assigned_role(app_sp_id, graph_sp_id):
            print("Attempting direct User.Read.All application-role assignment...")
            assignment = json.dumps({
                "principalId": app_sp_id,
                "resourceId": graph_sp_id,
                "appRoleId": USER_READ_ALL_ROLE,
            })
            result = graph_directory(
                "--method", "POST",
                "--url", f"{GRAPH_URL}/servicePrincipals/{graph_sp_id}/appRoleAssignedTo",
                "--headers", "Content-Type=application/json",
                "--body", assignment,
                allow_failure=True,
            )
            if result is None and not assigned_role(app_sp_id, graph_sp_id):
                raise SetupError("User.Read.All consent denied; an authorized Entra administrator must grant it.")
    if not assigned_role(app_sp_id, graph_sp_id):
        raise SetupError("User.Read.All application role was not assigned.")
    print("VERIFIED: User.Read.All application role assigned to Microsoft Graph.")

    section(5, "VERIFY KEY VAULT AND VAULT-SCOPED SECRET ACCESS")
    vault = az("keyvault", "show", "--name", KV_NAME, "--resource-group", RESOURCE_GROUP)
    print(json.dumps({"Name": vault["name"], "Uri": vault["properties"]["vaultUri"]}, indent=2))
    scope = (f"/subscriptions/{subscription_id}/resourceGroups/{RESOURCE_GROUP}"
             f"/providers/Microsoft.KeyVault/vaults/{KV_NAME}")
    assignments = az("role", "assignment", "list", "--assignee", user_object_id,
                     "--scope", scope, "--subscription", subscription_id) or []
    if not any(a.get("roleDefinitionName") == "Key Vault Secrets Officer" for a in assignments):
        print("Assigning Key Vault Secrets Officer at vault scope...")
        az("role", "assignment", "create", "--assignee-object-id", user_object_id,
           "--assignee-principal-type", "User", "--role", "Key Vault Secrets Officer",
           "--scope", scope, "--subscription", subscription_id)

    section(6, "GET EXISTING SECRET OR CREATE ONE AND STORE IN KEY VAULT")
    # Enumerating metadata distinguishes a missing secret from a permission failure.
    # This also avoids creating duplicate application credentials on repeat runs.
    secret_list = az("keyvault", "secret", "list", "--vault-name", KV_NAME)
    matching_secrets = [
        item for item in secret_list
        if item.get("id", "").split("/secrets/")[-1].split("/")[0].lower()
        == SECRET_NAME.lower()
    ]
    meta = None
    client_secret = None
    if matching_secrets:
        meta = az("keyvault", "secret", "show", "--vault-name", KV_NAME,
                  "--name", SECRET_NAME, "--query", "{id:id,enabled:attributes.enabled}")
        client_secret = az("keyvault", "secret", "show", "--vault-name", KV_NAME,
                           "--name", SECRET_NAME, "--query", "value")
        if not client_secret:
            raise SetupError("Key Vault returned an empty secret. Refusing credential rotation.")
        print("Reusing existing credential stored in Key Vault.")
    else:
        print("No existing Key Vault secret found. Creating one app credential...")
        created = az("ad", "app", "credential", "reset", "--id", app_id,
                     "--display-name", f"{APP_NAME}-secret", "--years", "1",
                     "--append", "--query", "password")
        if not isinstance(created, str) or not created:
            raise SetupError("Application credential creation returned no secret.")
        client_secret = created
        try:
            az("keyvault", "secret", "set", "--vault-name", KV_NAME,
               "--name", SECRET_NAME, "--value", client_secret)
        except SetupError as exc:
            raise SetupError(
                "Credential was created but could not be stored in Key Vault. "
                "Do not run again until the new credential is recovered or revoked."
            ) from exc
        meta = az("keyvault", "secret", "show", "--vault-name", KV_NAME,
                  "--name", SECRET_NAME, "--query", "{id:id,enabled:attributes.enabled}")
        print("New credential stored in Key Vault.")
    if not meta.get("enabled"):
        raise SetupError("Key Vault secret is disabled.")
    print(json.dumps({"Enabled": bool(meta["enabled"]), "Name": SECRET_NAME,
                      "SecretID": meta["id"]}, indent=2))

    section(7, "REQUEST APP-ONLY TOKEN / TEST MICROSOFT GRAPH")
    status, token_result = https_json(
        f"https://login.microsoftonline.com/{tenant_id}/oauth2/v2.0/token",
        form={"client_id": app_id, "client_secret": client_secret,
              "scope": "https://graph.microsoft.com/.default",
              "grant_type": "client_credentials"},
    )
    if status != 200 or "access_token" not in token_result:
        raise SetupError(f"OAuth token request failed (HTTP {status}): {token_result.get('error', 'Unknown error')}")
    token = token_result["access_token"]
    claims = token_claims(token)
    safe_claims = {key: claims.get(key) for key in ("aud", "appid", "azp", "tid", "roles")}
    print(json.dumps(safe_claims, indent=2))
    if claims.get("aud") != "https://graph.microsoft.com" or "User.Read.All" not in claims.get("roles", []):
        raise SetupError("Token missing correct Microsoft Graph audience or User.Read.All role.")
    url = f"{GRAPH_URL}/users?" + urllib.parse.urlencode({
        "$top": "1", "$select": "displayName,userPrincipalName"
    })
    status, graph_response = https_json(url, bearer=token)
    if status != 200:
        error = graph_response.get("error", {})
        raise SetupError(f"Graph query HTTP {status}: {error.get('code', 'Unknown error')}")
    if not isinstance(graph_response.get("value"), list):
        raise SetupError("Graph response did not contain a user array.")
    print("HTTP 200; Microsoft Graph users query succeeded.")

    section(8, "HANDOFF (PART 2 / 3)")
    print(f"AZURE_TENANT_ID={tenant_id}")
    print(f"AZURE_CLIENT_ID={app_id}")
    print(f"Credential location: Azure Key Vault {KV_NAME} / {SECRET_NAME}")
    print("Application permission: Microsoft Graph User.Read.All")
    print("Optional delegated permission requested: User.Read (not needed for app-only verification)")
    print("SUCCESS: Part 1 completed. Tokens and credentials are not written to disk.")


if __name__ == "__main__":
    try:
        main()
    except (SetupError, KeyError, TypeError) as error:
        print(f"\nERROR: {error}", file=sys.stderr)
        sys.exit(1)
