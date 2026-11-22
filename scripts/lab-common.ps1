# Shared helpers for scripts/verify-gate*.ps1 - READ-ONLY. Dot-sourced; not run directly.
# Output never includes subscription IDs, tenant IDs, IP addresses, or admin account names,
# so screenshots of these reports are safe for a public repository.

$ErrorActionPreference = 'Continue'
$TableWidth = 150

# Lab defaults (override with the same-named parameters on each script)
$Lab = @{
    UserUpn   = 'tiqs-devsecops@tiqs.net'
    GroupName = 'SEIR_ARC_Users'
    VmName    = 'seir-crosscloud-01'
    Zone      = 'us-central1-a'
    Rg        = 'SEIR-ARC-RG'
    RdpRule   = 'seir-allow-rdp'
    RdpTag    = 'seir-rdp'
    Domain    = 'tiqs.net'
    LoginRoles = @('Virtual Machine User Login', 'Virtual Machine Administrator Login')
}

function Start-Report([string]$Title, [string]$Subtitle) {
    try { $Host.UI.RawUI.WindowTitle = $Title } catch {}
    try { Clear-Host } catch {}
    Write-Host $Title -ForegroundColor White
    Write-Host ("Run: {0:yyyy-MM-dd HH:mm} UTC   |   read-only   |   {1}" -f (Get-Date).ToUniversalTime(), $Subtitle) -ForegroundColor DarkGray
}
function Section([string]$t) { Write-Host ''; Write-Host $t -ForegroundColor Cyan; Write-Host ('-' * $t.Length) -ForegroundColor DarkCyan }
function Mark($ok)   { if ($ok) { 'PASS' } else { 'FAIL' } }
function Utc($s)     { if ($s) { ([datetime]$s).ToUniversalTime() } }
function Hms($t)     { if ($t) { $t.ToString('yyyy-MM-dd HH:mm:ss') } else { '(not found)' } }
function Show($rows) {
    $text = ($rows | Format-Table -AutoSize | Out-String -Width $TableWidth).Trim("`r", "`n")
    foreach ($line in $text -split "`r?`n") {
        $c = if ($line -match '\bFAIL\b') { 'Red' }
             elseif ($line -match '\bNOTE\b|NOT in group|no 4624|\bIN VM\b') { 'Yellow' }
             elseif ($line -match '\bPASS\b') { 'Green' } else { 'Gray' }
        Write-Host $line -ForegroundColor $c
    }
}
function Footer([string]$t) { Write-Host ''; Write-Host $t -ForegroundColor DarkGray }

# ---- data helpers (all read-only) ------------------------------------------------------------
function Get-Json {                             # simple function: every token (including -o) lands in $args
    $exe = $args[0]; $rest = @($args | Select-Object -Skip 1)
    $out = & $exe @rest 2>$null
    if ($out) { ($out -join "`n") | ConvertFrom-Json } }
function Graph([string]$Url) { Get-Json az rest --method get --url $Url -o json }
function Prop($obj, [string]$name) {           # connectedmachine 3.x nests under .properties
    if ($obj.properties -and $null -ne $obj.properties.$name) { $obj.properties.$name } else { $obj.$name } }
function Get-GcpVm   { Get-Json gcloud compute instances describe $Lab.VmName "--zone=$($Lab.Zone)" --format=json }
function Get-Arc     { Get-Json az connectedmachine show -g $Lab.Rg -n $Lab.VmName -o json }
function Get-AadExt  { Get-Json az connectedmachine extension show -g $Lab.Rg --machine-name $Lab.VmName -n AADLoginForWindows -o json }
function Get-User    { Graph "https://graph.microsoft.com/v1.0/users/$($Lab.UserUpn)?`$select=id,displayName,userPrincipalName,userType,accountEnabled,createdDateTime,lastPasswordChangeDateTime" }
function Get-Group   { (Graph "https://graph.microsoft.com/v1.0/groups?`$filter=displayName eq '$($Lab.GroupName)'&`$select=id,displayName,securityEnabled,mailEnabled,groupTypes,createdDateTime").value }
function Get-Device  { (Graph "https://graph.microsoft.com/v1.0/devices?`$filter=displayName eq '$($Lab.VmName)'&`$select=id,deviceId,displayName,trustType,accountEnabled,operatingSystem,registrationDateTime").value }
function Get-LoginRoles($ArcId) {               # every VM login role at the Arc scope, including inherited
    @(Get-Json az role assignment list --scope $ArcId --include-inherited -o json) | Where-Object { $_.roleDefinitionName -in $Lab.LoginRoles } }
function Get-RoleEvents([string]$Start, [string]$End) {   # succeeded role-assignment writes/deletes in the lab RG
    $ev = Get-Json az monitor activity-log list --resource-group $Lab.Rg --start-time $Start --end-time $End `
              --query "[?contains(operationName.value,'roleAssignments') && status.value=='Succeeded']" -o json
    $ev | Sort-Object eventTimestamp | ForEach-Object {
        [pscustomobject]@{ T = Utc $_.eventTimestamp; Op = ($_.operationName.value -split '/')[-1]; Id = $_.properties.entity.Split('/')[-1] } } }
function Short-ArcId([string]$Id) { if ($Id) { '.../' + (($Id -split '/providers/')[-1]) } }
