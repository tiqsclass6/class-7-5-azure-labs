# **Evidence 01 — Azure PowerShell connectivity test**

Screenshot:

![Azure PowerShell connectivity test](../images/01-az-connectivity-test.png)

Command:

```powershell
Write-Host "=== AZURE POWERSHELL CONNECTIVITY TEST ==="
Write-Host "`nPOWERSHELL VERSION:"
$PSVersionTable.PSVersion
Write-Host "`nAZURE CONTEXT:"
Get-AzContext
Write-Host "`nRESOURCE GROUP TEST:"
Get-AzResourceGroup
Write-Host "`n=== TEST COMPLETE ==="
```

Redacted transcript:

```text
=== AZURE POWERSHELL CONNECTIVITY TEST ===

POWERSHELL VERSION:

Major  Minor  Patch  PreReleaseLabel  BuildLabel
-----  -----  -----  ---------------  ----------
7      6      5

AZURE CONTEXT:

Name               : Azure subscription 1 ([REDACTED])
Subscription       : [REDACTED]
Account            : [REDACTED]
Environment        : AzureCloud
Tenant             : [REDACTED]
TokenCache         :
VersionProfile     :
ExtendedProperties : {}

RESOURCE GROUP TEST:

ResourceGroupName : [REDACTED]
Location          : westus
ProvisioningState : Succeeded
Tags              : {[Name, [REDACTED]]}
TagsTable         :
                    Name          Value
                    ====          =====
                    Name          [REDACTED]
ResourceId        : /subscriptions/[REDACTED]
ManagedBy         :
CreatedTime       :
ChangedTime       :

=== TEST COMPLETE ===
```

Result: Pass. PowerShell 7.6.5, `AzureCloud`, resource group in `westus`, `Succeeded`. Account UPN, tenant ID, subscription ID, and resource group name are covered in the PNG.
