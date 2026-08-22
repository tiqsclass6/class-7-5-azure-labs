#Requires -Version 7.0
<#
.SYNOPSIS
    Create Chewbacca, GCP_Admins, assign Global Administrator to the group,
    and add Chewbacca as a member.
.PARAMETER TenantDomain
    Entra tenant domain, for example contoso.onmicrosoft.com.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string]$TenantDomain,

    [Parameter()]
    [string]$DisplayName = 'Chewbacca',

    [Parameter()]
    [string]$MailNickname = 'chewbacca',

    [Parameter()]
    [string]$GroupDisplayName = 'GCP_Admins',

    [Parameter()]
    [string]$GroupMailNickname = 'GCPAdmins'
)

$ErrorActionPreference = 'Stop'

function Assert-GraphContext {
    $context = Get-MgContext
    if (-not $context) {
        throw "Not connected to Microsoft Graph. Run Connect-LabGraph.ps1 first."
    }
}

function Get-UserByUpn {
    param([string]$Upn)
    Get-MgUser -Filter "userPrincipalName eq '$Upn'" -ErrorAction SilentlyContinue
}

function Get-UniqueGroupByDisplayName {
    param([Parameter(Mandatory)][string]$Name)

    $groups = @(Get-MgGroup -Filter "displayName eq '$Name'" -ErrorAction SilentlyContinue)
    if ($groups.Count -eq 0) {
        return $null
    }
    if ($groups.Count -gt 1) {
        throw "Found $($groups.Count) groups named '$Name'. Pass a unique object or clean up duplicates. Display names are not unique identifiers."
    }
    return $groups[0]
}

if ($TenantDomain -match '^(YOURTENANT|yourtenant)\.onmicrosoft\.com$') {
    throw "Replace YOURTENANT with your real Entra tenant domain (the part after @ in your lab UPN)."
}

Assert-GraphContext

$ChewbaccaUPN = "chewbacca@$TenantDomain"
Write-Host "Chewbacca UPN will be: $ChewbaccaUPN"

$script:Chewbacca = Get-UserByUpn -Upn $ChewbaccaUPN
if ($Chewbacca) {
    Write-Host "Chewbacca already exists. Reusing Id $($Chewbacca.Id)"
}
else {
    $InitialPassword = Read-Host "Enter a temporary password for Chewbacca" -MaskInput
    if ([string]::IsNullOrWhiteSpace($InitialPassword)) {
        throw "A temporary password is required."
    }
    $passwordText = [string]$InitialPassword
    if ($passwordText -match '(?i)chewbacca') {
        throw "Entra rejects passwords that contain the username (chewbacca). Choose a different temporary password."
    }

    $UserParams = @{
        accountEnabled    = $true
        displayName       = $DisplayName
        mailNickname      = $MailNickname
        userPrincipalName = $ChewbaccaUPN
        passwordProfile   = @{
            forceChangePasswordNextSignIn = $true
            password                      = $InitialPassword
        }
    }

    Write-Host "Creating user $DisplayName..."
    $script:Chewbacca = New-MgUser -BodyParameter $UserParams
    if (-not $Chewbacca -or [string]::IsNullOrWhiteSpace($Chewbacca.Id)) {
        throw "New-MgUser did not return a user Id. Chewbacca was not created."
    }
}

Write-Host "`nUSER"
Get-MgUser -UserId $Chewbacca.Id |
    Select-Object DisplayName, UserPrincipalName, Id |
    Format-Table -AutoSize | Out-Host

$script:GCPAdmins = Get-UniqueGroupByDisplayName -Name $GroupDisplayName
if ($GCPAdmins) {
    $script:GCPAdmins = Get-MgGroup -GroupId $GCPAdmins.Id
    if ($GCPAdmins.IsAssignableToRole -ne $true) {
        throw "Existing group '$GroupDisplayName' is not role-assignable. Remove it and recreate it with isAssignableToRole = `$true."
    }
    Write-Host "Group $GroupDisplayName already exists and is role-assignable. Reusing Id $($GCPAdmins.Id)"
}
else {
    $GroupParams = @{
        displayName        = $GroupDisplayName
        description        = 'SEIR PowerShell lab administrator group'
        mailEnabled        = $false
        mailNickname       = $GroupMailNickname
        securityEnabled    = $true
        isAssignableToRole = $true
    }

    Write-Host "Creating role-assignable group $GroupDisplayName..."
    $script:GCPAdmins = New-MgGroup -BodyParameter $GroupParams
}

Write-Host "`nGROUP"
Get-MgGroup -GroupId $GCPAdmins.Id |
    Select-Object DisplayName, Id, IsAssignableToRole |
    Format-Table -AutoSize | Out-Host

$script:GlobalAdminRole = Get-MgRoleManagementDirectoryRoleDefinition `
    -Filter "displayName eq 'Global Administrator'"

if (-not $GlobalAdminRole) {
    throw "Could not find the Global Administrator role definition."
}

Write-Host "Global Administrator role definition Id: $($GlobalAdminRole.Id)"

$existingAssignment = Get-MgRoleManagementDirectoryRoleAssignment `
    -Filter "principalId eq '$($GCPAdmins.Id)'" |
    Where-Object {
        $_.RoleDefinitionId -eq $GlobalAdminRole.Id -and
        $_.DirectoryScopeId -eq '/'
    } |
    Select-Object -First 1

if ($existingAssignment) {
    Write-Host "Global Administrator is already assigned to $GroupDisplayName."
    $script:RoleAssignment = $existingAssignment
}
else {
    Write-Host "Assigning Global Administrator to $GroupDisplayName at directory scope '/' ..."
    $script:RoleAssignment = New-MgRoleManagementDirectoryRoleAssignment `
        -DirectoryScopeId '/' `
        -RoleDefinitionId $GlobalAdminRole.Id `
        -PrincipalId $GCPAdmins.Id
}

$alreadyMember = Get-MgGroupMember -GroupId $GCPAdmins.Id |
    Where-Object { $_.Id -eq $Chewbacca.Id }

if ($alreadyMember) {
    Write-Host "Chewbacca is already a member of $GroupDisplayName."
}
else {
    $MemberReference = @{
        '@odata.id' = "https://graph.microsoft.com/v1.0/directoryObjects/$($Chewbacca.Id)"
    }
    Write-Host "Adding Chewbacca to $GroupDisplayName..."
    New-MgGroupMemberByRef -GroupId $GCPAdmins.Id -BodyParameter $MemberReference
}

Write-Host "`nSession variables set: `$Chewbacca, `$GCPAdmins, `$GlobalAdminRole, `$RoleAssignment"
Write-Host "Run Verify-IdentityLab.ps1 next."

# Export for the same session when dot-sourced; also set script-scoped copies
$global:Chewbacca = $Chewbacca
$global:GCPAdmins = $GCPAdmins
$global:GlobalAdminRole = $GlobalAdminRole
$global:RoleAssignment = $RoleAssignment
