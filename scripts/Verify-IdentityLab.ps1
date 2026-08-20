#Requires -Version 7.0
<#
.SYNOPSIS
    Four-section independent verification of the identity lab.
.DESCRIPTION
    Displays user, group, membership, and role assignment as separate tables,
    then asserts all four required states. Throws on failure.
.PARAMETER TenantDomain
    Entra tenant domain used to derive chewbacca@<domain> when the session
    does not already contain $Chewbacca.
.PARAMETER UserPrincipalName
    Explicit Chewbacca UPN. Overrides TenantDomain when both are passed.
.PARAMETER GroupDisplayName
    Group display name to look up when $GCPAdmins is not in the session.
.PARAMETER GroupId
    Exact group object ID. Prefer this over display-name lookup.
#>
[CmdletBinding()]
param(
    [Parameter()]
    [string]$TenantDomain,

    [Parameter()]
    [string]$UserPrincipalName,

    [Parameter()]
    [string]$GroupDisplayName = 'GCP_Admins',

    [Parameter()]
    [string]$GroupId
)

$ErrorActionPreference = 'Stop'

function Get-UniqueGroupByDisplayName {
    param([Parameter(Mandatory)][string]$Name)

    $groups = @(Get-MgGroup -Filter "displayName eq '$Name'")
    if ($groups.Count -eq 0) {
        return $null
    }
    if ($groups.Count -gt 1) {
        throw "Found $($groups.Count) groups named '$Name'. Pass -GroupId to target one object. Display names are not unique identifiers."
    }
    return $groups[0]
}

if (-not (Get-MgContext)) {
    throw "Not connected to Microsoft Graph. Run Connect-LabGraph.ps1 first."
}

if (-not $Chewbacca) {
    $Chewbacca = Get-Variable -Name Chewbacca -Scope Global -ValueOnly -ErrorAction SilentlyContinue
}

if (-not $GCPAdmins) {
    $GCPAdmins = Get-Variable -Name GCPAdmins -Scope Global -ValueOnly -ErrorAction SilentlyContinue
}

if (-not $Chewbacca) {
    if (-not $UserPrincipalName -and $TenantDomain) {
        $UserPrincipalName = "chewbacca@$TenantDomain"
    }
    if (-not $UserPrincipalName) {
        throw "No `$Chewbacca in this session. Pass -TenantDomain YOURTENANT.onmicrosoft.com or -UserPrincipalName chewbacca@YOURTENANT.onmicrosoft.com"
    }
    $Chewbacca = Get-MgUser -UserId $UserPrincipalName
}

if (-not $GCPAdmins) {
    if ($GroupId) {
        $GCPAdmins = Get-MgGroup -GroupId $GroupId
    }
    else {
        $GCPAdmins = Get-UniqueGroupByDisplayName -Name $GroupDisplayName
        if (-not $GCPAdmins) {
            throw "Group $GroupDisplayName was not found."
        }
    }
}

$user = Get-MgUser -UserId $Chewbacca.Id
$group = Get-MgGroup -GroupId $GCPAdmins.Id
$member = Get-MgGroupMember -GroupId $GCPAdmins.Id |
    Where-Object { $_.Id -eq $Chewbacca.Id }
$roleRows = @(
    Get-MgRoleManagementDirectoryRoleAssignment `
        -Filter "principalId eq '$($GCPAdmins.Id)'" `
        -ExpandProperty RoleDefinition |
        Select-Object PrincipalId, DirectoryScopeId, @{
            Name       = 'Role'
            Expression = { $_.RoleDefinition.DisplayName }
        }
)

Write-Host "=== FINAL LAB VERIFICATION ==="

Write-Host "`nUSER"
$user | Select-Object DisplayName, UserPrincipalName, Id | Format-Table -AutoSize | Out-Host

Write-Host "`nGROUP"
$group | Select-Object DisplayName, Id, IsAssignableToRole | Format-Table -AutoSize | Out-Host

Write-Host "`nGROUP MEMBERSHIP"
$member | Select-Object Id, DeletedDateTime | Format-Table -AutoSize | Out-Host

Write-Host "`nROLE ASSIGNMENTS"
$roleRows | Format-Table -AutoSize | Out-Host

$failures = @()
if ($user.DisplayName -ne 'Chewbacca') {
    $failures += "USER: expected DisplayName Chewbacca, got '$($user.DisplayName)'."
}
if (-not $user.Id) {
    $failures += "USER: object Id is missing."
}
if ($group.DisplayName -ne $GroupDisplayName) {
    $failures += "GROUP: expected DisplayName $GroupDisplayName, got '$($group.DisplayName)'."
}
if ($group.IsAssignableToRole -ne $true) {
    $failures += "GROUP: IsAssignableToRole is not True."
}
if (-not $member) {
    $failures += "MEMBERSHIP: Chewbacca is not a member of $GroupDisplayName."
}
$globalAdmin = $roleRows | Where-Object {
    $_.Role -eq 'Global Administrator' -and $_.DirectoryScopeId -eq '/'
}
if (-not $globalAdmin) {
    $failures += "ROLE: $GroupDisplayName does not have Global Administrator at directory scope '/'."
}

if ($failures) {
    $failures | ForEach-Object { Write-Host $_ }
    throw "FINAL VERIFICATION: FAIL"
}

Write-Host "FINAL VERIFICATION: PASS"
