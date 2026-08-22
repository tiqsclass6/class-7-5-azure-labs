# **Lab 1 Runbook**

Day-to-day guide: install, connect, create the identity objects, capture evidence, and tear down.

For the privilege model, read [**ARCHITECTURE.md**](ARCHITECTURE.md). For the original student packet, read [**INSTRUCTIONS.md**](INSTRUCTIONS.md).

---

## **0. Before you start**

- [ ] You are on the computer you will use for class (not Cloud Shell)
- [ ] `pwsh` starts PowerShell 7
- [ ] You can complete an interactive Microsoft sign-in
- [ ] You know the classroom tenant domain (not the `YOURTENANT` placeholder)
- [ ] You know which Azure subscription this lab should use
- [ ] Optional Part A: Python 3.9+ if you will run `python/azure_connectivity_test.py`

If local scripts are blocked:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
```

Check the shell **before** installing or testing modules:

```powershell
$PSVersionTable.PSVersion
$PSVersionTable.PSEdition
(Get-Process -Id $PID).Path
```

This completed run used:

```text
PowerShell 7.6.5
Edition: Core
Executable: pwsh (not Windows PowerShell 5.1)
```

Windows PowerShell 5.1 and PowerShell 7 have different module search paths and compatibility behavior. A module available in one environment is not guaranteed to be available in the other. If `Get-AzContext` is missing in `powershell.exe` after you already installed `Az`, you are usually in the wrong edition. Switch to `pwsh` instead of reinstalling.

---

## **1. Part A — Azure PowerShell connectivity**

### **1.1 Confirm or install Az**

```powershell
Get-Module -ListAvailable Az.Accounts
Get-Module -ListAvailable Az.Resources
```

`Get-AzContext` comes from `Az.Accounts`. `Get-AzResourceGroup` comes from `Az.Resources`. Both must be present in **this** PowerShell edition.

If either is missing:

```powershell
Install-Module -Name Az -Repository PSGallery -Scope CurrentUser -Force
```

Trust PSGallery / install the NuGet provider if prompted.

### **1.2 Sign in, select subscription, query resources**

```powershell
.\scripts\Connect-AzLab.ps1 -SubscriptionId "<your-subscription-id>"
```

Or type the sequence:

```powershell
Connect-AzAccount

Get-AzContext

Get-AzSubscription

Set-AzContext -Subscription "<your-subscription-id>"

Get-AzContext

