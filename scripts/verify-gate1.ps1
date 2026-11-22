# Gate 1 verification - GCP Windows Server VM. READ-ONLY; safe to screenshot (no IPs, no account names).
# Run from the workstation (PowerShell 7, window maximized):  pwsh -ExecutionPolicy Bypass -File scripts/verify-gate1.ps1
# Requires gcloud logged in; az logged in is used for the Arc-based checks (OS, outbound HTTPS, onboarding order).
param([string]$VmName = 'seir-crosscloud-01', [string]$Zone = 'us-central1-a', [int]$RdpTimeoutSec = 5)
. "$PSScriptRoot/lab-common.ps1"
$Lab.VmName = $VmName; $Lab.Zone = $Zone

Start-Report 'GATE 1 VERIFICATION - Deploy the GCP Windows Server' "machine $VmName   |   zone $Zone"

# ---------------------------------------------------------------- 1. GCP account and project
Section '1. GCP account, project, and APIs'
$acct    = @(gcloud auth list --filter=status:ACTIVE --format='value(account)' 2>$null).Count
$project = gcloud config get-value project 2>$null
$compute = gcloud services list --enabled --filter='config.name=compute.googleapis.com' --format='value(config.name)' 2>$null
$image   = gcloud compute images describe-from-family windows-2025 --project=windows-cloud --format='value(name)' 2>$null
Show @(
    [pscustomobject]@{ Check = 'gcloud authenticated';           Value = "$acct active account (name hidden)";   Result = Mark ($acct -ge 1) }
    [pscustomobject]@{ Check = 'Active project';                 Value = $project;                                Result = Mark ([bool]$project) }
    [pscustomobject]@{ Check = 'Compute Engine API';             Value = $(if ($compute) { 'enabled' } else { 'NOT enabled' }); Result = Mark ([bool]$compute) }
    [pscustomobject]@{ Check = 'Windows Server 2025 image';      Value = "windows-cloud / family windows-2025 -> $image"; Result = Mark ([bool]$image) }
)

# ---------------------------------------------------------------- 2. VM
Section '2. Virtual machine'
$vm  = Get-GcpVm
$arc = Get-Arc
$nic = $vm.networkInterfaces[0]
$extIp = $nic.accessConfigs[0].natIP
$license = ($vm.disks[0].licenses | ForEach-Object { ($_ -split '/')[-1] }) -join ', '
$det = Prop $arc 'detectedProperties'
Show @(
    [pscustomobject]@{ Check = 'VM exists';            Value = "$($vm.name), $($vm.machineType.Split('/')[-1]), created $(Hms (Utc $vm.creationTimestamp)) UTC"; Result = Mark ([bool]$vm.name) }
    [pscustomobject]@{ Check = 'VM status';            Value = $vm.status;                                                   Result = Mark ($vm.status -eq 'RUNNING') }
    [pscustomobject]@{ Check = 'Network';              Value = "network $($nic.network.Split('/')[-1]); internal + external IP assigned (hidden)"; Result = Mark ([bool]$extIp) }
    [pscustomobject]@{ Check = 'Network tag';          Value = ($vm.tags.items -join ', ');                                  Result = Mark ($vm.tags.items -contains $Lab.RdpTag) }
    [pscustomobject]@{ Check = 'Boot disk license';    Value = $license;                                                     Result = Mark ($license -match 'windows-server-2025') }
    [pscustomobject]@{ Check = 'Windows Server 2025 (reported by OS via Arc)'; Value = "$(Prop $arc 'osSku') $(Prop $arc 'osVersion')"; Result = Mark ((Prop $arc 'osSku') -match '2025') }
)

# ---------------------------------------------------------------- 3. RDP exposure
Section '3. RDP exposure - every enabled ingress rule that allows TCP 3389'
$rules = Get-Json gcloud compute firewall-rules list --format=json
$net = $nic.network
function Allows3389($r) {
    foreach ($a in $r.allowed) {
        if ($a.IPProtocol -eq 'all') { return $true }
        if ($a.IPProtocol -ne 'tcp') { continue }
        if (-not $a.ports) { return $true }
        foreach ($p in $a.ports) { $lo, $hi = $p -split '-'; if (-not $hi) { $hi = $lo }; if (3389 -ge [int]$lo -and 3389 -le [int]$hi) { return $true } }
    }
    $false
}
function AppliesToVm($r) { (-not $r.targetTags -and -not $r.targetServiceAccounts) -or @($r.targetTags | Where-Object { $vm.tags.items -contains $_ }).Count -gt 0 }
function SourceText($ranges) {
    ($ranges | ForEach-Object { if ($_ -eq '0.0.0.0/0') { '0.0.0.0/0 (Internet)' } elseif ($_ -match '^(10\.|192\.168\.|172\.(1[6-9]|2\d|3[01])\.)') { "$_ (private)" } elseif ($_ -match '/32$') { '1 address (/32, hidden)' } else { "range /$(($_ -split '/')[-1]) (hidden)" } }) -join ', ' }
