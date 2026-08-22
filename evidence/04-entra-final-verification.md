# **Evidence 04 — Final Entra Identity Verification**

![Final Entra Identity Verification](../images/04-entra-final-verification.png)

Command (variables only — no tenant GUIDs on the command line):

```powershell
Write-Host "=== FINAL LAB VERIFICATION ==="

Write-Host "`nUSER"

Get-MgUser -UserId $Chewbacca.Id |
    Select-Object DisplayName, UserPrincipalName, Id |
    Format-Table -AutoSize | Out-Host

Write-Host "`nGROUP"

Get-MgGroup -GroupId $GCPAdmins.Id |
    Select-Object DisplayName, Id, IsAssignableToRole |
    Format-Table -AutoSize | Out-Host

Write-Host "`nGROUP MEMBERSHIP"

Get-MgGroupMember -GroupId $GCPAdmins.Id |
    Where-Object { $_.Id -eq $Chewbacca.Id } |
    Select-Object Id, DeletedDateTime |
    Format-Table -AutoSize | Out-Host

Write-Host "`nROLE ASSIGNMENTS"

Get-MgRoleManagementDirectoryRoleAssignment `
    -Filter "principalId eq '$($GCPAdmins.Id)'" `
    -ExpandProperty RoleDefinition |
    Select-Object PrincipalId, DirectoryScopeId, @{
        Name = "Role"
        Expression = { $_.RoleDefinition.DisplayName }
    } |
    Format-Table -AutoSize | Out-Host

Write-Host "`n=== VERIFICATION COMPLETE ==="
```

Redacted transcript:

```text
=== FINAL LAB VERIFICATION ===

USER

DisplayName  UserPrincipalName  Id
-----------  -----------------  --
Chewbacca    [REDACTED]         [REDACTED]

GROUP

DisplayName  Id          IsAssignableToRole
-----------  --          ------------------
GCP_Admins   [REDACTED]  True

GROUP MEMBERSHIP

Id          DeletedDateTime
--          ---------------
[REDACTED]

ROLE ASSIGNMENTS

PrincipalId  DirectoryScopeId  Role
-----------  ----------------  ----
[REDACTED]   /                 Global Administrator

=== VERIFICATION COMPLETE ===
```

Result: Pass.

| **Check**                               | **Visible proof**                                     |
| --------------------------------------- | ----------------------------------------------------- |
| **User exists**                         | `Chewbacca`                                           |
| **Group exists and is role-assignable** | `GCP_Admins`, `True`                                  |
| **Chewbacca is a member**               | membership row returned (`DeletedDateTime` empty)     |
| **Group holds Global Administrator**    | `DirectoryScopeId = /`, `Role = Global Administrator` |
