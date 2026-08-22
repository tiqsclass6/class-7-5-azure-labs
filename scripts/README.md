# **Scripts**

Run these from `pwsh` at the repository root (`azure/lab1`).

```powershell
pwsh
Set-Location <path-to-azure-lab1>
```

| **Script**                    | **Purpose**                                                             |
| ----------------------------- | ----------------------------------------------------------------------- |
| **`Test-AzConnectivity.ps1`** | Part A final printout (version, context, resource groups)               |
| **`Connect-AzLab.ps1`**       | `Connect-AzAccount`, optional `-SubscriptionId`, `Get-AzResourceGroup`  |
| **`Connect-LabGraph.ps1`**    | `Connect-MgGraph` with the three identity-lab scopes                    |
| **`Invoke-IdentityLab.ps1`**  | Create Chewbacca, `GCP_Admins`, role assignment, membership             |
| **`Verify-IdentityLab.ps1`**  | Four-section read-back; throws unless all four states pass              |
| **`Cleanup-IdentityLab.ps1`** | Remove assignment, group, user. In a fresh session pass `-TenantDomain` |

The password must not contain `chewbacca`. Interactive Microsoft sign-in must happen in your terminal. Do not put subscription IDs, tenant domains, or passwords in files next to these scripts.

Optional Part A ARM check in Python (not Graph, does not create identity objects): [**python/README.md**](../python/README.md).

Fresh-session teardown:

```powershell
.\scripts\Connect-LabGraph.ps1
# Preview cleanup first
.\scripts\Cleanup-IdentityLab.ps1 -TenantDomain "YOURTENANT.onmicrosoft.com" -WhatIf

# Perform cleanup after reviewing the preview
.\scripts\Cleanup-IdentityLab.ps1 -TenantDomain "YOURTENANT.onmicrosoft.com"
```
