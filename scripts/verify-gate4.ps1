# Gate 4 verification - Create and verify the Microsoft Entra user. READ-ONLY; safe to screenshot.
# Run from the workstation (PowerShell 7, window maximized):  pwsh -ExecutionPolicy Bypass -File scripts/verify-gate4.ps1
# Sign-in checks need AuditLog.Read.All; Entra keeps sign-in logs for 30 days.
param([string]$UserUpn = 'tiqs-devsecops@tiqs.net', [string]$Domain = 'tiqs.net', [string]$VmName = 'seir-crosscloud-01', [string]$ResourceGroup = 'SEIR-ARC-RG')
. "$PSScriptRoot/lab-common.ps1"
$Lab.UserUpn = $UserUpn; $Lab.Domain = $Domain; $Lab.VmName = $VmName; $Lab.Rg = $ResourceGroup

Start-Report 'GATE 4 VERIFICATION - Create and verify the Microsoft Entra user' "user $UserUpn   |   machine $VmName"

# ---------------------------------------------------------------- 1. domain and user
Section '1. Custom domain and user'
$dom   = Graph "https://graph.microsoft.com/v1.0/domains/$Domain"
$user  = Get-User
$dupes = @((Graph "https://graph.microsoft.com/v1.0/users?`$filter=userPrincipalName eq '$UserUpn'&`$select=id").value).Count
$pwdChanged = (Utc $user.lastPasswordChangeDateTime) -gt (Utc $user.createdDateTime)
Show @(
    [pscustomobject]@{ Check = "Domain $Domain";       Value = "verified=$($dom.isVerified)";                                Result = Mark ($dom.isVerified) }
    [pscustomobject]@{ Check = 'Users with this UPN';  Value = "$dupes (no duplicates)";                                     Result = Mark ($dupes -eq 1) }
    [pscustomobject]@{ Check = 'User';                 Value = "$($user.displayName) <$($user.userPrincipalName)>";          Result = Mark ($user.userPrincipalName -like "*@$Domain") }
    [pscustomobject]@{ Check = 'Object ID';            Value = $user.id;                                                     Result = Mark ([bool]$user.id) }
    [pscustomobject]@{ Check = 'User type / enabled';  Value = "$($user.userType) / $($user.accountEnabled)";                Result = Mark ($user.userType -eq 'Member' -and $user.accountEnabled) }
    [pscustomobject]@{ Check = 'Created';              Value = "$(Hms (Utc $user.createdDateTime)) UTC";                     Result = Mark ([bool]$user.createdDateTime) }
    [pscustomobject]@{ Check = 'Password last changed'; Value = "$(Hms (Utc $user.lastPasswordChangeDateTime)) UTC (after creation: $pwdChanged)"; Result = Mark $pwdChanged }
)

# ---------------------------------------------------------------- 2. tenant and scope
Section '2. Same tenant as the Arc machine; RBAC scope'
$acct = Get-Json az account show -o json
$org  = (Graph 'https://graph.microsoft.com/v1.0/organization?$select=id,displayName').value
$arc  = Get-Arc
$sameTenant = ($org.id -eq $acct.tenantId) -and ($arc.identity.tenantId -eq $org.id)
Show @(
    [pscustomobject]@{ Check = 'User tenant';               Value = "$($org.displayName) (ID hidden)";                      Result = Mark ([bool]$org) }
    [pscustomobject]@{ Check = 'Arc identity tenant = user tenant = CLI tenant'; Value = $sameTenant;                       Result = Mark $sameTenant }
    [pscustomobject]@{ Check = 'Arc resource ID (scope)';   Value = Short-ArcId $arc.id;                                    Result = Mark ([bool]$arc.id) }
)

