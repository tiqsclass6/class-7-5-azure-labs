# **Discussion Answers**

Answers for [**docs/02-identity-lab.md**](docs/02-identity-lab.md). Written from the lab itself, plus the Az vs Graph split that Part A already demonstrated.

---

## **0. Why might Azure PowerShell and Microsoft Graph PowerShell be two different contexts?**

- They authenticate to different control planes.
- `Connect-AzAccount` produces an Azure Resource Manager context: account, tenant, **subscription**, environment. Later `Az` cmdlets run against that subscription.
- The optional Python script (`InteractiveBrowserCredential` + ARM clients) is another ARM client, not a Graph client. It proves the same plane as Az. It does not grant Graph scopes.
- `Connect-MgGraph` produces a Graph context: account, tenant, **delegated scopes**, auth type. Later `Mg*` cmdlets talk to Microsoft Entra ID.

This lab needs Graph scopes that Az and the Python SDK never request (`User.ReadWrite.All`, `Group.ReadWrite.All`, `RoleManagement.ReadWrite.Directory`). A healthy Part A login does not imply those scopes exist.

---

## **1. What is the difference between Chewbacca's `DisplayName` and Chewbacca's `Id`?**

- `DisplayName` is the human-readable label (`Chewbacca`). It can be duplicated or renamed.
- `Id` is the unique Microsoft Entra object identifier for that user. Later commands (`Get-MgUser`, member refs, cleanup) use the `Id` because Graph needs an unambiguous directory object.

---

## **2. Why did we save the result of `New-MgUser` into `$Chewbacca`?**

- So the session keeps the returned object, especially `$Chewbacca.Id`.
- The lab pattern is: create → capture → read the ID → use the ID → verify. Without the variable you would have to search the tenant again before every later call.

---

## **3. Why did we save the result of `New-MgGroup` into `$GCPAdmins`?**

Same reason. Role assignment, member add, membership check, and cleanup all need `$GCPAdmins.Id`. The display name `GCP_Admins` is not a safe unique key.

---

## **4. Why was `isAssignableToRole` set to `$true` when the group was created?**

- `GCP_Admins` must receive a Microsoft Entra administrator role. Only a **role-assignable** security group can be a directory-role principal.

That flag is set at creation. If you create a normal security group, you cannot flip this later; you recreate the group.

---

## **5. Why did the role assignment use the group's object ID instead of its name?**

Graph identifies directory objects by ID. Names are for operators. They can collide, change, or be localized in the portal.

`New-MgRoleManagementDirectoryRoleAssignment -PrincipalId $GCPAdmins.Id` targets one group, at directory scope `/`, with the Global Administrator role-definition ID.

---

## **6. Is Chewbacca receiving Global Administrator directly or indirectly?**

**Indirectly.**

- The role assignment principal is `GCP_Admins`. Chewbacca is a member of that group. Remove Chewbacca from the group and the user no longer inherits the role. The assignment on the group remains until you delete it.

---

## **7. What happens to Chewbacca's administrative permissions if Chewbacca is removed from `GCP_Admins`?**

Chewbacca stops inheriting Global Administrator from that group.

The role stays on `GCP_Admins`. Any remaining members still inherit it. Chewbacca's own user object never held the role directly in this design.

---

## **8. Why would assigning Global Administrator routinely be a poor practice in production?**

It is one of the most powerful Entra roles: users, groups, roles, and tenant identity configuration.

Standing Global Administrator on a working group violates least privilege. In production, use eligible / just-in-time PIM, narrower directory roles, and break-glass accounts that are not used for daily work. This lab does the opposite **only** because it is a classroom tenant.

---

## **9. How is Entra Global Administrator different from Azure RBAC Owner?**

- **Global Administrator** is a Microsoft Entra **directory** role. It governs identity: users, groups, app registrations, directory-role assignments.
- **Owner** is an Azure **RBAC** role on a resource scope (management group, subscription, resource group, or resource). It governs Azure Resource Manager objects: VMs, storage, networks, role assignments on those resources.

Global Administrator does not automatically grant Azure resource access. A Global Administrator can explicitly elevate access and receive User Access Administrator at root scope, but that is still different from holding the Azure RBAC Owner role. Part A used Az (or optionally the Python SDK) against a subscription. Part B used Graph against the directory. That split is the point of the lab.
