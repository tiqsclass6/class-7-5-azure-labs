from azure.identity import DeviceCodeCredential

from lab1_env import setting

GRAPH_SCOPE = "https://graph.microsoft.com/.default"


def get_graph_token():
    # Delegated (device code) sign-in as the user running the lab.
    # Deliberately not AZURE_CLIENT_ID: that name points at graph-connector
    # inside sessions started by 08_setup_claude_azure_mcp.py --launch.
    credential = DeviceCodeCredential(
        tenant_id=setting("LAB1_TENANT_ID"),
        client_id=setting("LAB1_DELEGATED_CLIENT_ID"),
    )

    token = credential.get_token(GRAPH_SCOPE)

    return token.token


def graph_headers():
    token = get_graph_token()

    return {
        "Authorization": f"Bearer {token}",
        "Content-Type": "application/json",
    }