# ---------------------------------------------------------------- 3. sign-ins
Section '3. The user can authenticate to Microsoft Entra'
$since = (Get-Date).ToUniversalTime().AddDays(-30).ToString('s') + 'Z'
$si = @((Graph "https://graph.microsoft.com/v1.0/auditLogs/signIns?`$filter=userId eq '$($user.id)' and createdDateTime ge $since&`$top=200").value)
$ok = @($si | Where-Object { $_.status.errorCode -eq 0 })
$first = $ok | Sort-Object createdDateTime | Select-Object -First 1
$last  = $ok | Sort-Object createdDateTime | Select-Object -Last 1
Show @(
    [pscustomobject]@{ Check = 'Interactive sign-ins (last 30 days)'; Value = "$($si.Count) total, $($ok.Count) successful";                Result = Mark ($ok.Count -gt 0) }
    [pscustomobject]@{ Check = 'First successful';    Value = "$(Hms (Utc $first.createdDateTime)) UTC - $($first.appDisplayName)";           Result = Mark ([bool]$first) }
    [pscustomobject]@{ Check = 'Latest successful';   Value = "$(Hms (Utc $last.createdDateTime)) UTC - $($last.appDisplayName)";             Result = Mark ([bool]$last) }
)

# ---------------------------------------------------------------- 4. no login role
Section '4. No VM login role for the user at Gate 4 (timeline + live)'
$roleEvents = @(Get-RoleEvents '2026-11-09T00:00:00Z' ((Get-Date).ToUniversalTime().ToString('s') + 'Z'))
$firstRole = ($roleEvents | Where-Object Op -eq 'write' | Select-Object -First 1).T
$tPwd = Utc $user.lastPasswordChangeDateTime
$userRoles = @(Get-LoginRoles $arc.id | Where-Object principalId -eq $user.id)
Show @(
    [pscustomobject]@{ 'Time (UTC)' = Hms (Utc $user.createdDateTime); Event = 'User created';                                  Gate = 'Gate 4' }
    [pscustomobject]@{ 'Time (UTC)' = Hms $tPwd;                       Event = 'Temporary password changed';                    Gate = 'Gate 4' }
    [pscustomobject]@{ 'Time (UTC)' = Hms $firstRole;                  Event = 'First role assignment on the Arc machine';      Gate = 'Gate 5' }
    [pscustomobject]@{ 'Time (UTC)' = 'now';                           Event = "VM login roles for the user: $($userRoles.Count)"; Gate = 'after Gate 7' }
)

# ---------------------------------------------------------------- 5. summary
Section '5. Gate 4 success criteria'
$noRoleAtGate4 = $firstRole -and $tPwd -and $firstRole -gt $tPwd
Show @(
    [pscustomobject]@{ Criterion = 'Custom domain verified';                         Evidence = "$Domain";                                     Result = Mark ($dom.isVerified) }
    [pscustomobject]@{ Criterion = 'User exists, UPN uses the custom domain';        Evidence = $user.userPrincipalName;                       Result = Mark ($dupes -eq 1 -and $user.userPrincipalName -like "*@$Domain") }
    [pscustomobject]@{ Criterion = 'User type is Member';                            Evidence = $user.userType;                                Result = Mark ($user.userType -eq 'Member') }
    [pscustomobject]@{ Criterion = 'Object ID recorded';                             Evidence = $user.id;                                      Result = Mark ([bool]$user.id) }
    [pscustomobject]@{ Criterion = 'Same Entra tenant as the Arc machine';          Evidence = $org.displayName;                              Result = Mark $sameTenant }
    [pscustomobject]@{ Criterion = 'Temporary password changed';                     Evidence = 'Password changed after account creation';     Result = Mark $pwdChanged }
    [pscustomobject]@{ Criterion = 'User authenticates to Microsoft Entra';          Evidence = "$($ok.Count) successful sign-ins";            Result = Mark ($ok.Count -gt 0) }
    [pscustomobject]@{ Criterion = 'Arc resource ID identified';                     Evidence = Short-ArcId $arc.id;                           Result = Mark ([bool]$arc.id) }
    [pscustomobject]@{ Criterion = 'No VM User / Administrator Login at Gate 4';    Evidence = 'First role assignment came after Gate 4 (section 4)'; Result = Mark $noRoleAtGate4 }
    [pscustomobject]@{ Criterion = 'User cannot yet log in to the VM at Gate 4';    Evidence = 'No login role existed for anyone before Gate 5'; Result = Mark $noRoleAtGate4 }
)
