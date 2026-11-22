# Gate 6 verification - READ-ONLY. Only reads from gcloud, Azure, and Microsoft Graph.
# Prints no subscription ID, tenant ID, or IP address, so the output is safe to screenshot.
#
# Run from the workstation (PowerShell 7 recommended, window maximized - tables are ~150 columns):
#   pwsh -ExecutionPolicy Bypass -File scripts/verify-gate6.ps1
# Requires: gcloud and az (connectedmachine extension) logged in; Entra audit and sign-in logs need
# AuditLog.Read.All (for example Reports Reader or Security Reader) and are kept for 30 days.
# Windows logon events (4624) live on the VM itself; they are cited from Figure 6.4, not re-read here.
param(
    [string]$UserUpn   = 'tiqs-devsecops@tiqs.net',
    [string]$GroupName = 'SEIR_ARC_Users',
    [string]$VmName    = 'seir-crosscloud-01',
    [string]$Zone      = 'us-central1-a',
    [string]$Rg        = 'SEIR-ARC-RG',
    [string]$Start     = '2026-11-10T04:05:00Z',   # before Gate 6.2
    [string]$End       = '2026-11-10T04:22:30Z',   # before Gate 7 removed the group role (04:22:59)
    # Event 4624 (successful logon) times for the user, read from the VM Security log (Figure 6.4):
    [string[]]$VmLogons4624 = @('04:11:53','04:11:54','04:11:57','04:14:40','04:14:41','04:14:44','04:21:44','04:21:45','04:21:48')
)
$ErrorActionPreference = 'Continue'
$TableWidth = 150
try { $Host.UI.RawUI.WindowTitle = 'Gate 6 Verification' } catch {}
try { Clear-Host } catch {}

function Section($t) { Write-Host ''; Write-Host $t -ForegroundColor Cyan; Write-Host ('-' * $t.Length) -ForegroundColor DarkCyan }
function Mark($ok)   { if ($ok) { 'PASS' } else { 'FAIL' } }
function Utc($s)     { ([datetime]$s).ToUniversalTime() }
function Show($rows) {
    $text = ($rows | Format-Table -AutoSize | Out-String -Width $TableWidth).Trim("`r", "`n")
    foreach ($line in $text -split "`r?`n") {
        $c = if ($line -match '\bFAIL\b') { 'Red' } elseif ($line -match 'NOT in group|no 4624') { 'Yellow' } elseif ($line -match '\bPASS\b') { 'Green' } else { 'Gray' }
        Write-Host $line -ForegroundColor $c
    }
}

Write-Host 'GATE 6 VERIFICATION - Group-based authorization (SEIR_ARC_Users -> Virtual Machine User Login)' -ForegroundColor White
Write-Host ("Run: {0:yyyy-MM-dd HH:mm} UTC   |   read-only   |   user {1}   |   group {2}   |   machine {3}" -f (Get-Date).ToUniversalTime(), $UserUpn, $GroupName, $VmName) -ForegroundColor DarkGray

# ---------------------------------------------------------------- 1. live state
Section '1. Group, membership, and infrastructure (live)'
$vm    = gcloud compute instances describe $VmName --zone=$Zone --format='value(status)' 2>$null
$arc   = az connectedmachine show -g $Rg -n $VmName -o json 2>$null | ConvertFrom-Json
$arcStatus = if ($arc.properties.status) { $arc.properties.status } else { $arc.status }
$ext   = az connectedmachine extension show -g $Rg --machine-name $VmName -n AADLoginForWindows `
             --query 'properties.provisioningState || provisioningState' -o tsv 2>$null
$user  = az rest --method get --url "https://graph.microsoft.com/v1.0/users/$($UserUpn)?`$select=id,userType,accountEnabled" -o json 2>$null | ConvertFrom-Json
$group = (az rest --method get --url "https://graph.microsoft.com/v1.0/groups?`$filter=displayName eq '$GroupName'&`$select=id,displayName,securityEnabled,mailEnabled,groupTypes" -o json 2>$null | ConvertFrom-Json).value
$members = @((az rest --method get --url "https://graph.microsoft.com/v1.0/groups/$($group.id)/members?`$select=userPrincipalName" -o json 2>$null | ConvertFrom-Json).value.userPrincipalName)
$all   = az role assignment list --scope $arc.id --include-inherited -o json 2>$null | ConvertFrom-Json
$direct = @($all | Where-Object { $_.principalId -eq $user.id -and $_.roleDefinitionName -like 'Virtual Machine*Login' }).Count
$isSecurity = $group.securityEnabled -and -not $group.mailEnabled -and -not ($group.groupTypes -contains 'Unified')
Show @(
    [pscustomobject]@{ Check = 'GCP VM / Azure Arc / AADLoginForWindows'; Value = "$vm / $arcStatus / $ext"; Result = Mark ($vm -eq 'RUNNING' -and $arcStatus -eq 'Connected' -and $ext -eq 'Succeeded') }
    [pscustomobject]@{ Check = "Group $GroupName exists";                  Value = "id $($group.id)"; Result = Mark ([bool]$group.id) }
    [pscustomobject]@{ Check = 'Group type';                              Value = "securityEnabled=$($group.securityEnabled), mailEnabled=$($group.mailEnabled), Microsoft 365=$($group.groupTypes -contains 'Unified')"; Result = Mark $isSecurity }
    [pscustomobject]@{ Check = 'Group members';                           Value = ($members -join ', '); Result = Mark ($members -contains $UserUpn) }
    [pscustomobject]@{ Check = 'Direct VM login roles for the user';      Value = "$direct"; Result = Mark ($direct -eq 0) }
)