Get-AzResourceGroup
```

Device login if the browser window does not appear:

```powershell
Connect-AzAccount -UseDeviceAuthentication
```

### **1.3 Final connectivity test**

```powershell
.\scripts\Test-AzConnectivity.ps1
```

Pass when the output shows:

| **Field**                                  | **Expected**                                                                    |
| ------------------------------------------ | ------------------------------------------------------------------------------- |
| **PowerShell version**                     | 7.x                                                                             |
| **Environment**                            | AzureCloud                                                                      |
| **Resource group query**                   | Completes without `Get-AzContext` / `Get-AzResourceGroup` not-recognized errors |
| **ProvisioningState (if a group exists)**  | Succeeded                                                                       |

This run: PowerShell **7.6.5**, environment **AzureCloud**, resource group in **westus**, state **Succeeded**.

![Azure connectivity test](images/01-az-connectivity-test.png)

Do **not** put the subscription ID into files that will be committed. Pass it at the prompt, then redact it in screenshots — including the command line itself.

### **1.4 Optional Python ARM check**

Same control plane as `Connect-AzAccount` / `Get-AzResourceGroup`. This does **not** replace Graph Part B.

Install:

```bash
pip install pip --upgrade
python -m pip install azure-identity azure-mgmt-resource azure-mgmt-resource-subscriptions
```

From the repository root:

```bash
python python/azure_connectivity_test.py
```

A browser window should open. If more than one subscription is listed, pick it by number.

Pass when the output shows:

| **Gate**   | **Expected**                                                                                                   |
| ---------- | -------------------------------------------------------------------------------------------------------------- |
| **1**      | Python 3.9+                                                                                                    |
| **2**      | Azure SDK imports succeed                                                                                      |
| **3**      | Interactive browser auth to ARM                                                                                |
| **4**      | At least one subscription listed                                                                               |
| **5**      | One subscription selected                                                                                      |
| **6**      | Resource-group list succeeds (zero groups is still a pass)                                                     |
| **Report** | `=== TEST COMPLETE ===` with `PASS` on Python, SDK, authentication, subscription query, and ARM resource query |

This run: Python **3.14.7**, one Enabled subscription auto-selected, ARM listed one resource group in **westus**, `=== TEST COMPLETE ===`. Subscription IDs, tenant IDs, and subscription display names from that session are **not** recorded here.

![Azure Python connectivity test](images/05-python-connectivity-test.png)

The script prints **subscription ID** and **tenant ID**. Cover those in screenshots. Details: [**python/README.md**](python/README.md).

---

## **2. Part B — Microsoft Graph identity lab**

Stay in the same `pwsh` session if you still have `$Chewbacca` / `$GCPAdmins`. If the session was closed, the verify and cleanup scripts can look the objects up by display name / UPN.

### **2.1 Confirm Microsoft Graph**

```powershell
Get-Module Microsoft.Graph* -ListAvailable
```

This run already had **Microsoft.Graph 2.39.0**. Install only if missing:

```powershell
Install-Module Microsoft.Graph -Scope CurrentUser
```

### **2.2 Connect with the required scopes**

```powershell
.\scripts\Connect-LabGraph.ps1
```

On Windows, the WAM / embedded browser window can hide behind other windows. Bring it forward if the prompt appears to hang.

Then confirm scopes:

```powershell
(Get-MgContext).Scopes
```

Required:

```text
User.ReadWrite.All
Group.ReadWrite.All
RoleManagement.ReadWrite.Directory
```

`Connect-AzAccount` and `Connect-MgGraph` are separate contexts. Az talks to Azure Resource Manager. Graph talks to Microsoft Entra ID.

### **2.3 Create the lab objects**

```powershell
.\scripts\Invoke-IdentityLab.ps1 -TenantDomain "YOURTENANT.onmicrosoft.com"
```

Replace `YOURTENANT` with your real Entra domain. Do not pass the placeholder string.

The script will prompt for a temporary Chewbacca password. The prompt text is **not** the password. Entra rejects passwords that contain the username (`chewbacca`). Never paste the password into chat, screenshots, or git.

### **2.4 Final verification**

```powershell
.\scripts\Verify-IdentityLab.ps1 -TenantDomain "YOURTENANT.onmicrosoft.com"
```

Use `Format-Table | Out-Host` per section. Printing user, group, membership, and role-assignment objects back-to-back lets PowerShell format them as one table. The role section then looks empty even though Gate 10 already passed.

Expected four sections, then an explicit pass/fail:

```text
USER               Chewbacca
GROUP              GCP_Admins    IsAssignableToRole = True
GROUP MEMBERSHIP   Chewbacca object is present
ROLE ASSIGNMENTS   /    Global Administrator
FINAL VERIFICATION: PASS
```

If membership, `IsAssignableToRole`, or Global Administrator is missing, the script throws `FINAL VERIFICATION: FAIL` instead of printing success.

![Final verification](images/04-entra-final-verification.png)

---

## **3. Evidence capture**

Screenshot verification output, cover the fields in [**REDACTION.md**](docs/REDACTION.md), and export a flattened PNG. Keep a redacted transcript in `evidence/`.

---

## **4. Troubleshooting**

| **Symptom**                                            | **Likely cause**                                         | **Fix**                                                                                      |
| ------------------------------------------------------ | -------------------------------------------------------- | -------------------------------------------------------------------------------------------- |
| **Scripts blocked / execution policy**                 | Copied scripts treated as remote, or LocalMachine policy | `Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass` in this `pwsh` session          |
| **`Get-AzContext` is not recognized**                  | Wrong PowerShell edition, or Az missing here             | Run `pwsh`. Check `Az.Accounts` and `Az.Resources`                                           |
| **`Get-AzResourceGroup` is not recognized**            | `Az.Accounts` present, `Az.Resources` missing            | `Install-Module Az -Scope CurrentUser` in this same `pwsh`                                   |
| **Browser login never appears**                        | WAM window behind the terminal                           | Alt-Tab, or `Connect-AzAccount -UseDeviceAuthentication`                                     |
| **Python: `FAIL: Python 3.9 or newer is required`**    | Interpreter older than 3.9                               | Install Python 3.9+ and rerun with that `python`                                             |
| **Python: required Azure modules are not installed**   | SDK packages missing from this interpreter               | `python -m pip install azure-identity azure-mgmt-resource azure-mgmt-resource-subscriptions` |
| **Python: Azure authentication failed**                | Browser prompt missed or blocked                         | Complete the browser sign-in; retry from the same terminal                                   |
| **`New-MgUser` 400: Password cannot contain username** | Temporary password includes `chewbacca`                  | Pick a password that does not contain the username                                           |
| **`UserId` empty string after create**                 | `New-MgUser` failed; script used to continue anyway      | Fix the password/domain and rerun `Invoke-IdentityLab.ps1`                                   |
| **Chewbacca UPN is `chewbacca@YOURTENANT...`**         | Placeholder domain passed literally                      | Use your real `*.onmicrosoft.com` domain                                                     |
| **Role assignment section blank**                      | Formatting collision, not a missing assignment           | Re-run `Verify-IdentityLab.ps1`                                                              |
| **`GCP_Admins` still privileged after the lab**        | Cleanup not run                                          | `Cleanup-IdentityLab.ps1 -TenantDomain "..."` (confirm each prompt)                          |

---

## **5. Teardown**

Because `GCP_Admins` is Global Administrator, remove the objects when you are done. Cleanup uses `ConfirmImpact = 'High'` and will prompt once per object.

```powershell
.\scripts\Connect-LabGraph.ps1
.\scripts\Cleanup-IdentityLab.ps1 -TenantDomain "YOURTENANT.onmicrosoft.com" -WhatIf
.\scripts\Cleanup-IdentityLab.ps1 -TenantDomain "YOURTENANT.onmicrosoft.com"
```

Order: role assignment → group → user. Existing Azure resource groups are left alone.

---

## **6. Verified live run (08-22-2026)**

End-to-end from `pwsh` 7.6.5 in this repo, plus a same-day Python ARM check. Tenant IDs, subscription IDs, UPNs, object IDs, and subscription display names from those sessions are **not** recorded here.

This is the **clean create path** (new user, new group, new role assignment). An earlier run the same day hit the placeholder-domain and “password contains username” errors; those stay in [troubleshooting](#4-troubleshooting). That earlier run also proved cleanup.

| **Step**                       | **Command / check**                                    | **Result**                                                                                                                       |
| ------------------------------ | -------------------                                    | -------------------------------------------------------------------------------------------------------------------------------- |
| **Shell**                      | `pwsh` 7.6.5                                           | Pass                                                                                                                             |
| **Part A connect**             | `Connect-AzLab.ps1 -SubscriptionId "..."`              | Pass — `AzureCloud`, one Enabled subscription                                                                                    |
| **Part A test**                | `Test-AzConnectivity.ps1`                              | Pass — resource group `westus` / `Succeeded`                                                                                     |
| **Part A Python**              | `python python/azure_connectivity_test.py`             | Pass — Python 3.14.7, six gates, one Enabled subscription auto-selected, one resource group in `westus`, `=== TEST COMPLETE ===` |
| **Graph connect**              | `Connect-LabGraph.ps1`                                 | Pass — `User.ReadWrite.All`, `Group.ReadWrite.All`, `RoleManagement.ReadWrite.Directory`                                         |
| **Invoke**                     | `Invoke-IdentityLab.ps1 -TenantDomain "<real-domain>"` | Pass — created Chewbacca; created role-assignable `GCP_Admins`; assigned Global Administrator at `/`; added membership           |
| **Verify**                     | `Verify-IdentityLab.ps1`                               | Pass — `FINAL VERIFICATION: PASS`                                                                                                |
| **Cleanup (earlier same day)** | `Cleanup-IdentityLab.ps1` (Yes on each confirm)        | Pass — role assignment, group, and user removed                                                                                  |
