# Gate 5 verification - READ-ONLY. Only reads from gcloud, Azure, and Microsoft Graph.
# Prints no subscription ID, tenant ID, or IP address, so the output is safe to screenshot.
#
# Run from the workstation (PowerShell 7 recommended, window maximized - tables are ~150 columns):
#   pwsh -ExecutionPolicy Bypass -File scripts/verify-gate5.ps1
# Requires: gcloud and az (connectedmachine extension) logged in; Entra sign-in logs need
# AuditLog.Read.All (for example Reports Reader or Security Reader) and are kept for 30 days.
param(
    [string]$UserUpn  = 'tiqs-devsecops@tiqs.net',
    [string]$VmName   = 'seir-crosscloud-01',
    [string]$Zone     = 'us-central1-a',
    [string]$Rg       = 'SEIR-ARC-RG',
    [string]$Start    = '2026-11-10T02:50:00Z',   # before Gate 5.6
    [string]$End      = '2026-11-10T04:10:46Z'    # just after Gate 6 removed the direct assignment
)
$ErrorActionPreference = 'Continue'
$TableWidth = 150
try { $Host.UI.RawUI.WindowTitle = 'Gate 5 Verification' } catch {}
try { Clear-Host } catch {}

function Section($t) { Write-Host ''; Write-Host $t -ForegroundColor Cyan; Write-Host ('-' * $t.Length) -ForegroundColor DarkCyan }
function Mark($ok)   { if ($ok) { 'PASS' } else { 'FAIL' } }
function Show($rows) {
    $text = ($rows | Format-Table -AutoSize | Out-String -Width $TableWidth).Trim("`r", "`n")
    foreach ($line in $text -split "`r?`n") {
        $c = if ($line -match '\bFAIL\b') { 'Red' } elseif ($line -match '\bNOTE\b') { 'Yellow' } elseif ($line -match '\bPASS\b') { 'Green' } else { 'Gray' }
        Write-Host $line -ForegroundColor $c
    }
}

Write-Host 'GATE 5 VERIFICATION - Direct user authorization (Virtual Machine User Login)' -ForegroundColor White
Write-Host ("Run: {0:yyyy-MM-dd HH:mm} UTC   |   read-only   |   user {1}   |   machine {2}" -f (Get-Date).ToUniversalTime(), $UserUpn, $VmName) -ForegroundColor DarkGray

# ---------------------------------------------------------------- 1. live infrastructure
Section '1. Infrastructure is still healthy (live)'
$vm   = gcloud compute instances describe $VmName --zone=$Zone --format='value(status)' 2>$null
$arc  = az connectedmachine show -g $Rg -n $VmName -o json 2>$null | ConvertFrom-Json
$arcStatus = if ($arc.properties.status) { $arc.properties.status } else { $arc.status }
$ext  = az connectedmachine extension show -g $Rg --machine-name $VmName -n AADLoginForWindows `
            --query 'properties.provisioningState || provisioningState' -o tsv 2>$null
$user = az rest --method get --url "https://graph.microsoft.com/v1.0/users/$($UserUpn)?`$select=id,userType,accountEnabled" -o json 2>$null | ConvertFrom-Json
$role = az role definition list --name 'Virtual Machine User Login' --query '[0].name' -o tsv 2>$null
Show @(
    [pscustomobject]@{ Check = 'GCP VM';                          Value = $vm;                                           Result = Mark ($vm -eq 'RUNNING') }
    [pscustomobject]@{ Check = 'Azure Arc';                       Value = $arcStatus;                                    Result = Mark ($arcStatus -eq 'Connected') }
    [pscustomobject]@{ Check = 'AADLoginForWindows';              Value = $ext;                                          Result = Mark ($ext -eq 'Succeeded') }
    [pscustomobject]@{ Check = 'Entra user';                      Value = "$($user.userType), enabled=$($user.accountEnabled), id $($user.id)"; Result = Mark ($user.userType -eq 'Member' -and $user.accountEnabled) }
    [pscustomobject]@{ Check = 'Role "Virtual Machine User Login"'; Value = "exists ($role)";                            Result = Mark ([bool]$role) }
)

