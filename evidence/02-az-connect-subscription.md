# **Evidence 02 — Connect, List Subscriptions, Set Context**

Screenshot:

![Azure PowerShell connect, list subscriptions, set context](../images/02-az-connect-subscription.png)

Command:

```powershell
Connect-AzAccount
Get-AzContext
Get-AzSubscription
Set-AzContext -Subscription "<subscription-id>"
Get-AzContext
Get-AzResourceGroup
```

The screenshot command line itself contains a subscription GUID. That GUID is covered in the PNG.

Redacted transcript:

```text
Please select the account you want to login with.
Retrieving subscriptions for the selection...

Subscription name              Tenant
-----------------              ------
[REDACTED]                     [REDACTED]

Name               : Azure subscription 1 ([REDACTED])
Subscription       : [REDACTED]
Account            : [REDACTED]
Environment        : AzureCloud
Tenant             : [REDACTED]
TokenCache         :
VersionProfile     :
ExtendedProperties : {}

Name                     : [REDACTED]
Id                       : [REDACTED]
State                    : Enabled
SubscriptionId           : [REDACTED]
TenantId                 : [REDACTED]
HomeTenantId             : [REDACTED]
ManagedByTenantIds       : {}
CurrentStorageAccountName:
SubscriptionPolicies     : {
                             "LocationPlacementId": "Public_2014-09-01",
                             "QuotaId": "PayAsYouGo_2014-09-01",
                             "SpendingLimit": "Off"
                           }
ExtendedProperties       : {[SubscriptionPolicies, ...], [AuthorizationSource, RoleBased],
                           [HomeTenant, [REDACTED]], [Environment, AzureCloud]}
CurrentStorageAccount    :
AuthorizationSource      : RoleBased
Tags                     :

Name               : Azure subscription 1 ([REDACTED])
Subscription       : [REDACTED]
Account            : [REDACTED]
Environment        : AzureCloud
Tenant             : [REDACTED]
TokenCache         :
VersionProfile     :
ExtendedProperties : {}
```

Result: Pass. Interactive `Connect-AzAccount`, subscription listed (`Enabled`, `PayAsYouGo`, `RoleBased`), context set, environment `AzureCloud`.
