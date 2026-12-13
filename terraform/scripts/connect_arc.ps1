#Requires -RunAsAdministrator
<#
Gate 2. Connects this server to Azure Arc.
Run it inside the GCP VM, in PowerShell opened as Administrator. Sign-in happens in the browser,
so the script holds no password, secret, or token.

    powershell -ExecutionPolicy Bypass -File .\connect_arc.ps1 -SubscriptionId <id> -TenantId <id>
#>
param(
    [Parameter(Mandatory)] [guid]$SubscriptionId,
    [Parameter(Mandatory)] [guid]$TenantId,
    [string]$ResourceGroup = 'SEIR-ARC-RG',
    [string]$Location = 'eastus',
    [string]$MachineName = 'seir-crosscloud-01'
)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$agent = "$env:ProgramFiles\AzureConnectedMachineAgent\azcmagent.exe"

# Stops the script from connecting a workstation by mistake.
if ($env:COMPUTERNAME -ne $MachineName.Substring(0, [Math]::Min(15, $MachineName.Length))) {
    throw "This computer is $env:COMPUTERNAME, not $MachineName. Run this inside the VM."
}

Write-Host '1. Checking outbound HTTPS'
foreach ($name in 'management.azure.com', 'login.microsoftonline.com') {
    if (-not (Test-NetConnection $name -Port 443 -InformationLevel Quiet)) {
        throw "Cannot reach $name on port 443."
    }
}

if (Test-Path $agent) {
    Write-Host '2. The agent is already installed'
} else {
    Write-Host '2. Downloading and installing the Connected Machine agent'
    $msi = Join-Path $env:TEMP 'AzureConnectedMachineAgent.msi'
    Invoke-WebRequest -Uri 'https://aka.ms/AzureConnectedMachineAgent' -OutFile $msi -UseBasicParsing
    $signature = Get-AuthenticodeSignature $msi
    if ($signature.Status -ne 'Valid' -or $signature.SignerCertificate.Subject -notmatch 'O=Microsoft Corporation') {
        throw 'The installer is not signed by Microsoft. It was not run.'
    }
    $install = Start-Process msiexec.exe -ArgumentList "/i `"$msi`" /qn /norestart" -Wait -PassThru
    if ($install.ExitCode -notin 0, 3010) { throw "The installer failed with exit code $($install.ExitCode)." }
}

$status = (& $agent show -j | ConvertFrom-Json).status
if ($status -eq 'Connected') {
    Write-Host '3. This server is already connected to Azure Arc'
} else {
    Write-Host '3. Checking the Azure endpoints'
    & $agent check --location $Location
    Write-Host '4. Connecting. Sign in when the browser opens.'
    & $agent connect --subscription-id $SubscriptionId --tenant-id $TenantId `
        --resource-group $ResourceGroup --location $Location --resource-name $MachineName
    if ($LASTEXITCODE -ne 0) { throw "azcmagent connect failed with exit code $LASTEXITCODE." }
}

& $agent show 'Agent Status' 'Agent Last Heartbeat'
