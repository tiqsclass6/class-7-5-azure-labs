# **Evidence 03 — Active Context and Resource Group Query**

Screenshot:

![Azure PowerShell active context and resource group query](../images/03-az-context-resource-group.png)

This is the resource-group half of the same one-liner as evidence 02, after `Set-AzContext`.

Redacted transcript:

```text
Name               : Azure subscription 1 ([REDACTED])
Subscription       : [REDACTED]
Account            : [REDACTED]
Environment        : AzureCloud
Tenant             : [REDACTED]
TokenCache         :
VersionProfile     :
ExtendedProperties : {}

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
```

Result: Pass. ARM query succeeded against the selected subscription. Location `westus`, `ProvisioningState = Succeeded`.
