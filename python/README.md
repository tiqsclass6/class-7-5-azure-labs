# **Python**

Part A connectivity check using the Azure SDK for Python. It proves the same ARM path as `Connect-AzAccount` / `Get-AzResourceGroup`. It does **not** create Chewbacca, groups, or directory roles.

PowerShell equivalent:

```text
Connect-AzAccount
Get-AzContext
Get-AzSubscription
Set-AzContext
Get-AzResourceGroup
```

---

## **File**

| **File**                     | **Role**                                                                                          |
| --------                     | --------                                                                                          |
| `azure_connectivity_test.py` | Gates 1–6: Python, SDK import, browser auth, list subscriptions, select one, list resource groups |

---

## **Prerequisites**

- Python **3.9+**
- Packages:

```text
python -m pip install azure-identity azure-mgmt-resource azure-mgmt-resource-subscriptions
```

---

## **Run**

From the repository root (`azure/lab1`):

```powershell
python python/azure_connectivity_test.py
```

A browser window should open. Sign in with the classroom Azure account.

If more than one subscription is visible, pick it by number. If there is only one, the script selects it automatically.

---

## **Gates**

| **Gate** | **Check**                | **Pass**                                              |
| -------- | ------------------------ | ----------------------------------------------------- |
| **1**    | Python version           | 3.9 or newer                                          |
| **2**    | Azure SDK imports        | `azure.identity`, `azure.mgmt.resource`               |
| **3**    | Interactive browser auth | ARM token for `https://management.azure.com/.default` |
| **4**    | List subscriptions       | At least one subscription                             |
| **5**    | Select subscription      | One subscription chosen                               |
| **6**    | List resource groups     | ARM responds (zero groups is still a pass)            |

A successful run ends with `=== TEST COMPLETE ===` and `PASS` on Python, SDK, authentication, subscription query, and ARM resource query.

Live run **08-22-2026**: Python **3.14.7**, six gates pass, one Enabled subscription auto-selected, one resource group in **westus**, `=== TEST COMPLETE ===`. Subscription IDs, tenant IDs, and subscription display names from that session are **not** recorded here.

![Azure Python connectivity test](../images/05-python-connectivity-test.png)

---

## **Redaction**

The script prints **subscription ID** and **tenant ID**. Cover those in any screenshot, along with an organization-specific subscription display name. See [**docs/REDACTION.md**](../docs/REDACTION.md).

---

## **Related**

| **Doc**                                                           | **Why**                                              |
| ----------------------------------------------------------------- | ---------------------------------------------------- |
| [**docs/01-connectivity-lab.md**](../docs/01-connectivity-lab.md) | PowerShell Part A walkthrough                        |
| [**RUNBOOK.md**](../RUNBOOK.md)                                   | Day-to-day commands, including section 1.4           |
| [**ARCHITECTURE.md**](../ARCHITECTURE.md)                         | ARM vs Graph planes                                  |
| [**scripts/README.md**](../scripts/README.md)                     | Az / Graph scripts this Python file does not replace |
