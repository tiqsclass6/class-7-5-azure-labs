#Requires -Version 7.0
<#
.SYNOPSIS
    Connect Microsoft Graph with the scopes required by the identity lab.
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'

$requiredScopes = @(
    'User.ReadWrite.All',
    'Group.ReadWrite.All',
    'RoleManagement.ReadWrite.Directory'
)

# Role-definition / role-assignment cmdlets live in Identity.Governance, not DirectoryManagement.
# https://learn.microsoft.com/powershell/module/microsoft.graph.identity.governance/get-mgrolemanagementdirectoryroledefinition
$requiredModules = @(
    'Microsoft.Graph.Authentication',
    'Microsoft.Graph.Users',
    'Microsoft.Graph.Groups',
    'Microsoft.Graph.Identity.Governance'
)
$missingModules = $requiredModules | Where-Object { -not (Get-Module -ListAvailable $_) }
if ($missingModules) {
    Write-Host "Installing Microsoft.Graph for CurrentUser (missing: $($missingModules -join ', '))..."
    Install-Module Microsoft.Graph -Scope CurrentUser -Force
}

foreach ($moduleName in $requiredModules) {
    Import-Module $moduleName
}

Write-Host "Connecting to Microsoft Graph."
Write-Host "On Windows, the sign-in window may be behind this terminal."
Connect-MgGraph -Scopes $requiredScopes -NoWelcome

$context = Get-MgContext
if (-not $context) {
    throw "Get-MgContext returned nothing after Connect-MgGraph."
}

Write-Host "`nGraph context:"
$context | Select-Object Account, TenantId, AuthType, TokenCredentialType, AppName, ContextScope, Environment, PSHostVersion |
    Format-List | Out-Host

Write-Host "Scopes:"
$context.Scopes | Sort-Object | ForEach-Object { Write-Host "  $_" }

$missing = $requiredScopes | Where-Object { $context.Scopes -notcontains $_ }
if ($missing) {
    throw "Missing required scopes: $($missing -join ', '). Re-run this script and consent when prompted."
}

$requiredCommands = @(
    'Get-MgUser',
    'New-MgUser',
    'Get-MgGroup',
    'New-MgGroup',
    'Get-MgGroupMember',
    'New-MgGroupMemberByRef',
    'Get-MgRoleManagementDirectoryRoleDefinition',
    'New-MgRoleManagementDirectoryRoleAssignment',
    'Get-MgRoleManagementDirectoryRoleAssignment'
)
$missingCommands = $requiredCommands | Where-Object { -not (Get-Command $_ -ErrorAction SilentlyContinue) }
if ($missingCommands) {
    throw "Graph cmdlets not available: $($missingCommands -join ', '). Import Microsoft.Graph.Identity.Governance and retry."
}

Write-Host "`nRequired scopes are present."
