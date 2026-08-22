# **Redacted Screenshots**

Flattened PNGs from the 08-19-2026 Az/Graph run and the 08-22-2026 Python ARM check. Tenant-specific identifiers and account information are covered.

| **File**                                                                 | **Gate**                | **What it proves**                                                                                      |
| ------------------------------------------------------------------------ | ----------------------- | ------------------------------------------------------------------------------------------------------- |
| [**01-az-connectivity-test.png**](01-az-connectivity-test.png)           | Part A final test       | PowerShell 7.6.5, Az context, resource group query (`westus` / Succeeded)                               |
| [**02-az-connect-subscription.png**](02-az-connect-subscription.png)     | Part A connect + select | `Connect-AzAccount`, `Get-AzSubscription`, `Set-AzContext`                                              |
| [**03-az-context-resource-group.png**](03-az-context-resource-group.png) | Part A ARM access       | Context after subscription select + `Get-AzResourceGroup`                                               |
| [**04-entra-final-verification.png**](04-entra-final-verification.png)   | Part B final verify     | Chewbacca, `GCP_Admins` (`IsAssignableToRole True`), membership, Global Administrator at `/`            |
| [**05-python-connectivity-test.png**](05-python-connectivity-test.png)   | Part A Python ARM check | Python 3.14.7, six gates, one Enabled subscription, resource group in `westus`, `=== TEST COMPLETE ===` |

Matching text transcripts: [**/evidence/**](../evidence/).

Cover list: [**/docs/REDACTION.md**](../docs/REDACTION.md).
