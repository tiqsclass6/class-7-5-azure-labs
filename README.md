# **Azure Lab 1 — PowerShell Connectivity and Entra Identity**

![PowerShell](https://img.shields.io/badge/PowerShell-7.6.5-5391FE?style=for-the-badge&logo=powershell&logoColor=white)
![Azure](https://img.shields.io/badge/Microsoft%20Azure-Az%20Module-0078D4?style=for-the-badge&logo=microsoftazure&logoColor=white)
![Entra](https://img.shields.io/badge/Microsoft%20Entra-Graph%202.39.0-0078D4?style=for-the-badge&logo=microsoft&logoColor=white)
![West US](https://img.shields.io/badge/Region-westus-5C2D91?style=for-the-badge)
![Status](https://img.shields.io/badge/Lab%20Status-PASS-green?style=for-the-badge)

Workstation-readiness plus Microsoft Entra identity administration, both from **local PowerShell 7**. Cloud Shell does not satisfy this lab.

There are two parts:

| **Part** | **What it proves**                                                                                                                                             | **Instruction source**                                                                                    |
| :------- | :------------------------------------------------------------------------------------------------------------------------------------------------------------- | :-------------------------------------------------------------------------------------------------------- |
| **A**    | Local `pwsh` can authenticate to Azure, select a subscription, and query resource groups                                                                       | [**INSTRUCTIONS.md**](INSTRUCTIONS.md) and [**docs/01-connectivity-lab.md**](docs/01-connectivity-lab.md) |
| **B**    | Graph PowerShell can create **Chewbacca**, a role-assignable **GCP_Admins** group, assign **Global Administrator** to the group, and add Chewbacca as a member | [**docs/02-identity-lab.md**](docs/02-identity-lab.md)                                                    |

Chewbacca does **not** receive Global Administrator directly. The group holds the role. Chewbacca inherits it through membership.

---

## **Table of Contents**

1. [**What This Lab Is**](#what-this-lab-is)
2. [**Project Structure**](#project-structure)
3. [**Prerequisites**](#prerequisites)
4. [**Evidence**](#evidence)
5. [**How To Run It**](#how-to-run-it)
6. [**Success Criteria**](#success-criteria)
7. [**Redaction**](#redaction)
8. [**Teardown**](#teardown)
9. [**Author**](#author)

---

## **What This Lab Is**

Part A is a **technical readiness** check. It answers:

> Can this computer run PowerShell locally, load `Az`, sign in, pick the right subscription, and query Azure?

Part B is an **identity administration** exercise. It answers:

> Can this session use Microsoft Graph to create a user, a role-assignable security group, a directory-wide role assignment, and a membership, then prove each state independently?

The two parts use different modules and different contexts:

```text
Az PowerShell          Microsoft Graph PowerShell
Connect-AzAccount      Connect-MgGraph
subscription/RG        users/groups/directory roles
```

Signing in with `Connect-AzAccount` does not automatically give Graph the identity-management scopes this lab needs.

---

## **Project Structure**

```text
azure/lab1/
├── docs/
│   ├── 01-connectivity-lab.md        Gate 1 source: Azure PowerShell connectivity
│   ├── 02-identity-lab.md            Gate 2 source: Chewbacca / GCP_Admins
│   └── REDACTION.md                  What to cover in public screenshots
├── evidence/                         Text transcripts of those screenshots
│   ├── 01-az-connectivity-test.md
│   ├── 02-az-connect-subscription.md
│   ├── 03-az-context-resource-group.md
│   └── 04-entra-final-verification.md
├── images/                           Flattened redacted PNGs
│   ├── 01-az-connectivity-test.png
│   ├── 02-az-connect-subscription.png
│   ├── 03-az-context-resource-group.png
│   ├── 04-entra-final-verification.png
│   └── README.md
├── scripts/
│   ├── Cleanup-IdentityLab.ps1       Remove privileged objects (`-TenantDomain` in a fresh session)
│   ├── Connect-AzLab.ps1             Connect, list, set subscription, query RGs
│   ├── Connect-LabGraph.ps1          Connect-MgGraph with required scopes
│   ├── Invoke-IdentityLab.ps1        Create user, group, role, membership
│   ├── README.md                     
│   ├── Test-AzConnectivity.ps1       Part A final connectivity test
│   └── Verify-IdentityLab.ps1        Asserts four states; throws on FAIL
├── .gitignore
├── ARCHITECTURE.md                   Contexts, privilege path, resource map
├── DISCUSSION.md                     Identity-lab discussion answers
├── INSTRUCTIONS.md                   Converted student packet (Part A)
├── README.md                         This file
└── RUNBOOK.md                        Execute, verify, troubleshoot, tear down

```

---

## **Prerequisites**

- Windows, macOS, or Linux workstation with a **local** PowerShell install
- **PowerShell 7** (`pwsh`) — live run used `7.6.5`
- If scripts are blocked: `Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass`
- PowerShell Gallery access to install `Az` and `Microsoft.Graph` if they are missing
- Classroom Microsoft Entra tenant and Azure subscription
- Permission to create users, role-assignable groups, and directory role assignments

Use `pwsh`, not Windows PowerShell 5.1. Windows PowerShell 5.1 and PowerShell 7 have different module search paths and compatibility behavior. A module available in one environment is not guaranteed to be available in the other.

---

## **Evidence**

### **Part A — Azure connectivity**

![Azure PowerShell connectivity test](images/01-az-connectivity-test.png)

![Connect-AzAccount, subscription selection, and context](images/02-az-connect-subscription.png)

![Azure context and resource group query](images/03-az-context-resource-group.png)

| **Check**                   | **Result** |
| --------------------------- | ---------- |
| **PowerShell**              | 7.6.5      |
| **Environment**             | AzureCloud |
| **Resource group location** | westus     |
| **Provisioning state**      | Succeeded  |
| **`Get-AzResourceGroup`**   | Succeeded  |

### **Part B — Entra identity**

![Final Entra verification: user, group, membership, Global Administrator](images/04-entra-final-verification.png)

| **Check**                   | **Result**            |
| --------------------------- | --------------------- |
| **User**                    | Chewbacca             |
| **Group**                   | GCP_Admins            |
| **`IsAssignableToRole`**    | True                  |
| **Membership**              | Chewbacca is a member |
| **Directory scope**         | `/`                   |
| **Role**                    | Global Administrator  |

Text versions of the same screenshots are in [**evidence/**](evidence/).

---

## **How To Run It**

Day-to-day commands live in [**RUNBOOK.md**](RUNBOOK.md). Short path:

```powershell
pwsh

# Part A
.\scripts\Connect-AzLab.ps1 -SubscriptionId "<your-subscription-id>"
.\scripts\Test-AzConnectivity.ps1

# Part B
.\scripts\Connect-LabGraph.ps1
.\scripts\Invoke-IdentityLab.ps1 -TenantDomain "YOURTENANT.onmicrosoft.com"
.\scripts\Verify-IdentityLab.ps1 -TenantDomain "YOURTENANT.onmicrosoft.com"
```

Replace `YOURTENANT` with your real Entra domain. The Chewbacca password must **not** contain the username `chewbacca`. Interactive MFA / browser sign-in happens in your own terminal.

Final live run **08-22-2026**: Part A pass, Graph connect pass, new Chewbacca and `GCP_Admins` created, Global Administrator at `/`, `FINAL VERIFICATION: PASS`. Cleanup was proven on an earlier run the same day. Details: [**RUNBOOK.md**](RUNBOOK.md#6-verified-live-run-08-22-2026).

---

## **Success criteria**

Part A:

- [x] Local PowerShell 7 runs
- [x] `Az.Accounts` and `Az.Resources` are available in that same edition
- [x] `Connect-AzAccount` succeeds
- [x] Context shows account, tenant, subscription, and `AzureCloud`
- [x] `Get-AzResourceGroup` returns without an auth error

Part B:

- [x] `Connect-MgGraph` with `User.ReadWrite.All`, `Group.ReadWrite.All`, `RoleManagement.ReadWrite.Directory`
- [x] Chewbacca exists
- [x] `GCP_Admins` exists and `IsAssignableToRole` is `True`
- [x] `GCP_Admins` has Global Administrator at `/`
- [x] Chewbacca is a member of `GCP_Admins`
- [x] Each state can be re-read from Entra, not just inferred from a lack of errors

---

## **Redaction**

Public screenshots cover subscription IDs, tenant IDs, UPNs, tenant domains, and tenant-specific object IDs. They leave PowerShell version, `AzureCloud`, `westus`, `Succeeded`, `Chewbacca`, `GCP_Admins`, `True`, `/`, and `Global Administrator` visible.

Details: [**docs/REDACTION.md**](docs/REDACTION.md).

---

## **Teardown**

`GCP_Admins` holds Global Administrator. After evidence is collected:

```powershell
.\scripts\Connect-LabGraph.ps1
.\scripts\Cleanup-IdentityLab.ps1 -TenantDomain "YOURTENANT.onmicrosoft.com" -WhatIf
.\scripts\Cleanup-IdentityLab.ps1 -TenantDomain "YOURTENANT.onmicrosoft.com"
```

Cleanup prompts once per object. An earlier 08-22-2026 run confirmed removal of the role assignment, group, and user. After this final create-path verification, run cleanup again so `GCP_Admins` does not keep Global Administrator.

---

## **Author**

| **Role**            | **Name**                                  |
| ------------------- | ----------------------------------------- |
| **Author**          | T.I.Q.S.                                  |
| **Group Leader**    | John Sweeney                              |
| **Group Name**      | JerMutants - Brotherhood of the Wolfpack  |
| **Cloud Platform**  | Azure                                     |
| **Lab**             | Lab 1                                     |
| **Project**         | Azure Identity Lab                        |
| **Version**         | 1.2                                       |
| **Last Updated**    | August 22, 2026                           |
