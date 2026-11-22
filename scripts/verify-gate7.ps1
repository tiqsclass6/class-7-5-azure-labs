# Gate 7 verification - Revoke authorization; everything else stays healthy. READ-ONLY; safe to screenshot.
# Run from the workstation (PowerShell 7, window maximized):  pwsh -ExecutionPolicy Bypass -File scripts/verify-gate7.ps1
# Entra sign-in and audit logs need AuditLog.Read.All and are kept for 30 days.
# Windows logon events (4624) live on the VM; they are cited from Figure 7.5, not re-read here.
param(
    [string]$UserUpn   = 'tiqs-devsecops@tiqs.net',
    [string]$GroupName = 'SEIR_ARC_Users',
    [string]$VmName    = 'seir-crosscloud-01',
    [string]$Zone      = 'us-central1-a',
    [string]$ResourceGroup = 'SEIR-ARC-RG',
    [string]$LabStart  = '2026-11-09T00:00:00Z',
    [string]$TestStart = '2026-11-10T04:20:00Z',   # window queried on the VM for Figure 7.5
    [string]$TestEnd   = '2026-11-10T05:00:00Z',
    # Event 4624 times for the user in that window, from the VM Security log (Figure 7.5):
    [string[]]$VmLogons4624 = @('04:21:44', '04:21:45', '04:21:48')
)
. "$PSScriptRoot/lab-common.ps1"
$Lab.UserUpn = $UserUpn; $Lab.GroupName = $GroupName; $Lab.VmName = $VmName; $Lab.Zone = $Zone; $Lab.Rg = $ResourceGroup

Start-Report 'GATE 7 VERIFICATION - Revoke authorization' "user $UserUpn   |   group $GroupName   |   machine $VmName"

# ---------------------------------------------------------------- 1. identities still intact
Section '1. Identities are intact (nothing deleted)'
$user  = Get-User
$group = Get-Group
$dev   = Get-Device
$members = @((Graph "https://graph.microsoft.com/v1.0/groups/$($group.id)/members?`$select=userPrincipalName").value.userPrincipalName)
$now = (Get-Date).ToUniversalTime().ToString('s') + 'Z'
$deletes = @((Graph "https://graph.microsoft.com/v1.0/auditLogs/directoryAudits?`$filter=activityDateTime ge $LabStart and startswith(activityDisplayName,'Delete')&`$top=50").value)
Show @(
    [pscustomobject]@{ Check = 'User';                  Value = "$($user.userPrincipalName), $($user.userType), enabled=$($user.accountEnabled)"; Result = Mark ($user.accountEnabled) }
    [pscustomobject]@{ Check = "Group $GroupName";      Value = "id $($group.id), securityEnabled=$($group.securityEnabled)";               Result = Mark ([bool]$group.id) }
    [pscustomobject]@{ Check = 'Group members';         Value = ($members -join ', ');                                                      Result = Mark ($members -contains $UserUpn) }
    [pscustomobject]@{ Check = 'Entra device';          Value = "$($dev.displayName), $($dev.trustType), enabled=$($dev.accountEnabled)";    Result = Mark ($dev.accountEnabled) }
    [pscustomobject]@{ Check = 'Entra delete events since lab start'; Value = "$($deletes.Count)";                                                Result = Mark ($deletes.Count -eq 0) }
)

# ---------------------------------------------------------------- 2. infrastructure
Section '2. Infrastructure is still healthy (live)'
$vm  = Get-GcpVm
$arc = Get-Arc
$ext = Get-AadExt
$extState = Prop $ext 'provisioningState'
Show @(
    [pscustomobject]@{ Check = 'GCP VM';              Value = $vm.status;                 Result = Mark ($vm.status -eq 'RUNNING') }
    [pscustomobject]@{ Check = 'Azure Arc';           Value = Prop $arc 'status';         Result = Mark ((Prop $arc 'status') -eq 'Connected') }
    [pscustomobject]@{ Check = 'AADLoginForWindows';  Value = $extState;                  Result = Mark ($extState -eq 'Succeeded') }
)

# ---------------------------------------------------------------- 3. authorization removed
Section '3. Authorization is removed (live + activity log)'
$login = @(Get-LoginRoles $arc.id)
$direct = @($login | Where-Object principalId -eq $user.id)
$groupRole = @($login | Where-Object principalId -eq $group.id)
$events = @(Get-RoleEvents $LabStart $now)
$revoke = $events | Where-Object Op -eq 'delete' | Select-Object -Last 1
$after  = @($events | Where-Object { $_.T -gt $revoke.T })
Show @(
    [pscustomobject]@{ Check = 'Group VM login role';                 Value = "$($groupRole.Count)";                                      Result = Mark ($groupRole.Count -eq 0) }
    [pscustomobject]@{ Check = 'Direct user VM login role';           Value = "$($direct.Count)";                                         Result = Mark ($direct.Count -eq 0) }
    [pscustomobject]@{ Check = 'Any VM login role (incl. inherited)'; Value = "$($login.Count)";                                          Result = Mark ($login.Count -eq 0) }
    [pscustomobject]@{ Check = 'Revocation (last role delete)';       Value = "$(Hms $revoke.T) UTC, assignment $($revoke.Id.Substring(0, 8))"; Result = Mark ([bool]$revoke) }
    [pscustomobject]@{ Check = 'Role changes since revocation';       Value = "$($after.Count)";                                          Result = Mark ($after.Count -eq 0) }
)

