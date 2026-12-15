# **Troubleshooting Reports — Index**

**Lab:** SEIR-1 Cross-Cloud IAM (GCP + Azure Arc + Microsoft Entra ID + Azure RBAC)
**Student user:** `tiqs-devsecops@tiqs.net`
**Server:** `seir-crosscloud-01`
**Dates:** 2026-11-09 / 2026-11-10

Each report follows the required format: Symptom, Suspected Layer, Commands Used, Relevant Output, Diagnosis, Remediation, Verification.

---

## **Reports**

| **#** | **Report**                                                                                       | **Gate(s)** | **Layer**                      | **Symptom / error**                                                 | **Status**          |
|-------|--------------------------------------------------------------------------------------------------|-------------|--------------------------------|---------------------------------------------------------------------|---------------------|
| **1** | [**RDP exposed by default firewall rule**](troubleshooting-gate1-rdp-firewall.md)                | 1           | GCP network                    | `default-allow-rdp` allowed TCP/3389 from `0.0.0.0/0`               | Resolved            |
| **2** | [**`azcmagent check` requires `--location`**](troubleshooting-gate2-azcmagent-check-location.md) | 2           | Tool usage / lab doc           | `AZCM0023` / `--location flag must be set`                          | Resolved            |
| **3** | [**AADSTS293004 target device not found**](troubleshooting-gate5-aadsts293004.md)                | 5           | Entra device identity          | `AADSTS293004` for `SEIR-CROSSCLD01`                                | Resolved            |
| **4** | [**Gate 7 denial as repeating sign-in prompt**](troubleshooting-gate7-revocation-login-loop.md)  | 7           | Azure RBAC (intended)          | Sign-in prompt repeats, no session                                  | Expected, confirmed |
| **5** | [**MSYS2 path conversion**](troubleshooting-msys2-path-conversion.md)                            | 4, 5, 6, 7  | Workstation shell              | `MissingSubscription`; `C:\c\Program Files ...` not found           | Resolved            |
| **6** | [**Blank CLI query results**](troubleshooting-cli-blank-query-results.md)                        | 3, 4, 7     | CLI query / API shape          | Blank `provisioningState` and `userType`; `az ad device` not found  | Resolved            |
| **7** | [**Verifier script failures**](troubleshooting-verifier-script-failures.md)                      | 1–7         | Verifier script                | `Command not found: az/gcloud`; `--all` with `--scope` rejected     | Resolved            |
| **8** | [**Minor issues**](troubleshooting-minor-issues.md)                                              | 1, 2        | Output / permissions / context | Metadata as bytes; `WaaSMedicSvc` denied; command not found in bash | Resolved            |

---

## **By Layer**

Ordered bottom-up, matching the lab's troubleshooting sequence.

| **Layer**                   | **Reports** |
|-----------------------------|-------------|
| **Workstation shell / CLI** | 5, 6, 8     |
| **GCP network**             | 1           |
| **Azure Arc agent**         | 2           |
| **Entra device identity**   | 3           |
| **Azure RBAC**              | 4           |
| **Lab tooling (verifier)**  | 7           |

---

## **Open Evidence Items**

None. All evidence items were closed on 2026-11-16.

---

## **Items to Report to the Instructor**

| **Source**                 | **Finding**                                                                                | **Report** |
|----------------------------|--------------------------------------------------------------------------------------------|------------|
| **Both verifier scripts**  | Firewall check inspects only `seir-allow-rdp`; misses other rules opening TCP/3389         | 1          |
| **Both verifier scripts**  | Fail on Windows (`.CMD` launch), `userType` lookup, `az ad device`, `--all` with `--scope` | 7          |
| **`gate2.md` step 2.17**   | `azcmagent check` needs `--location eastus` before onboarding                              | 2          |
| **`gate3.md`, `gate7.md`** | Use `properties.provisioningState`                                                         | 6          |
| **`gate3.md` step 3.12**   | `az ad device list` does not exist; use Graph via `az rest`                                | 6          |
| **`gate4.md` step 4.9**    | `az ad user show` cannot return `userType`; use Graph `$select`                            | 6          |
| **`gate5.md` step 5.10**   | Example hostname `SEIR-CROSSCLD01` is easy to copy by mistake                              | 3          |

---

## **Related Files**

| **File**                          | **Contents**                              |
|-----------------------------------|-------------------------------------------|
| **`all_gates_verification.json`** | Gates 1–4 verifier: 37 PASS, 0 FAIL       |
| **`final_all_gates_report.json`** | Final verifier: 49 PASS, 0 FAIL, 5 MANUAL |
