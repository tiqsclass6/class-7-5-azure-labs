# **SEIR-1 Cross-Cloud IAM Lab — Feedback for the Instructor**

**From:** TIQS-DevSecOps
**Date:** 2026-11-17
**Environment:** Windows 11 workstation (Git Bash / MSYS2 UCRT64 and PowerShell 7), Azure CLI with
`connectedmachine` extension 3.0.0, Google Cloud SDK, Python 3.15, Windows Server 2025 VM in GCP

All seven gates were completed and both verifiers passed after the fixes below. Each item lists
where it occurs, what happened, and a suggested fix. Full write-ups are linked in the last column.

---

## **Summary**

| **#**  | **Severity** | **Location**                                    | **Issue**                                                                 |
|--------|--------------|-------------------------------------------------|---------------------------------------------------------------------------|
| **1**  | High         | Both verifier scripts — firewall check          | Only the named rule is inspected; a world-open RDP rule passes undetected |
| **2**  | High         | Both verifier scripts — `run_command`           | Fail on Windows: `Command not found: az` / `gcloud`                       |
| **3**  | Medium       | Both verifier scripts — user lookup             | `userType` / `accountEnabled` come back blank                             |
| **4**  | Medium       | Both verifier scripts — device lookup           | `az ad device list` does not exist                                        |
| **5**  | Medium       | Both verifier scripts — role checks             | `--all` with `--scope` is rejected by `az role assignment list`           |
| **6**  | Medium       | `gate2.md` line 529 (step 2.17)                 | `azcmagent check` fails before onboarding without `--location`            |
| **7**  | Medium       | `gate3.md` line 600                             | `az ad device list` does not exist                                        |
| **8**  | Medium       | `gate4.md` lines 298, 380, 861                  | `az ad user show` cannot return `userType`                                |
| **9**  | Low          | `gate3.md` lines 450, 836; `gate7.md` 576, 1141 | `--query provisioningState` is blank with `connectedmachine` 3.0.0        |
| **10** | Low          | `gate5.md` lines 557–682                        | Example hostname `SEIR-CROSSCLD01` is easy to copy literally              |
| **11** | Low          | `gate7.md` / required evidence                  | The Gate 7 denial does not appear as a Failure in Entra sign-in logs      |
| **12** | Low          | Verifier commands in the docs                   | Windows Git Bash rewrites `/subscriptions/...` arguments                  |

---

## **Details**

### **1. Firewall check misses other rules that open TCP/3389**

- **Where:** `1-4-verify_all_gates.py` (~line 697) and `verify_final_all_gates.py` (~line 889).
- **What happened:** the scripts run `gcloud compute firewall-rules describe seir-allow-rdp` and
  check only that rule for `0.0.0.0/0`. The project's pre-existing `default-allow-rdp` rule
  (`0.0.0.0/0`, all instances) made the VM's RDP port reachable from the whole Internet, and the
  verifier still reported `[PASS] RDP is not open to the Internet`. GCP allow rules are additive,
  so a narrow rule cannot restrict a broad one.
- **Suggested fix:** list every enabled ingress rule on the VM's network that allows `tcp:3389`
  and applies to the VM (no target tags, or a tag the VM carries), and fail if any has
  `0.0.0.0/0`. Add a step to Gate 1 to disable or delete `default-allow-rdp`.
- **Report:** `reports/troubleshooting-gate1-rdp-firewall.md`

### **2. Verifiers cannot launch `az` / `gcloud` on Windows**

- **Where:** `run_command()` in both scripts.
- **What happened:** on Windows, `az` and `gcloud` are `.cmd` files. `subprocess.run(["az", ...])`
  without `shell=True` cannot launch them by bare name, so every check failed with
  `Command not found`.
- **Suggested fix:** resolve the executable first:
  `resolved = shutil.which(command[0]); if resolved: command = [resolved] + list(command[1:])`.
- **Report:** `reports/troubleshooting-verifier-script-failures.md`

### **3. User lookup returns blank `userType` and `accountEnabled`**

- **Where:** user checks in both scripts.
- **What happened:** `az ad user show` returns only Microsoft Graph's default property set, which
  excludes `userType` and `accountEnabled`, so the "Member" and "enabled" checks could not pass.
- **Suggested fix:**
  `az rest --method get --url "https://graph.microsoft.com/v1.0/users/<UPN>?$select=id,displayName,userPrincipalName,userType,accountEnabled"`.

