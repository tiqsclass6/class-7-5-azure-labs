# Gate 3 verification - Entra device identity (AADLoginForWindows). READ-ONLY; safe to screenshot.
# Run from the workstation (PowerShell 7, window maximized):  pwsh -ExecutionPolicy Bypass -File scripts/verify-gate3.ps1
param([string]$VmName = 'seir-crosscloud-01', [string]$Zone = 'us-central1-a', [string]$ResourceGroup = 'SEIR-ARC-RG')
. "$PSScriptRoot/lab-common.ps1"
$Lab.VmName = $VmName; $Lab.Zone = $Zone; $Lab.Rg = $ResourceGroup

Start-Report 'GATE 3 VERIFICATION - Entra device identity' "machine $VmName   |   extension AADLoginForWindows"

# ---------------------------------------------------------------- 1. foundation
Section '1. Foundation from Gates 1-2 (live)'
$vm  = Get-GcpVm
$arc = Get-Arc
$mi  = $arc.identity
Show @(
    [pscustomobject]@{ Check = 'GCP VM';           Value = $vm.status;                                   Result = Mark ($vm.status -eq 'RUNNING') }
    [pscustomobject]@{ Check = 'Azure Arc';        Value = Prop $arc 'status';                           Result = Mark ((Prop $arc 'status') -eq 'Connected') }
    [pscustomobject]@{ Check = 'Managed identity'; Value = "$($mi.type), principal $($mi.principalId)";  Result = Mark ($mi.type -eq 'SystemAssigned') }
)

# ---------------------------------------------------------------- 2. extension
Section '2. AADLoginForWindows extension'
$ext = Get-AadExt
$extState = Prop $ext 'provisioningState'
$all = @(Get-Json az connectedmachine extension list -g $ResourceGroup --machine-name $VmName -o json)
Show @(
    [pscustomobject]@{ Check = 'Installed';          Value = "$($ext.name), publisher $(Prop $ext 'publisher')";             Result = Mark ($ext.name -eq 'AADLoginForWindows') }
    [pscustomobject]@{ Check = 'Version';            Value = Prop $ext 'typeHandlerVersion';                                 Result = Mark ([bool](Prop $ext 'typeHandlerVersion')) }
    [pscustomobject]@{ Check = 'Provisioning state'; Value = $extState;                                                     Result = Mark ($extState -eq 'Succeeded') }
    [pscustomobject]@{ Check = 'Created';            Value = "$(Hms (Utc $ext.systemData.createdAt)) UTC";                   Result = Mark ([bool]$ext.systemData.createdAt) }
    [pscustomobject]@{ Check = 'All extensions on the machine'; Value = (($all | ForEach-Object name) -join ', ');            Result = Mark ($all.Count -ge 1) }
)

# ---------------------------------------------------------------- 3. Entra device
Section '3. Device object in Microsoft Entra'
$dev = Get-Device
Show @(
    [pscustomobject]@{ Check = 'Device exists';    Value = "$($dev.displayName), $($dev.operatingSystem)";              Result = Mark ([bool]$dev) }
    [pscustomobject]@{ Check = 'Device ID';        Value = $dev.deviceId;                                              Result = Mark ([bool]$dev.deviceId) }
    [pscustomobject]@{ Check = 'Join type';        Value = "trustType $($dev.trustType) (= Microsoft Entra joined)";    Result = Mark ($dev.trustType -eq 'AzureAd') }
    [pscustomobject]@{ Check = 'Enabled';          Value = $dev.accountEnabled;                                        Result = Mark ($dev.accountEnabled) }
    [pscustomobject]@{ Check = 'Registered';       Value = "$(Hms (Utc $dev.registrationDateTime)) UTC";                Result = Mark ([bool]$dev.registrationDateTime) }
)

# ---------------------------------------------------------------- 4. no login role yet
Section '4. No human login role existed at Gate 3 (timeline)'
$roleEvents = @(Get-RoleEvents '2026-11-09T00:00:00Z' ((Get-Date).ToUniversalTime().ToString('s') + 'Z'))
$firstRole = ($roleEvents | Where-Object Op -eq 'write' | Select-Object -First 1).T
$tExt = Utc $ext.systemData.createdAt; $tDev = Utc $dev.registrationDateTime
Show @(
    [pscustomobject]@{ 'Time (UTC)' = Hms $tExt;      Event = 'AADLoginForWindows created';                Gate = 'Gate 3' }
    [pscustomobject]@{ 'Time (UTC)' = Hms $tDev;      Event = 'Device registered in Microsoft Entra';      Gate = 'Gate 3' }
    [pscustomobject]@{ 'Time (UTC)' = Hms $firstRole; Event = 'First role assignment on the Arc machine';  Gate = 'Gate 5' }
)

# ---------------------------------------------------------------- 5. summary
Section '5. Gate 3 success criteria'
Show @(
    [pscustomobject]@{ Criterion = 'GCP VM RUNNING; Arc Connected; system-assigned identity'; Evidence = "$($vm.status) / $(Prop $arc 'status') / $($mi.type)"; Result = Mark ($vm.status -eq 'RUNNING' -and (Prop $arc 'status') -eq 'Connected' -and $mi.type -eq 'SystemAssigned') }
    [pscustomobject]@{ Criterion = 'Microsoft auth endpoints reachable over HTTPS';  Evidence = 'Device registered with Entra from the VM';      Result = Mark ([bool]$dev) }
    [pscustomobject]@{ Criterion = 'AADLoginForWindows installed and Succeeded';     Evidence = "$extState, version $(Prop $ext 'typeHandlerVersion')"; Result = Mark ($extState -eq 'Succeeded') }
    [pscustomobject]@{ Criterion = 'Device ID exists; device appears in Entra';      Evidence = "$($dev.deviceId), $($dev.trustType)";          Result = Mark ($dev.deviceId -and $dev.trustType -eq 'AzureAd') }
    [pscustomobject]@{ Criterion = 'No human login role assigned yet at Gate 3';     Evidence = 'First role assignment came after the device (section 4)'; Result = Mark ($firstRole -and $tDev -and $firstRole -gt $tDev) }
    [pscustomobject]@{ Criterion = 'dsregcmd /status -> AzureAdJoined : YES';         Evidence = 'Inside VM: same DeviceId, DeviceAuthStatus SUCCESS'; Result = 'IN VM' }
    [pscustomobject]@{ Criterion = 'Arc metadata endpoint (HIMDS) responds locally'; Evidence = 'Inside VM: Invoke-WebRequest http://localhost:40342/...'; Result = 'IN VM' }
)
Footer 'IN VM = checked inside the VM (dsregcmd /status, HIMDS), not from the workstation.'
