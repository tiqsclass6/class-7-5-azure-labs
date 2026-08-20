# Lab 1 Runbook

Day-to-day guide: install, connect, create the identity objects, capture evidence, and tear down.

For the privilege model, read [ARCHITECTURE.md](ARCHITECTURE.md). For the original student packet, read [INSTRUCTIONS.md](INSTRUCTIONS.md).

---

## 0. Before you start

- [ ] You are on the computer you will use for class (not Cloud Shell)
- [ ] `pwsh` starts PowerShell 7
- [ ] You can complete an interactive Microsoft sign-in
- [ ] You know the classroom tenant domain (`YOURTENANT.onmicrosoft.com`)
- [ ] You know which Azure subscription this lab should use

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

## 1. Part A — Azure PowerShell connectivity

### 1.1 Confirm or install Az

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

### 1.2 Sign in, select subscription, query resources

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

### 1.3 Final connectivity test

```powershell
.\scripts\Test-AzConnectivity.ps1
```

Pass when the output shows:

| Field | Expected |
| ------- | ---------- |
| PowerShell version | 7.x |
| Environment | AzureCloud |
| Resource group query | Completes without `Get-AzContext` / `Get-AzResourceGroup` not-recognized errors |
| ProvisioningState (if a group exists) | Succeeded |

This run: PowerShell **7.6.5**, environment **AzureCloud**, resource group in **westus**, state **Succeeded**.

Screenshot: [images/01-az-connectivity-test.png](images/01-az-connectivity-test.png)

Do **not** put the subscription ID into files that will be committed. Pass it at the prompt, then redact it in screenshots — including the command line itself.

---

## 2. Part B — Microsoft Graph identity lab

Stay in the same `pwsh` session if you still have `$Chewbacca` / `$GCPAdmins`. If the session was closed, the verify and cleanup scripts can look the objects up by display name / UPN.

### 2.1 Confirm Microsoft Graph

```powershell
Get-Module Microsoft.Graph* -ListAvailable
```

This run already had **Microsoft.Graph 2.39.0**. Install only if missing:

```powershell
Install-Module Microsoft.Graph -Scope CurrentUser
```

### 2.2 Connect with the required scopes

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

### 2.3 Create the lab objects

```powershell
.\scripts\Invoke-IdentityLab.ps1 -TenantDomain "YOURTENANT.onmicrosoft.com"
```

The script will prompt for a temporary Chewbacca password. The prompt text is **not** the password. Type the secret after the prompt; `-MaskInput` hides it.

If a previous attempt stored the password in the prompt string, rotate Chewbacca's password before continuing:

```powershell
$NewPassword = Read-Host "Enter a new temporary password for Chewbacca" -MaskInput
Update-MgUser -UserId $Chewbacca.Id -PasswordProfile @{
    forceChangePasswordNextSignIn = $true
    password = $NewPassword
}
```

Never paste the temporary password into chat, screenshots, or git.

### 2.4 Final verification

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

Screenshot: [images/04-entra-final-verification.png](images/04-entra-final-verification.png)

---

## 3. Evidence capture

1. Run the verification command.
2. Screenshot the terminal.
3. Cover the fields in [docs/REDACTION.md](docs/REDACTION.md).
4. Export a **flattened PNG**. Do not leave editable overlay rectangles.
5. Drop the PNG in `images/` and keep a redacted transcript in `evidence/`.

---

## 4. Troubleshooting

| Symptom | Likely cause | Fix |
| --------- | -------------- | ----- |
| `Get-AzContext` is not recognized | Wrong PowerShell edition, or Az not installed in this edition | Run `pwsh`. Re-check `Get-Module -ListAvailable Az.Accounts` and `Az.Resources` |
| `Get-AzResourceGroup` is not recognized | `Az.Accounts` is present but `Az.Resources` is not | `Install-Module Az -Scope CurrentUser` (or `Az.Resources`) in this same `pwsh` session |
| Module installed but still missing | Installed under CurrentUser in one edition / AllUsers in another | Inspect `$env:PSModulePath` in **this** shell |
| Browser login never appears | WAM window is behind the terminal | Alt-Tab to the Microsoft sign-in window, or `-UseDeviceAuthentication` |
| `New-MgUser` / `New-MgGroup` access denied | Graph session missing scopes, or account cannot manage directory objects | Re-run `Connect-LabGraph.ps1` and consent the three scopes |
| `isAssignableToRole` cannot be set later | Property is set at **create** time | Delete the group and recreate it with `isAssignableToRole = $true` |
| Role assignment section blank in final output | Formatting collision, not a missing assignment | Re-run `Verify-IdentityLab.ps1` |
| Every wave / later lab looks over-privileged | `GCP_Admins` still has Global Administrator | Run cleanup when evidence is collected |

If a gate fails, record: gate number, command, error text, OS, and whether this is your own computer. Do not stop at “it doesn’t work.”

---

## 5. Teardown

Because `GCP_Admins` is Global Administrator, remove the objects when you are done:

```powershell
.\scripts\Connect-LabGraph.ps1
.\scripts\Cleanup-IdentityLab.ps1 -TenantDomain "YOURTENANT.onmicrosoft.com"
```

Order: role assignment → group → user.

Part A created no extra Azure resources. Existing resource groups in the subscription are left alone.

---

## 6. Verified run (2026-08-19)

| Gate | Result |
| ------ | -------- |
| Local PowerShell 7.6.5 | Pass |
| Az module in `pwsh` | Pass (was missing in Windows PowerShell 5.1) |
| `Connect-AzAccount` + subscription select | Pass |
| `Get-AzResourceGroup` (`westus` / Succeeded) | Pass |
| Microsoft.Graph 2.39.0 | Pass (already installed) |
| `Connect-MgGraph` with required scopes | Pass |
| Chewbacca created and re-read | Pass |
| `GCP_Admins` role-assignable | Pass |
| Global Administrator assigned to group at `/` | Pass |
| Chewbacca member of `GCP_Admins` | Pass |
| Four-section final verification | Pass |
