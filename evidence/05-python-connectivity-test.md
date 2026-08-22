# **Evidence 05 — Azure Python Connectivity Test**

Screenshot:

![Azure Python connectivity test](../images/05-python-connectivity-test.png)

Command:

```powershell
python python/azure_connectivity_test.py
```

Redacted transcript:

```text
$ python python/azure_connectivity_test.py
============================================================
SEIR AZURE PYTHON CONNECTIVITY TEST
============================================================

[GATE 1] Checking Python...
Python Version: 3.14.7
Python Executable: C:\Python314\python.exe
PASS: Python is operational.

[GATE 2] Checking Azure Python SDK...
PASS: Azure Python SDK is installed.

[GATE 3] Connecting to Azure...

A browser window should open.
Sign in using the Azure account assigned to you.

PASS: Azure authentication successful.

[GATE 4] Discovering Azure subscriptions...
PASS: Found 1 Azure subscription(s).

[1] [REDACTED]
    Subscription ID: [REDACTED]
    State: SubscriptionState.ENABLED
    Tenant ID: [REDACTED]

[GATE 5] Selecting Azure subscription...
Only one subscription is available. Selecting it automatically.

Selected Subscription:
Name: [REDACTED]
ID:   [REDACTED]
Tenant ID: [REDACTED]

PASS: Azure subscription selected.

[GATE 6] Testing Azure Resource Manager access...
PASS: Azure Resource Manager responded successfully.

RESOURCE GROUPS
------------------------------------------------------------
[REDACTED]                 westus


============================================================
AZURE CONNECTIVITY REPORT
============================================================
Python:               PASS
Azure SDK:            PASS
Azure Authentication: PASS
Subscription Query:   PASS
ARM Resource Query:   PASS

Subscription: [REDACTED]
Subscription ID: [REDACTED]
Tenant ID: [REDACTED]
Resource Groups: 1

=== TEST COMPLETE ===
```

Result: Pass. Python 3.14.7, six gates, one Enabled subscription auto-selected, one resource group in `westus`, `=== TEST COMPLETE ===`.

Operator@host, subscription display name, subscription ID, tenant ID, and resource group name are covered in the PNG.
