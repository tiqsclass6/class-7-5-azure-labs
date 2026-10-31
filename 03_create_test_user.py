import getpass
import requests

from graph_auth import graph_headers
from lab1_env import setting, test_user


GRAPH_URL = "https://graph.microsoft.com/v1.0"

USER_NAME, DOMAIN, UPN = test_user()

DISPLAY_NAME = setting("LAB1_TEST_USER_DISPLAY_NAME")


print("=" * 70)
print("CREATE MICROSOFT ENTRA TEST USER")
print("=" * 70)

print()
print(f"User Principal Name: {UPN}")


password = getpass.getpass(
    "\nEnter temporary password: "
)


user_data = {

    "accountEnabled": True,

    "displayName":
        DISPLAY_NAME,

    "mailNickname":
        USER_NAME,

    "userPrincipalName":
        UPN,

    "passwordProfile": {

        "forceChangePasswordNextSignIn":
            True,

        "password":
            password,
    },
}


response = requests.post(
    f"{GRAPH_URL}/users",
    headers=graph_headers(),
    json=user_data,
    timeout=30,
)


if response.status_code == 201:

    user = response.json()

    print()
    print("USER CREATION: PASS")
    print()
    print(
        "Display Name:",
        user["displayName"]
    )

    print(
        "UPN:",
        user["userPrincipalName"]
    )

    print(
        "Object ID:",
        user["id"]
    )


else:

    print()
    print("USER CREATION: FAIL")
    print()
    print(
        "HTTP Status:",
        response.status_code
    )

    print(
        response.text
    )