#Requires -Version 7.0
<#
.SYNOPSIS
    Part A final connectivity test for Azure Lab 1.
.DESCRIPTION
    Prints PowerShell version, Az context, and resource groups.
    Run from pwsh rather than Windows PowerShell 5.1.
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'

function Assert-AzPrereqs {
    $modules = @('Az.Accounts', 'Az.Resources')
    $missingModules = $modules | Where-Object { -not (Get-Module -ListAvailable $_) }
    if ($missingModules) {
        throw "Missing Az modules in this PowerShell edition: $($missingModules -join ', '). Use pwsh, then Install-Module Az -Scope CurrentUser."
    }

    Import-Module Az.Accounts
    Import-Module Az.Resources

    $commands = @('Get-AzContext', 'Get-AzSubscription', 'Get-AzResourceGroup')
    $missingCommands = $commands | Where-Object { -not (Get-Command $_ -ErrorAction SilentlyContinue) }
    if ($missingCommands) {
        throw "Required Az commands not available: $($missingCommands -join ', ')."
    }
}

Write-Host "=== AZURE POWERSHELL CONNECTIVITY TEST ==="

Write-Host "`nPOWERSHELL VERSION:"
$PSVersionTable.PSVersion | Format-Table -AutoSize | Out-Host

Write-Host "`nEXECUTABLE:"
(Get-Process -Id $PID).Path

Assert-AzPrereqs

Write-Host "`nAZURE CONTEXT:"
$context = Get-AzContext
if (-not $context) {
    throw "No Az context. Run Connect-AzLab.ps1 first."
}
$context | Format-List | Out-Host

Write-Host "`nRESOURCE GROUP TEST:"
Get-AzResourceGroup | Format-Table -AutoSize | Out-Host

Write-Host "`n=== TEST COMPLETE ==="