$rdpRules = $rules | Where-Object { $_.network -eq $net -and $_.direction -eq 'INGRESS' -and (Allows3389 $_) } | Sort-Object name
$worldOpen = @($rdpRules | Where-Object { -not $_.disabled -and (AppliesToVm $_) -and $_.sourceRanges -contains '0.0.0.0/0' })
Show ($rdpRules | ForEach-Object {
    $applies = AppliesToVm $_
    $state = if ($_.disabled) { 'disabled' } else { 'ENABLED' }
    [pscustomobject]@{
        Rule      = $_.name
        State     = $state
        Source    = SourceText $_.sourceRanges
        Targets   = if ($_.targetTags) { 'tag ' + ($_.targetTags -join ',') } else { 'all instances' }
        'Applies to VM' = $applies
        Result    = if ($_.disabled) { 'PASS (inactive)' } elseif ($applies -and $_.sourceRanges -contains '0.0.0.0/0') { 'FAIL (world-open)' } else { 'PASS' }
    }
})
$seir = $rdpRules | Where-Object name -eq $Lab.RdpRule
$restricted = $seir -and -not $seir.disabled -and @($seir.sourceRanges | Where-Object { $_ -notmatch '/32$' }).Count -eq 0

# TCP 3389 from this workstation (IP not printed)
$tcpOk = $false
try { $c = [Net.Sockets.TcpClient]::new(); $tcpOk = $c.ConnectAsync($extIp, 3389).Wait($RdpTimeoutSec * 1000) -and $c.Connected; $c.Dispose() } catch {}

# ---------------------------------------------------------------- 4. onboarding order
Section '4. Gate 1 came before Azure Arc (creation timestamps)'
$vmCreated  = Utc $vm.creationTimestamp
$arcCreated = Utc $arc.systemData.createdAt
Show @(
    [pscustomobject]@{ Event = 'GCP VM created';              'Time (UTC)' = Hms $vmCreated }
    [pscustomobject]@{ Event = 'Azure Arc resource created';  'Time (UTC)' = Hms $arcCreated }
)
$arcLater = $vmCreated -and $arcCreated -and $arcCreated -gt $vmCreated

# ---------------------------------------------------------------- 5. summary
Section '5. Gate 1 success criteria'
$lastBeat = Utc (Prop $arc 'lastStatusChange')
Show @(
    [pscustomobject]@{ Criterion = 'gcloud authentication works';          Evidence = 'Active account present';                         Result = Mark ($acct -ge 1) }
    [pscustomobject]@{ Criterion = 'Correct GCP project selected';         Evidence = $project;                                          Result = Mark ([bool]$project) }
    [pscustomobject]@{ Criterion = 'Compute Engine enabled';               Evidence = 'compute.googleapis.com';                          Result = Mark ([bool]$compute) }
    [pscustomobject]@{ Criterion = 'Windows Server 2025 image available';  Evidence = $image;                                            Result = Mark ([bool]$image) }
    [pscustomobject]@{ Criterion = 'VM exists and is RUNNING';             Evidence = "$($vm.name) $($vm.status)";                       Result = Mark ($vm.status -eq 'RUNNING') }
    [pscustomobject]@{ Criterion = 'VM has network connectivity';          Evidence = 'External IP assigned; Arc agent reaching Azure';  Result = Mark ($extIp -and (Prop $arc 'status') -eq 'Connected') }
    [pscustomobject]@{ Criterion = 'RDP restricted to the student IP';     Evidence = "$($Lab.RdpRule) = /32 only; world-open RDP rules = $($worldOpen.Count)"; Result = Mark ($restricted -and $worldOpen.Count -eq 0) }
    [pscustomobject]@{ Criterion = 'TCP 3389 reachable from workstation';  Evidence = "TCP connect within $RdpTimeoutSec s";              Result = Mark $tcpOk }
    [pscustomobject]@{ Criterion = 'Windows Server 2025 confirmed';        Evidence = "$license; OS reports $(Prop $arc 'osSku')";       Result = Mark ((Prop $arc 'osSku') -match '2025') }
    [pscustomobject]@{ Criterion = 'Outbound HTTPS to Azure works';        Evidence = "Arc agent Connected (TLS to Azure), last change $(Hms $lastBeat)"; Result = Mark ((Prop $arc 'status') -eq 'Connected') }
    [pscustomobject]@{ Criterion = 'Azure Arc not yet installed at Gate 1'; Evidence = 'Arc resource created after the VM (section 4)';  Result = Mark $arcLater }
    [pscustomobject]@{ Criterion = 'seir-local-admin exists; student can RDP'; Evidence = 'Inside VM: Get-LocalUser seir-local-admin';   Result = 'IN VM' }
)
Footer 'IN VM = checked inside the VM (signed in as seir-local-admin over RDP), not from the workstation.'