# ---------------------------------------------------------------- 2. role history
Section '2. Gate 5 role assignments at the Arc machine scope (Azure activity log)'
$events = az monitor activity-log list --resource-group $Rg --start-time $Start --end-time $End `
    --query "[?contains(operationName.value,'roleAssignments') && status.value=='Succeeded']" -o json 2>$null | ConvertFrom-Json
$roleName = @{}; $who = @{}
$parsed = foreach ($e in ($events | Sort-Object eventTimestamp)) {
    $id = $e.properties.entity.Split('/')[-1]
    $b  = if ($e.properties.responseBody) { ($e.properties.responseBody | ConvertFrom-Json).properties }
    [pscustomobject]@{ T = ([datetime]$e.eventTimestamp).ToUniversalTime(); Op = ($e.operationName.value -split '/')[-1]; Id = $id; Body = $b }
}
foreach ($p in $parsed | Where-Object Body) {           # delete events carry the principal; apply it to the create event too
    $rid = $p.Body.roleDefinitionId.Split('/')[-1]
    if (-not $roleName[$rid]) { $roleName[$rid] = az role definition list --name $rid --query '[0].roleName' -o tsv }
    $name = if ($p.Body.principalType -eq 'Group') { az ad group show -g $p.Body.principalId --query displayName -o tsv }
            else { az ad user show --id $p.Body.principalId --query userPrincipalName -o tsv }
    $who[$p.Id] = [pscustomobject]@{ Type = $p.Body.principalType; Name = $name; Role = $roleName[$rid] }
}
$step = @{ 0 = '5.6  Assign role to the user'; 1 = '5.20 Remove role (Sith test)'; 2 = '5.22 Restore role'; 3 = '6.x  Direct role replaced by group' }
$i = 0
Show ($parsed | ForEach-Object {
    $holder = $who[$_.Id]
    [pscustomobject]@{
        'Time (UTC)'  = $_.T.ToString('HH:mm:ss')
        Operation     = if ($_.Op -eq 'delete') { 'Delete' } else { 'Create' }
        Assignment    = $_.Id.Substring(0, 8)
        PrincipalType = $holder.Type
        Principal     = $holder.Name
        Role          = $holder.Role
        'Lab step'    = $step[$i++]
    }
})
$userHeld = @($who.Values | Where-Object { $_.Type -eq 'User' -and $_.Role -eq 'Virtual Machine User Login' }).Count
$gap = if ($parsed.Count -ge 3) { [int][math]::Round(($parsed[2].T - $parsed[1].T).TotalSeconds) } else { 0 }

# ---------------------------------------------------------------- 3. sign-ins
Section '3. Entra sign-ins by the user during Gate 5'
$filter = "userId eq '$($user.id)' and createdDateTime ge $Start and createdDateTime le $End and " +
          "(signInEventTypes/any(t: t eq 'interactiveUser') or signInEventTypes/any(t: t eq 'nonInteractiveUser'))"
$signins = (az rest --method get --url "https://graph.microsoft.com/beta/auditLogs/signIns?`$filter=$filter&`$top=100" -o json 2>$null | ConvertFrom-Json).value
$meaning = @{ '293004' = 'Device name not found (wrong hostname)'; '50206' = 'First-connection consent prompt'; '50076' = 'MFA step-up requested (same-second token succeeded)'; '0' = 'Success' }
$si = $signins | Where-Object { $_.appDisplayName -in 'Microsoft Remote Desktop Client', 'Windows Sign In' } | Sort-Object createdDateTime
Show ($si | ForEach-Object {
    $code = [string]$_.status.errorCode
    [pscustomobject]@{
        'Time (UTC)' = ([datetime]$_.createdDateTime).ToUniversalTime().ToString('HH:mm:ss')
        Application  = $_.appDisplayName
        Resource     = $_.resourceDisplayName
        Code         = $code
        Meaning      = $meaning[$code]
    }
})
$firstOk  = $si | Where-Object { $_.appDisplayName -eq 'Windows Sign In' -and $_.status.errorCode -eq 0 } | Select-Object -First 1
$afterRestore = $si | Where-Object { $_.status.errorCode -eq 0 -and ([datetime]$_.createdDateTime).ToUniversalTime() -gt $parsed[2].T }
$duringRemoval = $si | Where-Object { $t = ([datetime]$_.createdDateTime).ToUniversalTime(); $t -gt $parsed[1].T -and $t -lt $parsed[2].T }

# ---------------------------------------------------------------- 4. current state
Section '4. Current authorization (after Gate 7 revocation)'
$arcId = $arc.id
$all = az role assignment list --scope $arcId --include-inherited -o json 2>$null | ConvertFrom-Json
$now = [string]@($all | Where-Object { $_.roleDefinitionName -like 'Virtual Machine*Login' }).Count
Show @([pscustomobject]@{ Check = 'VM login roles at the Arc scope'; Value = $now; Expected = '0 (removed in Gate 7)'; Result = Mark ($now -eq '0') })

# ---------------------------------------------------------------- 5. summary
Section '5. Gate 5 success criteria'
Show @(
    [pscustomobject]@{ Criterion = 'Role assigned DIRECTLY to the user at the Arc machine scope'; Evidence = "PrincipalType = User on $userHeld assignment(s)"; Result = Mark ($userHeld -ge 1) }
    [pscustomobject]@{ Criterion = 'User authenticates with Entra and reaches a Windows session'; Evidence = "Windows Sign In success at $(([datetime]$firstOk.createdDateTime).ToUniversalTime().ToString('HH:mm:ss')) UTC"; Result = Mark ([bool]$firstOk) }
    [pscustomobject]@{ Criterion = 'Restoring the role restores login access';                    Evidence = "$(@($afterRestore).Count) successful sign-ins after the restore"; Result = Mark (@($afterRestore).Count -gt 0) }
    [pscustomobject]@{ Criterion = 'Removing the role prevents a new login';                      Evidence = "Role removed for $gap s; $(@($duringRemoval).Count) login attempts in that window - denial proven in Gate 7"; Result = 'NOTE' }
    [pscustomobject]@{ Criterion = 'VM, Arc, and extension unchanged';                            Evidence = "$vm / $arcStatus / $ext"; Result = Mark ($vm -eq 'RUNNING' -and $arcStatus -eq 'Connected' -and $ext -eq 'Succeeded') }
)
Write-Host ''
Write-Host 'Normal-user session proof (inside the VM, Gate 5.17-5.18): whoami -> azuread\tiqs-devsecops; net session -> Access is denied' -ForegroundColor DarkGray