# ---------------------------------------------------------------- 4. fresh login attempts
Section '4. Fresh login attempts after revocation: Entra authenticates, Windows refuses'
$day = (Utc $TestStart).Date
$logons = $VmLogons4624 | ForEach-Object { $day.Add([timespan]$_) }
$filter = "userId eq '$($user.id)' and createdDateTime ge $TestStart and createdDateTime le $TestEnd and " +
          "(signInEventTypes/any(t: t eq 'interactiveUser') or signInEventTypes/any(t: t eq 'nonInteractiveUser'))"
$si = @((Graph "https://graph.microsoft.com/beta/auditLogs/signIns?`$filter=$filter&`$top=100").value |
        Where-Object { $_.appDisplayName -eq 'Microsoft Remote Desktop Client' -or $_.resourceDisplayName -eq 'Azure Windows VM Sign-In' } |
        Sort-Object createdDateTime)
Show ($si | ForEach-Object {
    $t = Utc $_.createdDateTime
    $hit = $logons | Where-Object { [math]::Abs(($_ - $t).TotalSeconds) -le 3 } | Sort-Object { [math]::Abs(($_ - $t).TotalSeconds) } | Select-Object -First 1
    [pscustomobject]@{
        'Time (UTC)' = $t.ToString('HH:mm:ss')
        Application  = $_.appDisplayName
        Resource     = $_.resourceDisplayName
        Code         = [string]$_.status.errorCode
        'Role?'      = if ($t -lt $revoke.T) { 'role present' } else { 'REVOKED' }
        'VM logon (Fig 7.5)' = if ($hit) { "4624 at $($hit.ToString('HH:mm:ss'))" } else { 'no 4624' }
    }
})
$afterTokens = @($si | Where-Object { (Utc $_.createdDateTime) -gt $revoke.T -and $_.status.errorCode -eq 0 })
$afterLogons = @($logons | Where-Object { $_ -gt $revoke.T })

# ---------------------------------------------------------------- 5. summary
Section '5. Gate 7 success criteria'
Show @(
    [pscustomobject]@{ Criterion = 'Entra user exists and is enabled';               Evidence = "$($user.userType), enabled";                   Result = Mark ($user.accountEnabled) }
    [pscustomobject]@{ Criterion = "$GroupName exists; user still a member";         Evidence = "members: $($members -join ', ')";               Result = Mark ($group.id -and $members -contains $UserUpn) }
    [pscustomobject]@{ Criterion = 'Group no longer has Virtual Machine User Login'; Evidence = "removed $(Hms $revoke.T) UTC; live count 0";   Result = Mark ($groupRole.Count -eq 0 -and $revoke) }
    [pscustomobject]@{ Criterion = 'No direct or inherited VM login role';           Evidence = "direct $($direct.Count), any $($login.Count)";   Result = Mark ($login.Count -eq 0) }
    [pscustomobject]@{ Criterion = 'VM RUNNING; Arc Connected; extension Succeeded'; Evidence = "$($vm.status) / $(Prop $arc 'status') / $extState"; Result = Mark ($vm.status -eq 'RUNNING' -and (Prop $arc 'status') -eq 'Connected' -and $extState -eq 'Succeeded') }
    [pscustomobject]@{ Criterion = 'Fresh RDP attempt is denied';                    Evidence = "$($afterTokens.Count) tokens after revocation, $($afterLogons.Count) x 4624 (Fig 7.5)"; Result = if ($afterTokens.Count -gt 0 -and $afterLogons.Count -eq 0) { 'PASS (Fig 7.5)' } else { 'FAIL' } }
    [pscustomobject]@{ Criterion = 'No identity deleted';                            Evidence = "user, group, device present; $($deletes.Count) delete events"; Result = Mark ($user.id -and $group.id -and $dev -and $deletes.Count -eq 0) }
    [pscustomobject]@{ Criterion = 'No local Windows security groups modified';      Evidence = 'Inside VM: Get-LocalGroupMember (user/group absent)'; Result = 'IN VM' }
)
Footer 'Entra records authentication (tokens). Authorization is enforced by Windows on the VM: a token without a 4624 logon = denied.'
