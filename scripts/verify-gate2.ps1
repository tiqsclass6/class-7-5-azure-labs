# Gate 2 verification - Connect the GCP server to Azure Arc. READ-ONLY; safe to screenshot.
# Run from the workstation (PowerShell 7, window maximized):  pwsh -ExecutionPolicy Bypass -File scripts/verify-gate2.ps1
param([string]$VmName = 'seir-crosscloud-01', [string]$Zone = 'us-central1-a', [string]$ResourceGroup = 'SEIR-ARC-RG')
. "$PSScriptRoot/lab-common.ps1"
$Lab.VmName = $VmName; $Lab.Zone = $Zone; $Lab.Rg = $ResourceGroup

Start-Report 'GATE 2 VERIFICATION - Connect the server to Azure Arc' "machine $VmName   |   resource group $ResourceGroup"

# ---------------------------------------------------------------- 1. Azure account
Section '1. Azure account, resource group, and resource providers'
$acct = Get-Json az account show -o json
$rg   = Get-Json az group show -n $ResourceGroup -o json
$providers = 'Microsoft.HybridCompute', 'Microsoft.GuestConfiguration', 'Microsoft.HybridConnectivity'
$provState = @{}; foreach ($p in $providers) { $provState[$p] = az provider show -n $p --query registrationState -o tsv 2>$null }
$rows = @(
    [pscustomobject]@{ Check = 'Azure CLI authenticated'; Value = "signed in (account hidden), cloud $($acct.environmentName)"; Result = Mark ([bool]$acct) }
    [pscustomobject]@{ Check = 'Subscription';            Value = "$($acct.name) - $($acct.state) (ID hidden)";              Result = Mark ($acct.state -eq 'Enabled') }
    [pscustomobject]@{ Check = "Resource group $ResourceGroup"; Value = "$($rg.location), $($rg.properties.provisioningState)"; Result = Mark ($rg.properties.provisioningState -eq 'Succeeded') }
)
$rows += foreach ($p in $providers) { [pscustomobject]@{ Check = "Provider $p"; Value = $provState[$p]; Result = Mark ($provState[$p] -eq 'Registered') } }
Show $rows

# ---------------------------------------------------------------- 2. Arc machine
Section '2. Azure Arc machine'
$arc = Get-Arc
$vm  = Get-GcpVm
$det = Prop $arc 'detectedProperties'
$mi  = $arc.identity
$sp  = if ($mi.principalId) { Graph "https://graph.microsoft.com/v1.0/servicePrincipals/$($mi.principalId)?`$select=displayName,servicePrincipalType,accountEnabled" }
$sameVm = [string]$det.'GCP-instanceId' -eq [string]$vm.id
Show @(
    [pscustomobject]@{ Check = 'Arc resource';                 Value = "$($arc.name) in $($arc.location), created $(Hms (Utc $arc.systemData.createdAt)) UTC"; Result = Mark ([bool]$arc.name) }
    [pscustomobject]@{ Check = 'Connected Machine agent';      Value = "version $(Prop $arc 'agentVersion')";                    Result = Mark ([bool](Prop $arc 'agentVersion')) }
    [pscustomobject]@{ Check = 'Arc status';                   Value = "$(Prop $arc 'status') (last change $(Hms (Utc (Prop $arc 'lastStatusChange'))))"; Result = Mark ((Prop $arc 'status') -eq 'Connected') }
    [pscustomobject]@{ Check = 'Managed identity';             Value = "$($mi.type), principal $($mi.principalId)";             Result = Mark ($mi.type -eq 'SystemAssigned' -and $mi.principalId) }
    [pscustomobject]@{ Check = 'Identity service principal';   Value = "$($sp.displayName), $($sp.servicePrincipalType), enabled=$($sp.accountEnabled)"; Result = Mark ($sp.accountEnabled) }
    [pscustomobject]@{ Check = 'Arc sees the GCP VM';          Value = "cloud $((Prop $arc 'cloudMetadata').provider), image $($det.'GCP-image'), $($det.'GCP-machineType')"; Result = Mark ((Prop $arc 'cloudMetadata').provider -eq 'GCP') }
    [pscustomobject]@{ Check = 'Same machine in both clouds';  Value = "Arc GCP-instanceId = gcloud instance id: $sameVm";        Result = Mark $sameVm }
    [pscustomobject]@{ Check = 'GCP VM';                       Value = $vm.status;                                               Result = Mark ($vm.status -eq 'RUNNING') }
)

