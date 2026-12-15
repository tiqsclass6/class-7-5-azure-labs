# **Runbook — SEIR-1 Cross-Cloud IAM Lab**

Operating procedures for the finished lab: check it, resume it, verify it, show a working sign-in, pause it, publish changes, troubleshoot it, and remove it after grading.

This runbook covers **operating** the lab. To **build** it, follow the [**gate documents**](../gates/readme-lab-instructions.md) by hand or the [**Terraform guide**](../terraform/README.md). For the results and evidence, see the [**README**](../README.md).

All paths are relative to the lab root. Run commands in **Git Bash** on the workstation unless a step says **VM** (PowerShell as Administrator inside the server).

---

## **Quick Reference**

| **I need to...**                                | **Go to**                                                        | **Changes anything?**           |
|-------------------------------------------------|------------------------------------------------------------------|---------------------------------|
| **See whether the lab is up**                   | [**1. Check the status**](#1-check-the-status)                   | No                              |
| **Start the lab for a demo or re-verification** | [**2. Resume the lab**](#2-resume-the-lab)                       | Yes — starts the VM (billed)    |
| **Prove every gate still passes**               | [**3. Verify the lab**](#3-verify-the-lab)                       | No                              |
| **Get a desktop on the server**                 | [**4. Sign in to the VM**](#4-sign-in-to-the-vm)                 | No                              |
| **Show an Entra user signing in**               | [**5. Demonstrate Entra sign-in**](#5-demonstrate-entra-sign-in) | Yes — adds the group's role     |
| **Stop paying for compute**                     | [**6. Pause the lab**](#6-pause-the-lab)                         | Yes — stops the VM              |
| **Fix RDP after my home IP changed**            | [**7. Update the RDP address**](#7-update-the-rdp-address)       | Yes — firewall rule (still /32) |
| **Take new screenshots**                        | [**8. Capture evidence**](#8-capture-evidence)                   | No                              |
| **Push changes to GitHub**                      | [**9. Publish changes**](#9-publish-changes)                     | Yes — public repository         |
| **Fix something that broke**                    | [**Troubleshooting**](#troubleshooting)                          | Depends                         |
| **Delete the lab after grading**                | [**10. Remove the lab**](#10-remove-the-lab)                     | Yes — permanent                 |

---

## **System Overview**

```text
GCP = computer      Arc = bridge      Entra = identity      RBAC = permission

Workstation ──RDP (one /32)──▶ GCP VM seir-crosscloud-01 (Windows Server 2025)
                                   │  Connected Machine agent (himds)
                                   ▼
                              Azure Arc machine  (SEIR-ARC-RG, eastus)
                                   │  AADLoginForWindows extension
                                   ▼
                              Entra device  ◀── Entra user ── member of ── SEIR_ARC_Users
                                                                               │
                                              Virtual Machine User Login role ─┘ (removed in Gate 7)
```

| **Component**            | **Name**                                        | **Managed by**                               |
|--------------------------|-------------------------------------------------|----------------------------------------------|
| **GCP VM**               | `seir-crosscloud-01`, `us-central1-a`           | `terraform/` (workspace `root`)              |
| **RDP firewall rule**    | `seir-allow-rdp`, tag `seir-rdp`, one `/32`     | `terraform/`                                 |
| **Azure resource group** | `SEIR-ARC-RG`, `eastus`                         | `terraform/`                                 |
| **Arc machine**          | `seir-crosscloud-01`                            | The agent inside the VM                      |
| **Login extension**      | `AADLoginForWindows`                            | `terraform/identity/` (workspace `identity`) |
| **Entra user**           | `tiqs-devsecops@tiqs.net`                       | Looked up only, never created                |
| **Security group**       | `SEIR_ARC_Users`                                | `terraform/identity/`                        |
| **Login role**           | `Virtual Machine User Login` on the Arc machine | `terraform/identity/`, setting `gate`        |
| **Local administrator**  | `seir-local-admin`                              | By hand (password never in state)            |

**Expected resting state:** VM stopped with deletion protection on, Arc `Disconnected`, `gate = 7` (no one holds the login role), user still in the group. "Access revoked" is the correct final state, not a fault.

---

## **Before You Start**

| **Need**                | **Check**                                                                                                                      |
|-------------------------|--------------------------------------------------------------------------------------------------------------------------------|
| **Tools**               | `gcloud`, `az` with the `connectedmachine` extension, Terraform 1.10+, Python 3.10+, PowerShell 7                              |
| **GCP sign-in**         | `gcloud auth list` and `gcloud auth application-default login` (Terraform uses the second)                                     |
| **Azure sign-in**       | `az account show` shows `tiqs-az-subscription`                                                                                 |
| **`az` in Git Bash**    | Define `az() { MSYS_NO_PATHCONV=1 command az "$@"; }`. Never export `MSYS_NO_PATHCONV=1` globally: it breaks `gcloud`          |
| **Terraform settings**  | `terraform/terraform.tfvars` and `terraform/identity/terraform.tfvars` exist locally (git-ignored; never commit or print them) |
| **Terraform workspace** | `root` in `terraform/`, `identity` in `terraform/identity/`. Never `default`                                                   |

**Change the lab through Terraform.** The VM state, the firewall rule, and the login role are managed there. A change made with `gcloud`, `az`, or a portal is put back by the next `terraform apply`.

---

## **Procedures**

### **1. Check the status**

Read-only. Run from the lab root:

```bash
az() { MSYS_NO_PATHCONV=1 command az "$@"; }

gcloud compute instances describe seir-crosscloud-01 --zone=us-central1-a --format="value(status,deletionProtection)"
az connectedmachine show -g SEIR-ARC-RG -n seir-crosscloud-01 --query "properties.status || status" -o tsv
ARC=$(az connectedmachine show -g SEIR-ARC-RG -n seir-crosscloud-01 --query id -o tsv)
az role assignment list --scope "$ARC" --include-inherited \
    --query "length([?contains(roleDefinitionName,'Virtual Machine') && contains(roleDefinitionName,'Login')])" -o tsv
```

| **Output**         | **Paused (expected)** | **Running**                             |
|--------------------|-----------------------|-----------------------------------------|
| **VM status**      | `TERMINATED True`     | `RUNNING True`                          |
| **Arc status**     | `Disconnected`        | `Connected` (a few minutes after start) |
| **VM login roles** | `0`                   | `0` at Gate 7, `1` during a demo        |

### **2. Resume the lab**

Starts billing for compute. The full checklist is in [**`deliverables/discussion.md`**](../deliverables/discussion.md#restart-checklist); the short version:

1. Get your current public IP: `curl -sS --ssl-no-revoke https://api.ipify.org; echo`
2. In `terraform/terraform.tfvars` set `vm_running = true`. If the IP changed, also set `rdp_source_cidr = "<NEW_HOME_IP>/32"`.
3. Apply and read the new address:

   ```bash
   cd terraform
   terraform workspace select root
   terraform plan      # expect 0 to add and 0 to destroy
   terraform apply
   terraform output -raw external_ip
   ```

4. Update the workstation hosts entry so `seir-crosscloud-01` points to the new address (Administrator PowerShell). Web-account RDP needs the **Entra device name**, not the IP:

   ```powershell
   $hosts = "C:\Windows\System32\drivers\etc\hosts"
   (Get-Content $hosts) -replace '^\S+\s+seir-crosscloud-01$', "<NEW_VM_IP>`tseir-crosscloud-01" | Set-Content $hosts
   ```

   If there is no entry yet, add the line `<NEW_VM_IP> seir-crosscloud-01`.

5. Wait 3–5 minutes, then repeat [**1. Check the status**](#1-check-the-status) until Arc shows `Connected`.

**Stop if** the plan shows anything to add or destroy. Read [**Troubleshooting**](#troubleshooting) first.

### **3. Verify the lab**

Requires the VM to be running and Arc `Connected`. All verifiers are read-only.

| **Tool**                        | **Run**                                                                                                          | **Expected**                              |
|---------------------------------|------------------------------------------------------------------------------------------------------------------|-------------------------------------------|
| **Final verifier**              | `python python/verify_final_all_gates.py --user-upn tiqs-devsecops@tiqs.net --report reports/final-recheck.json` | 49 PASS / 0 FAIL / 0 ERROR / 5 MANUAL     |
| **Gates 1–4 verifier**          | Only meaningful at Gate 4 (it requires that no login role exists yet)                                            | 37 PASS at Gate 4                         |
| **Per-gate PowerShell reports** | `pwsh -ExecutionPolicy Bypass -File scripts/verify-gate1.ps1` … `verify-gate7.ps1`                               | All PASS; `IN VM` items checked in the VM |
| **In the VM**                   | `dsregcmd /status` and `Get-Service himds, GCArcService, ExtensionService`                                       | `AzureAdJoined : YES`; all `Running`      |

- Write the final verifier's report to a **new** file name. The committed `reports/final_all_gates_report.json` is grading evidence.
- Entra keeps sign-in and audit logs for about 30 days, so the sign-in sections of `verify-gate4.ps1` to `verify-gate7.ps1` come back empty for older events. The committed screenshots are the permanent record.
- `verify-gate1.ps1` fails "TCP 3389 reachable" if your home IP changed. See [**7. Update the RDP address**](#7-update-the-rdp-address).

### **4. Sign in to the VM**

While Gate 7 is in effect, **Entra sign-in is denied on purpose**. Use the local account:

| **Setting**                      | **Value**                                 |
|----------------------------------|-------------------------------------------|
| **Computer**                     | `seir-crosscloud-01` (or the external IP) |
| **Use a web account to sign in** | **Off**                                   |
| **User**                         | `.\seir-local-admin`                      |

Lost the password? Reset it (prints a new one once; keep it out of screenshots and files):

```bash
gcloud compute reset-windows-password seir-crosscloud-01 --zone=us-central1-a --user=seir-local-admin
```

### **5. Demonstrate Entra sign-in**

Temporarily returns the lab to the Gate 6 state: the role goes back to the **group**, never to the user directly.

1. In `terraform/identity/terraform.tfvars` set `gate = 6`, then:

   ```bash
   cd terraform/identity
   terraform workspace select identity
   terraform plan      # expect 1 to add and 0 to destroy
   terraform apply
   ```

2. Wait a few minutes, then connect with `mstsc` to `seir-crosscloud-01` with **web-account sign-in on**, as `tiqs-devsecops@tiqs.net`. In the VM, `whoami` shows `azuread\tiqs-devsecops`.
3. **Put Gate 7 back** as soon as the demo is over. The final verifier fails while the role exists:

   ```bash
   # gate = 7 in terraform/identity/terraform.tfvars
   terraform plan      # expect 0 to add and 1 to destroy (the group's role only)
   terraform apply
   ```

4. Sign out of any Entra session. Removing the role does not end sessions that are already open.

**Never** go below `gate = 6` here: going to 5 deletes the group, and below 4 would delete the user.

### **6. Pause the lab**

Set `vm_running = false` in `terraform/terraform.tfvars`, then `terraform apply` in `terraform/`. Compute billing stops; the 50 GB disk is still billed. The external IP is released, so the next resume gets a new one. Arc shows `Disconnected` after about 15 minutes, which is expected.

### **7. Update the RDP address**

Symptom: RDP times out, or `verify-gate1.ps1` fails "TCP 3389 reachable".

1. Get the current public IP: `curl -sS --ssl-no-revoke https://api.ipify.org; echo`
2. Set `rdp_source_cidr = "<NEW_HOME_IP>/32"` in `terraform/terraform.tfvars`. Terraform rejects anything that is not a single `/32`.
3. `terraform plan` (expect 1 to change: `seir-allow-rdp`), then `terraform apply`.

**Never** open TCP 3389 to `0.0.0.0/0` and never re-enable `default-allow-rdp`. See the [**firewall report**](../reports/troubleshooting-gate1-rdp-firewall.md).

### **8. Capture evidence**

| **Rule**                                                                              | **Why**                                                                 |
|---------------------------------------------------------------------------------------|-------------------------------------------------------------------------|
| **Show no passwords, tokens, secrets, keys, recovery codes, or cookies**              | Lab requirement                                                         |
| **Hide IPs, subscription and tenant IDs, admin accounts, and the GCP project number** | The repository is public                                                |
| **Capture the window itself, not a screen region**                                    | A screen copy can pick up whatever is on top (for example a video call) |
| **Open every image before adding it**                                                 | Confirm it shows the right content and nothing private                  |
| **Redact with solid boxes, not blur**                                                 | Blur can be reversed                                                    |

The per-gate PowerShell reports already hide private values, so their output is safe to screenshot. Save images as `evidence/gate0N/gate0N-<topic>.png` and add them to the matching **Gate N evidence** section of the README.

### **9. Publish changes**

The repository is **public**: a push publishes immediately, and a ruleset blocks force-pushes and branch deletion, so a leaked value cannot simply be rewritten away.

Before every push:

1. `git status` and `git diff --staged`: no `terraform.tfvars`, `*.tfstate`, saved plans, or unmasked verifier output in `evidence/`.
2. Search the staged text for real IPs, subscription and tenant IDs, admin accounts, personal email, and the GCP project number. The repository uses placeholders such as `<SUBSCRIPTION_ID>`, `<TENANT_ID>`, `<VM_PUBLIC_IP>`, and `<HOME_IP>`.
3. Open every new or changed image.
4. Check the commit author and message for private details.

### **10. Remove the lab**

**Only after grading is finished, and only when the lab owner decides.** A rebuild gets new IDs that would not match the evidence. The owner runs the delete commands.

Follow [**Terraform guide, step 9 — Remove the lab**](../terraform/README.md#9-remove-the-lab), in order:

| **Step** | **Action**                                                                                  |
|----------|---------------------------------------------------------------------------------------------|
| **a**    | `terraform destroy` in `terraform/identity/` — deletes the login extension, role, and group |
| **b**    | In the VM: `azcmagent disconnect`                                                           |
| **c**    | In `terraform/`: set `protect_vm = false`, apply, then `terraform destroy`                  |
| **d**    | In the Entra admin center: delete the `seir-crosscloud-01` device                           |
| **e**    | Remove the hosts entry from the workstation                                                 |

The Entra user is only looked up by Terraform, so it is not deleted.

---

## **Troubleshooting**

Diagnose **from the bottom layer up**, one layer at a time: symptom → evidence → hypothesis → test → diagnosis → smallest repair → verification. Do not look at Entra or RBAC while the network layer is failing.

| **Symptom**                                                  | **Layer**          | **First check**                                                       | **Fix / reference**                                                                                                        |
|--------------------------------------------------------------|--------------------|-----------------------------------------------------------------------|----------------------------------------------------------------------------------------------------------------------------|
| **RDP times out**                                            | Network            | `Test-NetConnection <VM_IP> -Port 3389`; home IP vs `rdp_source_cidr` | [**7. Update the RDP address**](#7-update-the-rdp-address)                                                                 |
| **Arc stays `Disconnected` after start**                     | Arc agent          | VM: `azcmagent show`, `azcmagent check`, `Get-Service himds`          | Wait 5 minutes; then [**Gate 2 report**](../reports/troubleshooting-gate2-azcmagent-check-location.md)                     |
| **`AADSTS293004` target device not found**                   | Entra device       | Computer name in `mstsc` and hosts file                               | Use `seir-crosscloud-01`. [**Report**](../reports/troubleshooting-gate5-aadsts293004.md)                                   |
| **`50206` consent error on first web-account sign-in**       | Entra device       | Was "Allow remote desktop connection?" shown?                         | Approve the prompt; expected once per device                                                                               |
| **Password accepted, sign-in prompt repeats, no desktop**    | Azure RBAC         | Step 1's login-role count                                             | Expected at Gate 7. Do **not** reset the password. [**Report**](../reports/troubleshooting-gate7-revocation-login-loop.md) |
| **Entra user can't sign in during a demo**                   | Azure RBAC / group | `gate` is 6; user is in `SEIR_ARC_Users`; wait a few minutes          | Signed-out fresh connection                                                                                                |
| **`MissingSubscription`, or `C:\c\Program Files` not found** | Workstation shell  | Is `MSYS_NO_PATHCONV` exported globally?                              | Use the `az()` function. [**Report**](../reports/troubleshooting-msys2-path-conversion.md)                                 |
| **Blank `provisioningState` or `userType`**                  | CLI query          | Query path                                                            | `properties.provisioningState`; Graph `$select`. [**Report**](../reports/troubleshooting-cli-blank-query-results.md)       |
| **`Wrong workspace` from Terraform**                         | Terraform          | `terraform workspace show`                                            | `root` in `terraform/`, `identity` in `terraform/identity/`                                                                |
| **Plan wants to add or destroy something unexpected**        | Terraform          | Read the plan; compare `terraform.tfvars` with this runbook           | **Do not apply.** See the [**Terraform troubleshooting table**](../terraform/README.md#troubleshooting)                    |
| **`external_ip` output empty or old**                        | Terraform          | —                                                                     | `terraform apply -refresh-only`                                                                                            |
| **`curl` fails with `CRYPT_E_NO_REVOCATION_CHECK`**          | Workstation        | —                                                                     | Add `--ssl-no-revoke`                                                                                                      |

Write up any new problem in the same format as the [**troubleshooting reports**](../reports/troubleshooting-index.md) and add it to the index.

---

## **Safety Rules**

Never do these as part of routine operation:

- Delete the VM, the Arc resource, the Entra user, device, or group, or remove the lab before grading is finished.
- Run `azcmagent disconnect` or `dsregcmd /leave` (except in [**10. Remove the lab**](#10-remove-the-lab)).
- Open TCP 3389 to `0.0.0.0/0`, re-enable `default-allow-rdp`, or otherwise weaken the firewall.
- Assign the login role directly to the user. Access goes through `SEIR_ARC_Users`.
- Reset the Entra user's password to fix an authorization (RBAC) problem.
- Attach a GCP service account to the VM. It could read the Terraform state bucket.
- Commit `terraform.tfvars`, state files, passwords, tokens, or unredacted screenshots.
- Run `terraform apply` on a plan you have not read, or `terraform destroy` in `identity/` unless removing the lab.

---

## **Related Documents**

| **Document**                                                       | **Use it for**                                               |
|--------------------------------------------------------------------|--------------------------------------------------------------|
| [**README**](../README.md)                                         | Results, evidence, and verification for grading              |
| [**Terraform guide**](../terraform/README.md)                      | Building, importing, pausing, and removing with Terraform    |
| [**Discussion log**](../deliverables/discussion.md)                | Environment values (redacted), restart checklist, open items |
| [**Gate documents**](../gates/readme-lab-instructions.md)          | The original step-by-step lab                                |
| [**Troubleshooting index**](../reports/troubleshooting-index.md)   | Every problem found so far, with diagnosis and fix           |
| [**PowerShell troubleshooting reference**](powershell_homework.md) | Commands for each layer                                      |
| [**What Is Azure Arc**](What%20Is%20Azure%20Arc.md)                | Background on Arc                                            |
| [**Instructor feedback**](../deliverables/instructor-feedback.md)  | Known issues in the course material and scripts              |
