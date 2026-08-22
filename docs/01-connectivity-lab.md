# **Azure PowerShell Initial Connectivity Lab**

> Source: `Gate 1 — Verify the Azure PowerShell Module.md`
>
> This is the expanded connectivity walkthrough. The shorter student packet is [**INSTRUCTIONS.md**](../INSTRUCTIONS.md). An optional Python SDK check of the same ARM path is [**python/README.md**](../python/README.md). That script does not replace Graph Part B.

## **Objective**

In this lab, you will establish an initial connection to Microsoft Azure using PowerShell.

You will:

1. Verify that the Azure PowerShell module is installed.
2. Authenticate to Azure.
3. Verify your Azure account context.
4. Identify your available Azure subscriptions.
5. Select the correct subscription.
6. Verify that you can access Azure resources.

---

## **Gate 1 — Verify the Azure PowerShell Module**

Check whether the Azure PowerShell `Az` module is installed.

```powershell
Get-Module -ListAvailable Az.Accounts
```

If the Azure PowerShell module is not installed, install it from the PowerShell Gallery:

```powershell
Install-Module -Name Az -Repository PSGallery -Force
```

For this workstation, prefer:

```powershell
Install-Module -Name Az -Repository PSGallery -Scope CurrentUser -Force
```

Then confirm you are in **PowerShell 7** (`pwsh`), not Windows PowerShell 5.1. The two editions have different module search paths and compatibility behavior; a module available in one is not guaranteed to be available in the other.

---

## **Gate 2 — Connect to Azure**

Authenticate to Azure using your user account:

```powershell
Connect-AzAccount
```

A Microsoft authentication window should appear.

Sign in using the account associated with your Azure environment.

### **Alternative: Device Authentication**

If interactive browser authentication is unavailable, use device authentication:

```powershell
Connect-AzAccount -UseDeviceAuthentication
```

Follow the instructions displayed in the PowerShell terminal.

---

## **Gate 3 — Verify Your Azure Context**

After authentication, determine which Azure identity, tenant, and subscription PowerShell is currently using:

```powershell
Get-AzContext
```

Review the following information:

- Account
- Subscription Name
- Subscription ID
- Tenant ID
- Azure Environment

> **Important:** Successfully authenticating to Azure does not necessarily mean you are connected to the correct subscription.

---

## **Gate 4 — View Available Subscriptions**

Display the Azure subscriptions available to your account:

```powershell
Get-AzSubscription
```

Identify the subscription that you will use for this lab.

---

## **Gate 5 — Select the Correct Subscription**

Set your PowerShell session to use the appropriate Azure subscription:

```powershell
Set-AzContext -Subscription "<subscription-name-or-id>"
```

Example:

```powershell
Set-AzContext -Subscription "Azure Lab Subscription"
```

Verify the context again:

```powershell
Get-AzContext
```

Confirm that the expected subscription is now active.

---

## **Gate 6 — Verify Access to Azure Resources**

List the resource groups available in the selected subscription:

```powershell
Get-AzResourceGroup
```

If resource groups are returned, you have successfully:

- Authenticated to Azure
- Connected to an Azure tenant
- Selected a subscription
- Accessed Azure resources through PowerShell

---

## **Connectivity Workflow**

The initial Azure PowerShell connectivity workflow is:

```text
PowerShell
    |
    v
Az PowerShell Module
    |
    v
Azure Authentication
    |
    v
Azure Tenant
    |
    v
Azure Subscription
    |
    v
Azure Resources
```

---

## **Final Verification**

Run the following commands:

```powershell
Connect-AzAccount
Get-AzContext
Get-AzSubscription
Set-AzContext -Subscription "<your-subscription>"
Get-AzContext
Get-AzResourceGroup
```

Or use the saved one-liner in [scripts/Connect-AzLab.ps1](../scripts/Connect-AzLab.ps1).

### **Success Criteria**

You have completed the lab when:

- [x] The Azure PowerShell `Az` module is installed.
- [x] `Connect-AzAccount` completes successfully.
- [x] `Get-AzContext` displays your Azure account.
- [x] You can identify your Azure tenant.
- [x] You can identify your Azure subscription.
- [x] The correct subscription is selected.
- [x] `Get-AzResourceGroup` successfully queries Azure.
- [x] Optional: `python python/azure_connectivity_test.py` completes with `=== TEST COMPLETE ===`

Evidence:

- **Azure connectivity test:**

    ![Azure connectivity test](../images/01-az-connectivity-test.png)

- **Connect subscription:**

    ![Connect subscription](../images/02-az-connect-subscription.png)

- **Context resource group:**

    ![Context resource group](../images/03-az-context-resource-group.png)

- **Python ARM check:**

    ![Azure Python connectivity test](../images/05-python-connectivity-test.png)

---

### **Key Concept**

Before administering Azure through PowerShell, always know:

> **Which identity am I using, which tenant am I connected to, and which subscription am I operating against?**

Authentication tells Azure **who you are**.

Your Azure context determines **where your commands will execute**.