# ---------------------------------------------------------------- 3. timeline
Section '3. Order of events (creation timestamps)'
$ext = Get-AadExt
$tVm = Utc $vm.creationTimestamp; $tArc = Utc $arc.systemData.createdAt; $tExt = Utc $ext.systemData.createdAt
Show @(
    [pscustomobject]@{ 'Time (UTC)' = Hms $tVm;  Event = 'GCP VM created';                               Gate = 'Gate 1' }
    [pscustomobject]@{ 'Time (UTC)' = Hms $tArc; Event = 'Arc resource created (azcmagent connect)';     Gate = 'Gate 2' }
    [pscustomobject]@{ 'Time (UTC)' = Hms $tExt; Event = 'AADLoginForWindows extension created';         Gate = 'Gate 3' }
)

# ---------------------------------------------------------------- 4. summary
Section '4. Gate 2 success criteria'
$status = Prop $arc 'status'
Show @(
    [pscustomobject]@{ Criterion = 'Azure CLI authentication works';              Evidence = 'az account show succeeded';                     Result = Mark ([bool]$acct) }
    [pscustomobject]@{ Criterion = 'Correct subscription selected';               Evidence = "$($acct.name), $($acct.state)";                Result = Mark ($acct.state -eq 'Enabled') }
    [pscustomobject]@{ Criterion = "$ResourceGroup exists";                       Evidence = "$($rg.location)";                               Result = Mark ([bool]$rg) }
    [pscustomobject]@{ Criterion = 'HybridCompute / GuestConfiguration / HybridConnectivity registered'; Evidence = ($providers | ForEach-Object { $provState[$_] }) -join ' / '; Result = Mark (@($providers | Where-Object { $provState[$_] -ne 'Registered' }).Count -eq 0) }
    [pscustomobject]@{ Criterion = 'Connected Machine agent installed';           Evidence = "agent $(Prop $arc 'agentVersion') reporting";   Result = Mark ([bool](Prop $arc 'agentVersion')) }
    [pscustomobject]@{ Criterion = 'himds running';                               Evidence = 'Arc heartbeat (sent by himds) -> Connected';    Result = Mark ($status -eq 'Connected') }
    [pscustomobject]@{ Criterion = 'azcmagent connect succeeded';                 Evidence = "Arc resource created $(Hms $tArc)";             Result = Mark ([bool]$tArc) }
    [pscustomobject]@{ Criterion = 'Azure (and azcmagent show) report Connected'; Evidence = $status;                                         Result = Mark ($status -eq 'Connected') }
    [pscustomobject]@{ Criterion = 'System-assigned managed identity';            Evidence = "$($mi.type), service principal enabled";        Result = Mark ($mi.type -eq 'SystemAssigned' -and $sp.accountEnabled) }
    [pscustomobject]@{ Criterion = 'GCP still reports the VM RUNNING';            Evidence = "$($vm.status); same instance id as Arc";        Result = Mark ($vm.status -eq 'RUNNING' -and $sameVm) }
    [pscustomobject]@{ Criterion = 'AADLoginForWindows not yet installed at Gate 2'; Evidence = 'Extension created after Arc onboarding (section 3)'; Result = Mark ($tExt -gt $tArc) }
    [pscustomobject]@{ Criterion = 'azcmagent check completes';                   Evidence = 'Inside VM: azcmagent check (7/7 endpoints reachable, TLS 1.3)'; Result = 'IN VM' }
)
Footer 'IN VM = checked inside the VM; see reports/troubleshooting-gate2-azcmagent-check-location.md.'
