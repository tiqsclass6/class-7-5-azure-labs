# **Azure Workstation Readiness and Privileged Identity Administration**

### **A project guide for recruiters, engineers, and business leaders**

![PowerShell](https://img.shields.io/badge/PowerShell-7-5391FE?style=for-the-badge&logo=powershell&logoColor=white)
![Python](https://img.shields.io/badge/Python-Azure%20SDK-3776AB?style=for-the-badge&logo=python&logoColor=white)
![Microsoft Azure](https://img.shields.io/badge/Microsoft%20Azure-Resource%20Manager-0078D4?style=for-the-badge)
![Microsoft Entra ID](https://img.shields.io/badge/Microsoft%20Entra%20ID-Microsoft%20Graph-0078D4?style=for-the-badge)
![Status](https://img.shields.io/badge/RESULT-ALL%20CHECKS%20PASSED-2EA44F?style=for-the-badge)

This page explains one project at three levels, so you can stop reading at the level you need.

| **If you are a...**              | **Read**                                                            | **Time**  |
|----------------------------------|---------------------------------------------------------------------|-----------|
| **Executive or business leader** | [**Executive Overview**](#executive-overview)                       | 3 minutes |
| **Hiring manager or engineer**   | [**Technical Overview**](#technical-overview)                       | 5 minutes |
| **Recruiter or talent partner**  | [**Use Case**](#use-case) and [**For Recruiters**](#for-recruiters) | 3 minutes |

---

## **Use Case**

**The situation.** Before an engineer can automate anything in Microsoft Azure, their own computer has to be able to sign in, pick the right subscription, and read resources. Separately, identity administrators need to grant the most powerful role in the company directory, Global Administrator, in a way that can be checked and undone.

**The need.** Prove the workstation is ready, using both PowerShell and Python. Then grant administrator rights through a group instead of to a person directly, confirm every step by reading it back from the directory, and remove it all cleanly afterward.

**The questions this project answers:**

> Can this computer sign in to Azure, select a subscription, and read resources, with PowerShell, Python, or both?
>
> Can a script create a user and a group, give the group Global Administrator, add the user to it, prove each step, and then remove everything?

**The answer: yes to both.** Every success criterion passed on the final live run.

---

## **Executive Overview**

### **Bottom line**

An engineer's workstation was proven ready to manage Microsoft Azure with two different toolsets. Administrator rights were then granted the controlled way: to a group, not to a person, so access can be reviewed and removed by changing group membership. Every step was confirmed by reading it back from the directory, and a cleanup script removes it all.

### **Why it matters**

- **Admin rights are the highest-risk access a company has.** Global Administrator can change anything in the directory. Granting it through a group makes it visible, reviewable, and removable in one place.
- **Proof instead of assumptions.** Each change was checked by reading it back from the directory, not by assuming it worked because no error appeared.
- **Clean exit.** A cleanup script removes the user, group, and role assignment, asking before each one. After the lab, the group holding Global Administrator was removed from the directory.
- **Ready-to-work engineers.** Confirming the workstation setup first prevents wasted time troubleshooting tools later.

### **Results**

| **Question**                                             | **Answer**                           |
|----------------------------------------------------------|--------------------------------------|
| Can the workstation sign in to Azure and read resources? | Yes, with PowerShell and with Python |
| Was administrator access granted through a group?        | Yes                                  |
| Was each step confirmed independently?                   | Yes                                  |
| Can it all be removed with a script?                     | Yes                                  |

### **Risks and recommendations**

| **Risk**                                                                                                                   | **Recommendation**                                                                                                  |
|----------------------------------------------------------------------------------------------------------------------------|---------------------------------------------------------------------------------------------------------------------|
| **Standing administrator access.** A group that holds Global Administrator gives that power to every member, all the time. | Remove lab and test admin groups as soon as evidence is collected, and use time-limited admin access in production. |
| **Locking yourself out.** Removing admin rights carelessly can leave no one able to manage the directory.                  | Keep two emergency administrator accounts with multi-factor authentication.                                         |
| **Mixed-up tools.** Older and newer versions of PowerShell look alike but load different modules.                          | Standardize on PowerShell 7 for administration.                                                                     |

### **Limits of this result**

This was a lab in a classroom directory with a test user. It shows the method works; it was not tested at production scale.

---

## **Technical Overview**

### **Two parts, two contexts**

```text
Part A: Az PowerShell / Azure SDK for Python      Part B: Microsoft Graph PowerShell
Connect-AzAccount / InteractiveBrowserCredential  Connect-MgGraph (scoped consent)
Azure Resource Manager: subscriptions, RGs        Entra: users, groups, directory roles
```

Signing in to Azure Resource Manager does not grant the Microsoft Graph scopes Part B needs, so the two parts use separate sign-ins.

### **Part A: workstation readiness**

- **PowerShell 7** with `Az.Accounts` and `Az.Resources`: `Connect-AzAccount`, select the subscription, show the context (`AzureCloud`), and query resource groups with `Get-AzResourceGroup`.
- **Python** with `azure-identity` and `azure-mgmt-resource`: the same checks through the Azure SDK, ending with `=== TEST COMPLETE ===`.
- **Result:** both passed (PowerShell 7.6.5, Python 3.14.7, resource group in `westus`, state `Succeeded`).

### **Part B: privileged identity administration**

| **Step**                           | **How**                                                                                                  |
|------------------------------------|----------------------------------------------------------------------------------------------------------|
| **Sign in with scoped consent**    | `Connect-MgGraph` with `User.ReadWrite.All`, `Group.ReadWrite.All`, `RoleManagement.ReadWrite.Directory` |
| **Create the user**                | Test user `Chewbacca`                                                                                    |
| **Create a role-assignable group** | `GCP_Admins` with `IsAssignableToRole = True`                                                            |
| **Assign the role to the group**   | Global Administrator at directory scope `/`                                                              |
| **Add the user to the group**      | The user inherits the role through membership, never directly                                            |
| **Verify**                         | `Verify-IdentityLab.ps1` re-reads all four states from Entra and throws on any failure                   |
| **Clean up**                       | `Cleanup-IdentityLab.ps1` supports `-WhatIf` and prompts once per object                                 |

Final live run: `FINAL VERIFICATION: PASS`. Cleanup was proven on an earlier run the same day.

### **Engineering practices**

- **Scripts are split by job:** connect, create, verify, clean up, each runnable on its own ([**`scripts/`**](scripts/README.md)).
- **Verification reads state back** instead of trusting that a command succeeded.
- **Screenshots are redacted:** subscription and tenant IDs, sign-in names, tenant domains, and object IDs are covered, and each image has a text transcript in [**`evidence/`**](evidence/). Rules: [**`docs/REDACTION.md`**](docs/REDACTION.md).
- **Interactive sign-in and MFA stay with the person** running the scripts; no credentials are stored in the repository.

**Stack:** PowerShell 7 · Az PowerShell · Microsoft Graph PowerShell · Python · Azure SDK for Python · Azure Resource Manager · Microsoft Entra ID

Full steps and evidence: [**README.md**](README.md), [**RUNBOOK.md**](RUNBOOK.md), and [**ARCHITECTURE.md**](ARCHITECTURE.md).

---

## **For Recruiters**

### **What this project is, in plain language**

Think of a new employee's first day, and the master key to the building.

| **In an office**                                            | **In this project**                                                |
|-------------------------------------------------------------|--------------------------------------------------------------------|
| Checking your laptop can reach the company network          | Proving the workstation can sign in to Azure and read resources    |
| The master key is kept on a key ring, not given to a person | Administrator rights go to a group, and people join the group      |
| Signing the key log, then checking it                       | Every change is read back from the directory to confirm it         |
| Returning the key when the job is done                      | A cleanup script removes the user, group, and administrator rights |

I proved an engineer's workstation could manage Microsoft Azure using two toolsets, PowerShell and Python. Then I scripted the safe way to grant the most powerful administrator role, verified every step, and wrote the script to remove it.

### **What was proven**

- ✅ **Ready workstation:** signed in to Azure and read resources with both PowerShell and Python.
- ✅ **Controlled admin access:** Global Administrator was given to a group, and the user received it through membership.
- ✅ **Verified:** each of the four states was confirmed by reading it back from the directory.
- ✅ **Reversible:** a cleanup script removes everything, asking before each step.

### **Skills this project shows**

| **Skill (common job-posting term)**      | **Where it shows up in this project**                                             |
|------------------------------------------|-----------------------------------------------------------------------------------|
| **Identity and Access Management (IAM)** | Created users, groups, and directory role assignments in Microsoft Entra ID       |
| **Privileged access management**         | Granted Global Administrator through a role-assignable group, then removed it     |
| **Microsoft Graph**                      | Automated identity changes with Microsoft Graph PowerShell and scoped permissions |
| **PowerShell automation**                | Scripts to connect, create, verify, and clean up                                  |
| **Python and the Azure SDK**             | Repeated the Azure connectivity check in Python                                   |
| **Microsoft Azure administration**       | Subscriptions, context, and resource groups through Azure Resource Manager        |
| **Security and redaction**               | Covered sensitive values in every public screenshot                               |
| **Technical writing**                    | README, runbook, architecture notes, and discussion answers                       |

**Roles this work relates to:** Cloud Engineer, Identity and Access Management (IAM) Engineer, Azure Administrator, and Cloud Security Engineer.

**Scope, stated plainly:** this is a training lab in a classroom directory with a test user. It was not run at production scale.

---

## **About the Author**

| **Role**         | **Name**                                                                                             |
|------------------|------------------------------------------------------------------------------------------------------|
| **Author**       | T.I.Q.S.                                                                                             |
| **Lab**          | Azure Lab 1                                                                                          |
| **Repository**   | [**tiqsclass6/class-7-5-azure-labs**](https://github.com/tiqsclass6/class-7-5-azure-labs/tree/lab-1) |
| **Last Updated** | December 14, 2026                                                                                    |