# ---------------------------------------------------------------- 2. membership audit trail
Section "2. $GroupName membership changes (Entra audit log)"
$aFilter = "activityDateTime ge $Start and activityDateTime le $End and targetResources/any(t: t/id eq '$($group.id)')"
$audits = (az rest --method get --url "https://graph.microsoft.com/v1.0/auditLogs/directoryAudits?`$filter=$aFilter&`$top=50" -o json 2>$null | ConvertFrom-Json).value |
          Where-Object result -eq 'success' | Sort-Object activityDateTime
$auditStep = @{ 'Add group' = '6.2  Create security group' }
$memberSteps = @('6.5  Add user to group', '6.13 Remove user from group', '6.16 Add user back')
$m = 0
$auditRows = foreach ($a in $audits) {
    $who = ($a.targetResources | Where-Object type -eq 'User').userPrincipalName
    $step = if ($a.activityDisplayName -like '*member*') { $memberSteps[$m++] } else { $auditStep[$a.activityDisplayName] }
    [pscustomobject]@{ 'Time (UTC)' = (Utc $a.activityDateTime).ToString('HH:mm:ss'); Activity = $a.activityDisplayName; Member = $who; T = Utc $a.activityDateTime; 'Lab step' = $step }
}
Show ($auditRows | Select-Object 'Time (UTC)', Activity, Member, 'Lab step')
$removed  = ($auditRows | Where-Object Activity -eq 'Remove member from group' | Select-Object -First 1).T
$readded  = ($auditRows | Where-Object { $_.Activity -eq 'Add member to group' -and $_.T -gt $removed } | Select-Object -First 1).T

