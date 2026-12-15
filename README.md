# **Azure Lab 1 — PowerShell Connectivity and Entra Identity**

![PowerShell](https://img.shields.io/badge/PowerShell-7.6.5-5391FE?style=for-the-badge&logo=powershell&logoColor=white)
![Python](https://img.shields.io/badge/Python-3.9%2B-3776AB?style=for-the-badge&logo=python&logoColor=white)
![Azure](https://img.shields.io/badge/Microsoft%20Azure-Az%20%7C%20Python%20SDK-0078D4?style=for-the-badge&logo=microsoftazure&logoColor=white)
![Entra](https://img.shields.io/badge/Microsoft%20Entra-Graph%202.39.0-0078D4?style=for-the-badge&logo=microsoft&logoColor=white)
![West US](https://img.shields.io/badge/Region-westus-5C2D91?style=for-the-badge)
![Status](https://img.shields.io/badge/Lab%20Status-PASS-green?style=for-the-badge)

Workstation-readiness plus Microsoft Entra identity administration from a **local** computer. Cloud Shell does not satisfy this lab. Part A can be proven with **PowerShell 7** (`Az`) or the **Azure SDK for Python**. Part B is Graph PowerShell only.

There are two parts:

| **Part** | **What it proves**                                                                                                                                             | **Instruction source**                                                                                                                           |
| :------- | :------------------------------------------------------------------------------------------------------------------------------------------------------------- | :----------------------------------------------------------------------------------------------------------------------------------------------- |
| **A**    | Local workstation can authenticate to Azure, select a subscription, and query resource groups (`Az` or Python SDK)                                             | [**INSTRUCTIONS.md**](INSTRUCTIONS.md), [**docs/01-connectivity-lab.md**](docs/01-connectivity-lab.md), [**python/README.md**](python/README.md) |
| **B**    | Graph PowerShell can create **Chewbacca**, a role-assignable **GCP_Admins** group, assign **Global Administrator** to the group, and add Chewbacca as a member | [**docs/02-identity-lab.md**](docs/02-identity-lab.md)                                                                                           |

Chewbacca does **not** receive Global Administrator directly. The group holds the role. Chewbacca inherits it through membership.

**Recruiters, hiring managers, and business leaders:** start with [**RECRUITER.md**](RECRUITER.md).

---

## **Labs in This Repository**

Each lab is on its own branch, with its own README. The branches do not share history, so do not merge them. This page is for `lab-1`.

| **Branch**                                                                                                                         | **Lab**                                                                                                                      |
|:-----------------------------------------------------------------------------------------------------------------------------------|:-----------------------------------------------------------------------------------------------------------------------------|
| [**`lab-1`**](https://github.com/tiqsclass6/class-7-5-azure-labs/tree/lab-1)                                                       | PowerShell and Python connectivity to Azure, and Entra identity administration (this page)                                   |
| [**`sso-labs`**](https://github.com/tiqsclass6/class-7-5-azure-labs/tree/sso-labs)                                                 | Custom domains, Microsoft Graph, read-only MCP servers for Azure, AWS and Google Cloud, and Claude Code on Microsoft Foundry |
| [**`cross-cloud-iam-azure-to-gcp-lab`**](https://github.com/tiqsclass6/class-7-5-azure-labs/tree/cross-cloud-iam-azure-to-gcp-lab) | A Windows server in Google Cloud, connected with Azure Arc, with sign-in controlled by Entra ID and Azure RBAC               |
| [**`cross-cloud-iam-azure-to-aws-lab`**](https://github.com/tiqsclass6/class-7-5-azure-labs/tree/cross-cloud-iam-azure-to-aws-lab) | AWS access granted and revoked from Entra ID, using SAML, SCIM and IAM Identity Center                                       |

To download one lab:

```bash
git clone --single-branch -b <branch> https://github.com/tiqsclass6/class-7-5-azure-labs.git
```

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
9. [**References**](#references)
10. [**Author**](#author)

---

## **What This Lab Is**

Part A is a **technical readiness** check. It answers:

> Can this computer sign in to Azure from the local workstation, pick the right subscription, and query resource groups — with `Az` PowerShell, the Python SDK, or both?

Part B is an **identity administration** exercise. It answers:

> Can this session use Microsoft Graph to create a user, a role-assignable security group, a directory-wide role assignment, and a membership, then prove each state independently?

The two parts use different modules and different contexts:

```text
Az PowerShell / Azure Python SDK     Microsoft Graph PowerShell
Connect-AzAccount / InteractiveBrowserCredential
subscription / resource groups       users / groups / directory roles
```

Signing in to ARM (`Connect-AzAccount` or the Python SDK) does not automatically give Graph the identity-management scopes this lab needs.

---

## **Project Structure**

```text
lab-1/
├── docs/
│   ├── 01-connectivity-lab.md        Gate 1 source: Azure PowerShell connectivity
│   ├── 02-identity-lab.md            Gate 2 source: Chewbacca / GCP_Admins
│   └── REDACTION.md                  What to cover in public screenshots
├── evidence/                         Text transcripts of those screenshots
│   ├── 01-az-connectivity-test.md
│   ├── 02-az-connect-subscription.md
│   ├── 03-az-context-resource-group.md
│   ├── 04-entra-final-verification.md
│   └── 05-python-connectivity-test.md
├── images/                           Flattened redacted PNGs
│   ├── 01-az-connectivity-test.png
│   ├── 02-az-connect-subscription.png
│   ├── 03-az-context-resource-group.png
│   ├── 04-entra-final-verification.png
│   ├── 05-python-connectivity-test.png
│   └── README.md
├── python/
│   ├── azure_connectivity_test.py    Part A ARM check via Azure SDK for Python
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
├── RECRUITER.md                      Project guide for executives, engineers, and recruiters
└── RUNBOOK.md                        Execute, verify, troubleshoot, tear down

```

---

## **Prerequisites**

- Windows, macOS, or Linux workstation (not Cloud Shell)
- **PowerShell 7** (`pwsh`) — live identity run used `7.6.5`
- If scripts are blocked: `Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass`
- PowerShell Gallery access to install `Az` and `Microsoft.Graph` if they are missing
- Optional Part A: **Python 3.9+** and `azure-identity`, `azure-mgmt-resource`, `azure-mgmt-resource-subscriptions`
- Classroom Microsoft Entra tenant and Azure subscription
- Permission to create users, role-assignable groups, and directory role assignments

Use `pwsh`, not Windows PowerShell 5.1. Windows PowerShell 5.1 and PowerShell 7 have different module search paths and compatibility behavior. A module available in one environment is not guaranteed to be available in the other.

---

## **Evidence**

### **Part A — Azure connectivity**

![Azure PowerShell connectivity test](images/01-az-connectivity-test.png)

![Connect-AzAccount, subscription selection, and context](images/02-az-connect-subscription.png)

![Azure context and resource group query](images/03-az-context-resource-group.png)

![Azure Python connectivity test](images/05-python-connectivity-test.png)

| **Check**                   | **Result**              |
| --------------------------- | ----------------------- |
| **PowerShell**              | 7.6.5                   |
| **Python**                  | 3.14.7                  |
| **Environment**             | AzureCloud              |
| **Resource group location** | westus                  |
| **Provisioning state**      | Succeeded               |
| **`Get-AzResourceGroup`**   | Succeeded               |
| **Python ARM check**        | `=== TEST COMPLETE ===` |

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

Python ARM check separately:

```bash
python python/azure_connectivity_test.py
```

(OR) run the PowerShell scripts for both Part A and Part B as shown below:

```powershell
pwsh

# Part A (PowerShell)
.\scripts\Connect-AzLab.ps1 -SubscriptionId "<your-subscription-id>"
.\scripts\Test-AzConnectivity.ps1

# Part B
.\scripts\Connect-LabGraph.ps1
.\scripts\Invoke-IdentityLab.ps1 -TenantDomain "YOURTENANT.onmicrosoft.com"
.\scripts\Verify-IdentityLab.ps1 -TenantDomain "YOURTENANT.onmicrosoft.com"
```

Replace `YOURTENANT` with your real Entra domain. The Chewbacca password must **not** contain the username `chewbacca`. Interactive MFA / browser sign-in happens in your own terminal.

Final live run **08-22-2026**: Part A pass (Az and Python 3.14.7), Graph connect pass, new Chewbacca and `GCP_Admins` created, Global Administrator at `/`, `FINAL VERIFICATION: PASS`. Cleanup was proven on an earlier run the same day. Details: [**RUNBOOK.md**](RUNBOOK.md#6-verified-live-run-08-22-2026).

---

## **Success criteria**

Part A:

- [x] Local PowerShell 7 runs
- [x] `Az.Accounts` and `Az.Resources` are available in that same edition
- [x] `Connect-AzAccount` succeeds
- [x] Context shows account, tenant, subscription, and `AzureCloud`
- [x] `Get-AzResourceGroup` returns without an auth error
- [x] Optional: `python python/azure_connectivity_test.py` completes with `=== TEST COMPLETE ===`

Part B:

- [x] `Connect-MgGraph` with `User.ReadWrite.All`, `Group.ReadWrite.All`, `RoleManagement.ReadWrite.Directory`
- [x] Chewbacca exists
- [x] `GCP_Admins` exists and `IsAssignableToRole` is `True`
- [x] `GCP_Admins` has Global Administrator at `/`
- [x] Chewbacca is a member of `GCP_Admins`
- [x] Each state can be re-read from Entra, not just inferred from a lack of errors

---

## **Redaction**

Public screenshots cover subscription IDs, tenant IDs, UPNs, tenant domains, and tenant-specific object IDs. They leave PowerShell version, Python version, `AzureCloud`, `westus`, `Succeeded`, `Chewbacca`, `GCP_Admins`, `True`, `/`, and `Global Administrator` visible.

Every screenshot was reviewed again in December 2026, before this repository was made public.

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

## **References**

### **PowerShell and Azure documentation**

- [**Install PowerShell 7 on Windows**](https://learn.microsoft.com/en-us/powershell/scripting/install/install-powershell-on-windows)
- [**Migrating from Windows PowerShell 5.1 to PowerShell 7**](https://learn.microsoft.com/en-us/powershell/scripting/whats-new/migrating-from-windows-powershell-51-to-powershell-7)
- [**How to install Azure PowerShell**](https://learn.microsoft.com/en-us/powershell/azure/install-azure-powershell)
- [**Azure PowerShell: `Connect-AzAccount`**](https://learn.microsoft.com/en-us/powershell/module/az.accounts/connect-azaccount)
- [**Azure PowerShell: `Get-AzResourceGroup`**](https://learn.microsoft.com/en-us/powershell/module/az.resources/get-azresourcegroup)

### **Microsoft Entra and Microsoft Graph documentation**

- [**Install the Microsoft Graph PowerShell SDK**](https://learn.microsoft.com/en-us/powershell/microsoftgraph/installation)
- [**Microsoft Graph PowerShell authentication commands**](https://learn.microsoft.com/en-us/powershell/microsoftgraph/authentication-commands)
- [**Microsoft Graph permissions reference**](https://learn.microsoft.com/en-us/graph/permissions-reference)
- [**Microsoft Graph: create a directory role assignment**](https://learn.microsoft.com/en-us/graph/api/rbacapplication-post-roleassignments)
- [**Use Microsoft Entra groups to manage role assignments**](https://learn.microsoft.com/en-us/entra/identity/role-based-access-control/groups-concept)
- [**Microsoft Entra built-in roles, including Global Administrator**](https://learn.microsoft.com/en-us/entra/identity/role-based-access-control/permissions-reference)

### **Azure SDK for Python documentation**

- [**Azure Identity client library for Python**](https://learn.microsoft.com/en-us/python/api/overview/azure/identity-readme)
- [**Azure SDK for Python: resource management library**](https://learn.microsoft.com/en-us/python/api/overview/azure/mgmt-resource-readme)

### **Repositories and course material**

- [**This repository: `class-7-5-azure-labs`**](https://github.com/tiqsclass6/class-7-5-azure-labs)
- [**Azure SDK for Python repository**](https://github.com/Azure/azure-sdk-for-python)
- [**Microsoft Graph PowerShell SDK repository**](https://github.com/microsoftgraph/msgraph-sdk-powershell)
- [**Part A: student packet**](INSTRUCTIONS.md)
- [**Part B: identity lab instructions**](docs/02-identity-lab.md)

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
| **Version**         | 1.4                                       |
| **Last Updated**    | December 13, 2026                         |
