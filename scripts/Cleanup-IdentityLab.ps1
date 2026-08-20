#Requires -Version 7.0
<#
.SYNOPSIS
    Remove the privileged identity-lab objects.
.DESCRIPTION
    Order: Global Administrator assignment on GCP_Admins, then the group,
    then Chewbacca. Existing Azure resource groups are not touched.

    In a fresh session, pass -TenantDomain (or -UserPrincipalName) so the
    script can find Chewbacca after `$Chewbacca` is gone.
.PARAMETER TenantDomain
    Entra tenant domain used to derive chewbacca@<domain>.
.PARAMETER UserPrincipalName
    Explicit Chewbacca UPN. Overrides TenantDomain when both are passed.
.PARAMETER GroupDisplayName
    Group display name used only when -GroupId is omitted and `$GCPAdmins`
    is not in the session. Ambiguous matches fail instead of picking the first.
.PARAMETER GroupId
    Exact group object ID.
#>
[CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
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

if (-not $GCPAdmins) {
    $GCPAdmins = Get-Variable -Name GCPAdmins -Scope Global -ValueOnly -ErrorAction SilentlyContinue
}

if (-not $Chewbacca) {
    $Chewbacca = Get-Variable -Name Chewbacca -Scope Global -ValueOnly -ErrorAction SilentlyContinue
}

if (-not $GlobalAdminRole) {
    $GlobalAdminRole = Get-Variable -Name GlobalAdminRole -Scope Global -ValueOnly -ErrorAction SilentlyContinue
}

if (-not $GCPAdmins) {
    if ($GroupId) {
        try {
            $GCPAdmins = Get-MgGroup -GroupId $GroupId
        }
        catch {
            $message = $_.Exception.Message
            if ($message -match 'Request_ResourceNotFound|does not exist|NotFound|ResourceNotFound') {
                Write-Host "Group $GroupId was not found. Skipping group delete."
                $GCPAdmins = $null
            }
            else {
                throw
            }
        }
    }
    else {
        $GCPAdmins = Get-UniqueGroupByDisplayName -Name $GroupDisplayName
    }
}

if (-not $Chewbacca) {
    if (-not $UserPrincipalName -and $TenantDomain) {
        $UserPrincipalName = "chewbacca@$TenantDomain"
    }
    if (-not $UserPrincipalName) {
        throw "No `$Chewbacca in this session. Pass -TenantDomain YOURTENANT.onmicrosoft.com or -UserPrincipalName chewbacca@YOURTENANT.onmicrosoft.com so cleanup can delete the user."
    }
    try {
        $Chewbacca = Get-MgUser -UserId $UserPrincipalName
    }
    catch {
        $message = $_.Exception.Message
        if ($message -match 'Request_ResourceNotFound|does not exist|NotFound|ResourceNotFound') {
            Write-Host "Chewbacca ($UserPrincipalName) was not found. Skipping user delete."
            $Chewbacca = $null
        }
        else {
            throw
        }
    }
}

if (-not $GlobalAdminRole) {
    $GlobalAdminRole = Get-MgRoleManagementDirectoryRoleDefinition `
        -Filter "displayName eq 'Global Administrator'"
}

if ($GCPAdmins -and $GlobalAdminRole) {
    $assignments = Get-MgRoleManagementDirectoryRoleAssignment `
        -Filter "principalId eq '$($GCPAdmins.Id)'" |
        Where-Object {
            $_.RoleDefinitionId -eq $GlobalAdminRole.Id -and
            $_.DirectoryScopeId -eq '/'
        }

    foreach ($assignment in $assignments) {
        if ($PSCmdlet.ShouldProcess("role assignment $($assignment.Id)", 'Remove Global Administrator from GCP_Admins')) {
            Remove-MgRoleManagementDirectoryRoleAssignment -UnifiedRoleAssignmentId $assignment.Id
            Write-Host "Removed role assignment $($assignment.Id)"
        }
    }
}

if ($GCPAdmins) {
    if ($PSCmdlet.ShouldProcess($GCPAdmins.DisplayName, 'Remove group')) {
        Remove-MgGroup -GroupId $GCPAdmins.Id
        Write-Host "Removed group $($GCPAdmins.DisplayName)"
        $global:GCPAdmins = $null
    }
}
else {
    Write-Host "Group $GroupDisplayName not found. Skipping."
}

if ($Chewbacca) {
    if ($PSCmdlet.ShouldProcess($Chewbacca.DisplayName, 'Remove user')) {
        Remove-MgUser -UserId $Chewbacca.Id
        Write-Host "Removed user $($Chewbacca.DisplayName)"
        $global:Chewbacca = $null
    }
}

Write-Host "Cleanup finished."