### **4. Device lookup uses a command that does not exist**

- **Where:** Entra device checks in both scripts.
- **What happened:** `az ad device list` fails with `'device' is misspelled or not recognized`.
- **Suggested fix:**
  `az rest --method get --url "https://graph.microsoft.com/v1.0/devices?$filter=displayName eq '<name>'"`.

### **5. `--all` combined with `--scope`**

- **Where:** `az role assignment list --scope ... --all` calls in both scripts.
- **What happened:** current Azure CLI rejects this: `group or scope are not required when --all is used`.
- **Suggested fix:** remove `--all`; keep `--scope` (and `--include-inherited` where intended).

### **6. `azcmagent check` before onboarding needs `--location`**

- **Where:** `gate2.md` step 2.17, line 529.
- **What happened:** before the machine is connected, `azcmagent check` fails with `AZCM0023`
  (`--location flag must be set`) because the agent has no region configured yet.
- **Suggested fix:** `azcmagent check --location eastus`. After onboarding the flag is not needed.
- **Report:** `reports/troubleshooting-gate2-azcmagent-check-location.md`

### **7. `az ad device list` in Gate 3**

- **Where:** `gate3.md` line 600.
- **Suggested fix:** same Graph call as item 4.
- **Report:** `reports/troubleshooting-cli-blank-query-results.md`

### **8. `userType` query in Gate 4**

- **Where:** `gate4.md` lines 298, 380, 861.
- **What happened:** the queries print an empty `Type` column, which looks like a failure.
- **Suggested fix:** same Graph `$select` call as item 3.
- **Report:** `reports/troubleshooting-cli-blank-query-results.md`

### **9. `provisioningState` is nested under `properties`**

- **Where:** `gate3.md` lines 450, 836; `gate7.md` lines 576, 1141.
- **What happened:** with `connectedmachine` extension 3.0.0, `--query provisioningState` returns
  nothing; the value is at `properties.provisioningState`.
- **Suggested fix:** `--query "properties.provisioningState || provisioningState"` works with both
  old and new extension versions.

### **10. Example hostname `SEIR-CROSSCLD01`**

- **Where:** `gate5.md` lines 557–682 (hosts entry, `Resolve-DnsName`, `$VMHOST`).
- **What happened:** copying the example literally maps a name that does not match the Entra
  device (`seir-crosscloud-01`), so web-account RDP sign-in fails with **AADSTS293004** (target
  device not found) — before RBAC is evaluated.
- **Suggested fix:** use a placeholder such as `<ENTRA_DEVICE_NAME>` and add a note that the name
  must exactly match the Entra device / Arc resource name.
- **Report:** `reports/troubleshooting-gate5-aadsts293004.md`

### **11. Where the Gate 7 denial is recorded**

- **Where:** Gate 7 "fresh login attempt is denied" evidence.
- **What happened:** after the group's role was removed, every Entra sign-in entry for the user
  (interactive and non-interactive) still showed **Success**, because Entra only records
  authentication and token issuance. The client simply re-prompted. The denial is visible on the
  VM: the Security log shows no event 4624 (successful logon) for the user after the revocation,
  and no 4625 was recorded for the user either.
- **Suggested fix:** tell students to expect a repeating sign-in prompt rather than an error, and
  to prove the denial from the VM (signed in as the local administrator):
  `Get-WinEvent -FilterHashtable @{LogName='Security';Id=4624,4625;StartTime=...} | Where-Object { $_.Message -match '<user>' }`.
- **Report:** `reports/troubleshooting-gate7-revocation-login-loop.md`

### **12. Git Bash path conversion**

- **Where:** any `az` command with a `/subscriptions/...` argument run from Git Bash / MSYS2.
- **What happened:** MSYS2 converts the argument into a Windows path, producing
  `MissingSubscription`. Exporting `MSYS_NO_PATHCONV=1` globally then breaks the `gcloud`
  wrapper script (`C:\c\Program Files\...` not found).
- **Suggested fix:** a note recommending PowerShell on Windows, or a per-command
  `MSYS_NO_PATHCONV=1 az ...` / a shell function `az() { MSYS_NO_PATHCONV=1 command az "$@"; }`.
- **Report:** `reports/troubleshooting-msys2-path-conversion.md`

---

Corrected copies of both verifier scripts are in `python/` of my submission. They remain strictly
read-only.
