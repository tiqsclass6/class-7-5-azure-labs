# **Troubleshooting Report — Lab Verifier Scripts Fail on Windows**

**Lab:** SEIR-1 Cross-Cloud IAM — Gates 1–4 verifier and final verifier
**Date:** 2026-11-09 / 2026-11-10
**Workstation:** Windows 11, MSYS2 UCRT64 bash, Python 3.15
**Scripts:** `1-4-verify_all_gates.py`, `verify_final_all_gates.py`

---

## **Symptom**

First run of the Gates 1–4 verifier after completing Gate 4:

```bash
python 1-4-verify_all_gates.py --user-upn tiqs-devsecops@tiqs.net
```

```text
[PASS]          gcloud CLI installed
                C:\Program Files (x86)\Google\Cloud SDK\google-cloud-sdk\bin\gcloud.CMD
[PASS]          Azure CLI installed
                C:\Program Files\Microsoft SDKs\Azure\CLI2\wbin\az.CMD
[ERROR]         GCP CLI authentication
                Command not found: gcloud
[ERROR]         Azure CLI authentication
                Command not found: az
...
PASS:   2
FAIL:   5
ERROR:  7

DO NOT PROCEED TO GATE 5.
```

The script found `gcloud` and `az` installed, then reported both as "not found"
when running them. Every Gate 1–4 check failed, although the same `gcloud` and
`az` commands worked when typed manually.

---

## **Suspected Layer**

```text
VERIFIER SCRIPT  ->  how Python launches the CLIs on Windows
```

Not the lab environment: every resource had already been verified manually
(VM `RUNNING`, Arc `Connected`, `AzureAdJoined : YES`, user `Member`).

---

## **Commands Used**

```bash
grep -n "subprocess\|shutil.which" 1-4-verify_all_gates.py
python -m py_compile 1-4-verify_all_gates.py verify_final_all_gates.py
python 1-4-verify_all_gates.py --user-upn tiqs-devsecops@tiqs.net
python verify_final_all_gates.py --user-upn tiqs-devsecops@tiqs.net
```

---

## **Relevant Output**

Fixing the first problem revealed the next ones. Results after each round:

| **Run** | **Fixes applied**             | **PASS** | **FAIL** | **ERROR** | **Remaining problems**                                              |
|---------|-------------------------------|----------|----------|-----------|---------------------------------------------------------------------|
| **1**   | none                          | 2        | 5        | 7         | `Command not found: gcloud` / `az`                                  |
| **2**   | `.CMD` resolution, user query | 33       | 1        | 2         | `'device' is misspelled`; `--all` + `--scope` rejected; RDP timeout |
| **3**   | device query, removed `--all` | 37       | 0        | 0         | none (4 MANUAL)                                                     |

Run 2 errors:

```text
[ERROR]  Entra device object exists
         ERROR: 'device' is misspelled or not recognized by the system.
[ERROR]  VM login role verification
         ERROR: group or scope are not required when --all is used
[FAIL]   RDP reachable from this workstation
         <VM_PUBLIC_IP>:3389 - timed out
```

---

## **Diagnosis**

Four independent script defects, plus one transient network timeout.

| **Defect**                                | **Cause**                                                                                                                                                                                  | **Effect**                                      |
|-------------------------------------------|--------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|-------------------------------------------------|
| **CLIs "not found"**                      | On Windows, `gcloud` and `az` are `.CMD` batch files. `subprocess.run(["az", ...])` does not apply `PATHEXT`, so it cannot launch them by bare name, even though `shutil.which` finds them | Every Azure and GCP check failed                |
| **`userType` / `accountEnabled` missing** | `az ad user show` returns only Graph's default user properties                                                                                                                             | User type would FAIL; enabled check would ERROR |
| **`az ad device list`**                   | Azure CLI has no `az ad device` command group                                                                                                                                              | Entra device check ERROR                        |
| **`--all` with `--scope`**                | Current Azure CLI rejects `az role assignment list --all` combined with `--scope`                                                                                                          | All RBAC checks ERROR                           |

The run 2 RDP timeout was transient: immediately afterwards, the same check
from Python and PowerShell succeeded.

```text
Python socket, timeout 5 s:   OK in 0.09 s
Test-NetConnection 3389:      TcpTestSucceeded : True
Public IP:                    <HOME_IP>   (matches seir-allow-rdp)
```

---

## **Remediation**

Originals were backed up before editing. The same changes were applied to both
scripts; both remain **read-only** (they only query Azure, Entra, and GCP).

| **Change**                                                                                    | **Location**                |
|-----------------------------------------------------------------------------------------------|-----------------------------|
| **Resolve `command[0]` to its full path with `shutil.which` before `subprocess.run`**         | `run_command()`             |
| **Fetch the user with `az rest` from Graph, with `$select=...userType,accountEnabled`**       | Gate 4 user lookup          |
| **Replace `az ad device list` with `az rest` to Graph `/devices?$filter=displayName eq ...`** | Gate 3 device lookup        |
| **Remove `--all` from `az role assignment list` calls that use `--scope`**                    | Gate 4 / Gate 7 RBAC checks |

Both scripts were syntax-checked with `python -m py_compile` after editing.

---

## **Verification**

Gates 1–4 verifier (after Gate 4):

```text
PASS:   37
FAIL:   0
ERROR:  0
MANUAL: 4

AUTOMATED GATES 1-4 VERIFICATION PASSED.
```

Final verifier (after Gate 7), run twice with identical results:

```text
PASS:    49
FAIL:    0
ERROR:   0
MANUAL:  5

AUTOMATED FINAL-STATE VERIFICATION PASSED
```

Reports: `reports/all_gates_verification.json`,
`reports/final_all_gates_report.json`.

---

## **Residual Notes**

- **Not fixed — detection gap:** the verifier checks only the source ranges of
  `seir-allow-rdp`. It does not detect other enabled rules (such as
  `default-allow-rdp`) that open TCP/3389 to the VM. See
  `troubleshooting-gate1-rdp-firewall.md`.
- **To report to instructor:** all four defects affect any student running the
  verifiers from Windows; the `--all` and `az ad device` issues affect every
  platform.

---

## **Lesson**

```text
When a verifier fails, verify the verifier.
"Command not found" right after "CLI installed: PASS" is a contradiction —
the problem is in the tool, not the environment.
```
