#Requires -Version 7.0
<#
.SYNOPSIS
    Sign in to Azure, select a subscription, and query resource groups.
.PARAMETER SubscriptionId
    Subscription GUID or display name. If omitted, the context selected by
    Connect-AzAccount is retained. Visible subscriptions are listed so the
    script can be rerun with -SubscriptionId if a different one is required.
#>
[CmdletBinding()]
param(
    [Parameter()]
    [string]$SubscriptionId
)

$ErrorActionPreference = 'Stop'

function Assert-AzPrereqs {
    $modules = @('Az.Accounts', 'Az.Resources')
    $missingModules = $modules | Where-Object { -not (Get-Module -ListAvailable $_) }
    if ($missingModules) {
        Write-Host "Installing Az module for CurrentUser (missing: $($missingModules -join ', '))..."
        Install-Module -Name Az -Repository PSGallery -Scope CurrentUser -Force
    }

    Import-Module Az.Accounts
    Import-Module Az.Resources

    $commands = @('Connect-AzAccount', 'Get-AzContext', 'Get-AzSubscription', 'Set-AzContext', 'Get-AzResourceGroup')
    $missingCommands = $commands | Where-Object { -not (Get-Command $_ -ErrorAction SilentlyContinue) }
    if ($missingCommands) {
        throw "Required Az commands not available: $($missingCommands -join ', ')."
    }
}

Assert-AzPrereqs

Write-Host "Connecting to Azure. Complete the browser / WAM prompt if it appears."
Write-Host "If the window is hidden, Alt-Tab to it, or rerun with -UseDeviceAuthentication in Connect-AzAccount."
Connect-AzAccount | Out-Null

Write-Host "`nCurrent context:"
Get-AzContext | Format-List | Out-Host

Write-Host "`nSubscriptions this account can see:"
Get-AzSubscription | Format-Table Name, Id, State, TenantId -AutoSize | Out-Host

if ($SubscriptionId) {
    Write-Host "Setting context to subscription '$SubscriptionId'..."
    Set-AzContext -Subscription $SubscriptionId | Out-Null
}

Write-Host "`nActive context:"
Get-AzContext | Format-List | Out-Host

Write-Host "`nResource groups:"
Get-AzResourceGroup | Format-Table ResourceGroupName, Location, ProvisioningState -AutoSize | Out-Host
