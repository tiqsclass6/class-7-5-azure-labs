# **Lab 1 Architecture**

Two execution planes share one workstation and one Microsoft Entra tenant. They do **not** share a PowerShell context.

```text
Local workstation (pwsh 7)
        |
        +-- Az PowerShell ---------------> Azure Resource Manager
        |     Connect-AzAccount                |
        |     Get-AzContext                    +-- Subscription
        |     Get-AzResourceGroup              +-- Resource groups (westus)
        |
        +-- Microsoft Graph PowerShell --> Microsoft Entra ID
              Connect-MgGraph                   |
              New-MgUser / New-MgGroup          +-- User: Chewbacca
              New-MgRole...RoleAssignment       +-- Group: GCP_Admins
              New-MgGroupMemberByRef            +-- Directory role: Global Administrator
```

---

## **Design rules**

1. **Authentication is not authorization, and it is not context.** `Connect-AzAccount` proves who you are to Azure. `Get-AzContext` / `Set-AzContext` decide which subscription later `Az` cmdlets hit.
2. **Az and Graph are separate sessions.** A working Azure Resource Manager login does not grant `User.ReadWrite.All`, `Group.ReadWrite.All`, or `RoleManagement.ReadWrite.Directory`.
3. **Privilege is assigned to the group, not the user.** Chewbacca inherits Global Administrator only while Chewbacca is a member of `GCP_Admins`.
4. **Verify state. Do not trust a silent success.** `New-MgGroupMemberByRef` often returns no output. `Get-MgGroupMember` is the proof.

---

## **Part A — Azure connectivity flow**

```text
LOCAL COMPUTER
      |
      v
PowerShell 7 (pwsh)          <-- 5.1 and 7 have different module-path / compatibility behavior
      |
      v
Az module on PSModulePath
      |
      v
Connect-AzAccount            <-- interactive / WAM / device code
      |
      v
Microsoft Entra tenant
      |
      v
Azure subscription           <-- Set-AzContext if more than one is visible
      |
      v
Get-AzResourceGroup          <-- proves ARM access, not identity administration
```

What Part A does **not** do:

- Create users or groups
- Assign Entra directory roles
- Prove Graph permissions

It only proves the workstation can reach Azure Resource Manager with a known identity, tenant, and subscription.

---

## **Part B — Entra identity flow**

```text
Microsoft Entra ID
       |
       +---- User
       |       |
       |       +---- Chewbacca
       |
       +---- Security Group (role-assignable)
               |
               +---- GCP_Admins
                      |
                      +---- Directory role assignment
                      |       Role: Global Administrator
                      |       Scope: /  (entire directory)
                      |
                      +---- Member: Chewbacca
```

Privilege path:

```text
Chewbacca
    |
    |  group membership
    v
GCP_Admins
    |
    |  Microsoft Entra role assignment
    v
Global Administrator
    |
    v
Chewbacca receives the group's administrative privileges
```

`isAssignableToRole = $true` is required at **group creation**. A normal security group cannot later receive a directory role.

---

## **Object-ID automation pattern**

Every mutating Graph call in this lab follows the same chain:

```text
CREATE
   |
   v
CAPTURE THE OBJECT     $Chewbacca = New-MgUser ...
   |                   $GCPAdmins  = New-MgGroup ...
   v
READ ITS ID            $Chewbacca.Id / $GCPAdmins.Id
   |
   v
USE THE ID NEXT        role assignment, @odata.id member ref
   |
   v
VERIFY THE CHANGE      Get-MgUser / Get-MgGroup / Get-MgGroupMember / Get-MgRole...
```

Display names are for humans. Graph targets object IDs.

---

## **Az context vs Graph context**

| **Context**                   | **Azure PowerShell (`Az`)**                 | **Microsoft Graph PowerShell**               |
| ----------------------------- | ------------------------------------------- | -------------------------------------------- |
| **Sign-in**                   | `Connect-AzAccount`                         | `Connect-MgGraph`                            |
| **Where am I?**               | `Get-AzContext`                             | `Get-MgContext`                              |
| **Typical scope**             | Subscription, resource group, ARM resources | Users, groups, directory roles               |
| **Proof command in this lab** | `Get-AzResourceGroup`                       | `Verify-IdentityLab.ps1` (asserts PASS/FAIL) |
| **Privileged action**         | None in Part A                              | Global Administrator on `GCP_Admins`         |

Question from the identity lab: why are these two connections different contexts? Because they authenticate to different control planes with different tokens and different permission surfaces. You can be a subscription Owner in Az and still be unable to create users in Graph, or the reverse.

---

## **Global Administrator vs Azure RBAC Owner**

| **Role**              | **Microsoft Entra: Global Administrator**                 | **Azure RBAC: Owner**                        |
| --------------------- | --------------------------------------------------------- | -------------------------------------------- |
| **Plane**             | Identity directory (Entra ID)                             | Azure resources (ARM)                        |
| **Examples**          | Users, groups, directory roles, tenant identity settings  | Subscriptions, resource groups, VMs, storage |
| **Scope in this lab** | `/` (entire directory)                                    | A subscription / resource group / resource   |
| **Assigned to**       | `GCP_Admins` (role-assignable group)                      | Not used in this lab                         |

Holding one does not automatically grant the other. A Global Administrator can explicitly elevate access and receive User Access Administrator at root scope; that is still not Azure RBAC Owner.

---

## **Terraform / file map**

This lab is PowerShell-only. There is no Terraform stack and no `build/` package.

| **Path**                          | **Role**                                           |
| --------------------------------- | -------------------------------------------------- |
| `INSTRUCTIONS.md`                 | Part A student packet (converted from `readme.md`) |
| `docs/01-connectivity-lab.md`     | Expanded Az connectivity gates                     |
| `docs/02-identity-lab.md`         | Chewbacca / `GCP_Admins` gates                     |
| `scripts/Connect-AzLab.ps1`       | Az sign-in + subscription select                   |
| `scripts/Connect-LabGraph.ps1`    | Graph sign-in + required scopes                    |
| `scripts/Invoke-IdentityLab.ps1`  | Create + assign + add member                       |
| `scripts/Verify-IdentityLab.ps1`  | Independent read-back                              |
| `scripts/Cleanup-IdentityLab.ps1` | Remove privileged objects                          |

---

## **Severity / safety**

`Global Administrator` on a group is classroom-only. Treat it as the highest identity-plane privilege this tenant has. Do not copy this assignment into production. Run cleanup after screenshots are saved.