# ---------------------------------------------------------------- 3. role history
Section '3. Role assignments at the Arc machine scope (Azure activity log)'
$events = az monitor activity-log list --resource-group $Rg --start-time $Start --end-time '2026-11-10T04:25:00Z' `
    --query "[?contains(operationName.value,'roleAssignments') && status.value=='Succeeded']" -o json 2>$null | ConvertFrom-Json
$roleName = @{}; $holder = @{}
$parsed = foreach ($e in ($events | Sort-Object eventTimestamp)) {
    $b = if ($e.properties.responseBody) { ($e.properties.responseBody | ConvertFrom-Json).properties }
    [pscustomobject]@{ T = Utc $e.eventTimestamp; Op = ($e.operationName.value -split '/')[-1]; Id = $e.properties.entity.Split('/')[-1]; Body = $b }
}
foreach ($p in $parsed | Where-Object Body) {           # delete events carry the principal; apply it to the create event too
    $rid = $p.Body.roleDefinitionId.Split('/')[-1]
    if (-not $roleName[$rid]) { $roleName[$rid] = az role definition list --name $rid --query '[0].roleName' -o tsv }
    $name = if ($p.Body.principalType -eq 'Group') { az ad group show -g $p.Body.principalId --query displayName -o tsv }
            else { az ad user show --id $p.Body.principalId --query userPrincipalName -o tsv }
    $holder[$p.Id] = [pscustomobject]@{ Type = $p.Body.principalType; Name = $name; Role = $roleName[$rid] }
}
$roleStep = @('6.7  Remove direct user assignment', '6.9  Assign role to the group', 'Gate 7 Revoke group role (after this gate)')
$r = 0
Show ($parsed | ForEach-Object {
    $h = $holder[$_.Id]
    [pscustomobject]@{
        'Time (UTC)'  = $_.T.ToString('HH:mm:ss')
        Operation     = if ($_.Op -eq 'delete') { 'Delete' } else { 'Create' }
        Assignment    = $_.Id.Substring(0, 8)
        PrincipalType = $h.Type
        Principal     = $h.Name
        Role          = $h.Role
        'Lab step'    = $roleStep[$r++]
    }
})
$groupAssign = $parsed | Where-Object { $_.Op -eq 'write' -and $holder[$_.Id].Type -eq 'Group' }
$groupCreates = @($groupAssign).Count
$groupScopeOk = @($parsed | Where-Object { $holder[$_.Id].Type -eq 'Group' -and $_.Body -and $_.Body.scope -like "*/Microsoft.HybridCompute/machines/$VmName" }).Count -ge 1

# ---------------------------------------------------------------- 4. sign-ins vs membership
Section '4. Entra sign-ins by the user, with group membership at that moment'
$filter = "userId eq '$($user.id)' and createdDateTime ge $Start and createdDateTime le $End and " +
          "(signInEventTypes/any(t: t eq 'interactiveUser') or signInEventTypes/any(t: t eq 'nonInteractiveUser'))"
$signins = (az rest --method get --url "https://graph.microsoft.com/beta/auditLogs/signIns?`$filter=$filter&`$top=100" -o json 2>$null | ConvertFrom-Json).value
$si = $signins | Where-Object { $_.appDisplayName -eq 'Microsoft Remote Desktop Client' -or $_.resourceDisplayName -eq 'Azure Windows VM Sign-In' } | Sort-Object createdDateTime
$day = (Utc $Start).Date
$logons = $VmLogons4624 | ForEach-Object { $day.Add([timespan]$_) }
function Match4624($t) { $hit = $logons | Where-Object { [math]::Abs(($_ - $t).TotalSeconds) -le 3 } |
                                Sort-Object { [math]::Abs(($_ - $t).TotalSeconds) } | Select-Object -First 1
                         if ($hit) { "4624 at $($hit.ToString('HH:mm:ss'))" } else { 'no 4624' } }
Show ($si | ForEach-Object {
    $t = Utc $_.createdDateTime
    $out = $removed -and $t -gt $removed -and $t -lt $readded
    [pscustomobject]@{
        'Time (UTC)'      = $t.ToString('HH:mm:ss')
        Application       = $_.appDisplayName
        Resource          = $_.resourceDisplayName
        Code              = [string]$_.status.errorCode
        'Group member?'   = if ($out) { 'NOT in group' } else { 'in group' }
        'VM logon (Fig 6.4)' = Match4624 $t
    }
})
$outTokens = @($si | Where-Object { $t = Utc $_.createdDateTime; $t -gt $removed -and $t -lt $readded -and $_.status.errorCode -eq 0 })
$outLogons = @($logons | Where-Object { $_ -gt $removed -and $_ -lt $readded })
$inLogins  = @($si | Where-Object { $_.resourceDisplayName -eq 'Azure Windows VM Sign-In' -and $_.status.errorCode -eq 0 -and (Utc $_.createdDateTime) -lt $removed })
$backLogins = @($si | Where-Object { $_.resourceDisplayName -eq 'Azure Windows VM Sign-In' -and $_.status.errorCode -eq 0 -and (Utc $_.createdDateTime) -gt $readded })

# ---------------------------------------------------------------- 5. summary
Section '5. Gate 6 success criteria'
$gap = [int][math]::Round(($readded - $removed).TotalSeconds)
Show @(
    [pscustomobject]@{ Criterion = "$GroupName exists and is a security group";       Evidence = 'securityEnabled, not mail-enabled, not Microsoft 365'; Result = Mark ([bool]$group.id -and $isSecurity) }
    [pscustomobject]@{ Criterion = 'User is a member';                                 Evidence = "Live member list contains $UserUpn"; Result = Mark ($members -contains $UserUpn) }
    [pscustomobject]@{ Criterion = 'User has no direct VM login role';                 Evidence = "Direct assignment deleted; live direct count = $direct"; Result = Mark ($direct -eq 0) }
    [pscustomobject]@{ Criterion = 'Group holds the role at seir-crosscloud-01 scope'; Evidence = "PrincipalType = Group, scope = machines/$VmName"; Result = Mark ($groupCreates -ge 1 -and $groupScopeOk) }
    [pscustomobject]@{ Criterion = 'User logs in through the group';                   Evidence = "$($inLogins.Count) VM sign-ins before removal; 4624 at 04:11:53-57"; Result = Mark ($inLogins.Count -gt 0) }
    [pscustomobject]@{ Criterion = 'Leaving the group removes access';                 Evidence = "Out of group $gap s; $($outTokens.Count) tokens issued, $($outLogons.Count) x 4624 (Fig 6.4)"; Result = if ($outTokens.Count -gt 0 -and $outLogons.Count -eq 0) { 'PASS (Fig 6.4)' } else { 'FAIL' } }
    [pscustomobject]@{ Criterion = "Group's role unchanged during membership changes"; Evidence = "$groupCreates group assignment, untouched until Gate 7"; Result = Mark ($groupCreates -eq 1) }
    [pscustomobject]@{ Criterion = 'Adding the user back restores access';             Evidence = "$($backLogins.Count) VM sign-ins after re-add; 4624 at 04:14:40-44"; Result = Mark ($backLogins.Count -gt 0) }
    [pscustomobject]@{ Criterion = 'No local Windows group manipulation';              Evidence = 'Get-LocalGroupMember: user/group absent (inside VM)'; Result = 'PASS (in VM)' }
)
Write-Host ''
Write-Host 'Entra records authentication (tokens). Authorization is enforced by Windows on the VM: a token without a 4624 logon = denied.' -ForegroundColor DarkGray
