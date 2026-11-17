# **Troubleshooting Report — Azure CLI Queries Return Blank or Unknown-Command Results**

**Lab:** SEIR-1 Cross-Cloud IAM — Gates 3, 4, 7 (workstation CLI)
**Date:** 2026-11-09 / 2026-11-10
**Tools:** Azure CLI with `connectedmachine` extension `3.0.0`

---

## **Symptom**

Three lab commands produced empty output or an error even though the
underlying resources were healthy.

### **A — Extension state is blank (Gates 3.9, 3, 7.14)**

```bash
az connectedmachine extension show \
    --resource-group SEIR-ARC-RG \
    --machine-name seir-crosscloud-01 \
    --name AADLoginForWindows \
    --query provisioningState \
    --output tsv
```

```text
(no output)
```

The table form `--query "{Name:name,State:provisioningState}"` showed a `Name`
column but no `State` column.

### **B — User type is blank (Gate 4.9)**

```bash
az ad user show --id "$USER_UPN" --query userType --output tsv
```

```text
(no output)
```

### **C — Device lookup command not recognized (Gate 3.12, optional)**

```bash
az ad device list --filter "displayName eq 'seir-crosscloud-01'" --output table
```

```text
'device' is misspelled or not recognized by the system.
```

---

## **Suspected Layer**

```text
CLI QUERY / API RESPONSE SHAPE
```

Not the resources themselves: Arc reported `Connected`, `dsregcmd` reported
`AzureAdJoined : YES`, and the user could sign in to Entra.

A blank result from `--query` means "this field is not in the response," which
is different from "the value is false" or "the resource is broken."

---

## **Commands Used**

Inspect which fields the commands actually return:

```bash
az ad user show --id tiqs-devsecops@tiqs.net -o json
```

```text
"businessPhones": "displayName": "givenName": "id": "jobTitle": "mail":
"mobilePhone": "officeLocation": "preferredLanguage": "surname": "userPrincipalName":
```

Corrected queries:

```bash
# A
az connectedmachine extension show --resource-group SEIR-ARC-RG \
    --machine-name seir-crosscloud-01 --name AADLoginForWindows \
    --query properties.provisioningState -o tsv

# B
az rest --method get \
    --url "https://graph.microsoft.com/v1.0/users/tiqs-devsecops@tiqs.net?\$select=userPrincipalName,id,userType,accountEnabled"

# C
az rest --method get \
    --url "https://graph.microsoft.com/v1.0/devices?\$filter=displayName eq 'seir-crosscloud-01'&\$select=displayName,deviceId,trustType,accountEnabled"
```

---

## **Relevant Output**

| **Case** | **Original query**                 | **Original result** | **Corrected query**            | **Corrected result**                       |
|----------|------------------------------------|---------------------|--------------------------------|--------------------------------------------|
| **A**    | `provisioningState`                | blank               | `properties.provisioningState` | `Succeeded`                                |
| **B**    | `az ad user show --query userType` | blank               | Graph `$select=userType,...`   | `userType: Member`, `accountEnabled: true` |
| **C**    | `az ad device list`                | command not found   | Graph `/devices?$filter=...`   | `seir-crosscloud-01`, `trustType: AzureAd` |

---

## **Diagnosis**

**A —** In `connectedmachine` extension `3.0.0`, the extension's
`provisioningState` is returned under `properties`, not at the top level of the
JSON. The query path in the lab instructions matched an older response shape.

**B —** `az ad user show` calls Microsoft Graph without a `$select`, so Graph
returns only its **default** user properties (listed above). `userType` and
`accountEnabled` are not among them, so any query for them is empty.

**C —** Azure CLI has no `az ad device` command group. Devices are only
reachable through Microsoft Graph, which `az rest` can call with the CLI's
existing sign-in.

---

## **Remediation**

Use the corrected queries above. No Azure or Entra configuration was changed.

---

## **Verification**

```text
A:  Succeeded

B:  "accountEnabled": true,
    "id": "0f52a134-d673-43ca-b0b5-82bde364f0c9",
    "userPrincipalName": "tiqs-devsecops@tiqs.net",
    "userType": "Member"

C:  "accountEnabled": true,
    "deviceId": "fc0c20fd-6a96-4d02-a430-49baef6db27c",
    "displayName": "seir-crosscloud-01",
    "trustType": "AzureAd"
```

The same three problems also broke the lab's verifier scripts; see
`troubleshooting-verifier-script-failures.md`.

---

## **Residual Notes**

- **To report to instructor:**
  - `gate3.md` and `gate7.md`: use `properties.provisioningState`.
  - `gate4.md` 4.9: `az ad user show` cannot show `userType`; use `az rest`
    with `$select`.
  - `gate3.md` 3.12: replace `az ad device list` with the Graph query.

---

## **Lesson**

```text
Blank is not false.
An empty query result means the field was not returned — check the raw JSON
before concluding anything about the resource.
```
