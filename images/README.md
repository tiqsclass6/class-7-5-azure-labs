# **Redacted screenshots**

Flattened PNGs from the 2026-08-19 run. Tenant-specific identifiers and account information are covered.

| File | Gate | What it proves |
| ------ | ------ | ---------------- |
| [01-az-connectivity-test.png](01-az-connectivity-test.png) | Part A final test | PowerShell 7.6.5, Az context, resource group query (`westus` / Succeeded) |
| [02-az-connect-subscription.png](02-az-connect-subscription.png) | Part A connect + select | `Connect-AzAccount`, `Get-AzSubscription`, `Set-AzContext` |
| [03-az-context-resource-group.png](03-az-context-resource-group.png) | Part A ARM access | Context after subscription select + `Get-AzResourceGroup` |
| [04-entra-final-verification.png](04-entra-final-verification.png) | Part B final verify | Chewbacca, `GCP_Admins` (`IsAssignableToRole True`), membership, Global Administrator at `/` |

Matching text transcripts: [../evidence/](../evidence/).

Cover list: [../docs/REDACTION.md](../docs/REDACTION.md).
