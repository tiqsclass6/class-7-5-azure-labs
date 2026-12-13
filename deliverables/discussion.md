# **Lab Discussion Log — SEIR-1 Cross-Cloud IAM**

Working notes from the Claude Code session that walked through Gates 1–7.
All paths in this file are relative to the lab root.

---

## **Resume This Session**

**Session ID:** `b622bbcc-e6b0-429b-a68a-e4ee8037417c`

From this lab folder:

```bash
cd ~/Documents/TheoWAF/class7.5/GCP/Terraform/azure-labs/cross-cloud-iam-lab

# Resume this exact session
claude --resume b622bbcc-e6b0-429b-a68a-e4ee8037417c

# Or: continue the most recent session in this folder
claude --continue
```

`--continue` (`-c`) takes **no** ID — it reopens the most recent conversation in
the current folder. To pick a specific session, use `--resume <session-id>`
(`-r`). Running `claude --resume` with no ID shows a session picker.

Claude also keeps persistent memory for this folder, so a brand-new session
will still recall the lab's environment values and current state.

---

## **Status (as of 2026-11-10)**

| **Gate** | **Topic**                                    | **Status** |
|----------|----------------------------------------------|------------|
| **1**    | GCP Windows Server 2025 VM                   | Complete   |
| **2**    | Azure Arc onboarding                         | Complete   |
| **3**    | Entra device identity (`AADLoginForWindows`) | Complete   |
| **4**    | Entra user                                   | Complete   |
| **5**    | Direct user RBAC (allow / deny / allow)      | Complete   |
| **6**    | Group-based RBAC (in / out / in)             | Complete   |
| **7**    | Revocation (login denied)                    | Complete   |

Verifier results:

| **Verifier**                           | **Result**                  | **Report**                            |
|----------------------------------------|-----------------------------|---------------------------------------|
| **`python/1-4-verify_all_gates.py`**   | 37 PASS / 0 FAIL / 4 MANUAL | `reports/all_gates_verification.json` |
| **`python/verify_final_all_gates.py`** | 49 PASS / 0 FAIL / 5 MANUAL | `reports/final_all_gates_report.json` |

**Current infrastructure state (2026-12-13):** the VM is **STOPPED** (`TERMINATED`, not
deleted) and protected from deletion, so only its disk is billed. Its ephemeral external
IP was released. The lab stays paused until grading is done. Terraform has managed it since
2026-12-12, when the VM's GCP service account was also removed.

---

## **Environment Values**

| **Item**                    | **Value**                                                          |
|-----------------------------|--------------------------------------------------------------------|
| **GCP project**             | `class-6-5-tiqs`                                                   |
| **GCP account**             | `<GCP_ADMIN_ACCOUNT>`                                              |
| **Zone / network**          | `us-central1-a` / `default`                                        |
| **VM**                      | `seir-crosscloud-01` (`e2-standard-2`, 50 GB `pd-balanced`)        |
| **VM external IP**          | Was `<VM_PUBLIC_IP>` (released on stop; new IP on restart)         |
| **Local admin**             | `seir-local-admin`                                                 |
| **RDP firewall rule**       | `seir-allow-rdp` → `<HOME_IP>/32`, tag `seir-rdp`                  |
| **`default-allow-rdp`**     | **Disabled** (was open to `0.0.0.0/0`)                             |
| **Azure subscription**      | `tiqs-az-subscription` (`<SUBSCRIPTION_ID>`)                       |
| **Tenant**                  | `<TENANT_ID>`                                                      |
| **Resource group / region** | `SEIR-ARC-RG` / `eastus`                                           |
| **Arc managed identity**    | `ff572c0b-ad36-4207-8740-0ea5c964117f`                             |
| **Entra device ID**         | `fc0c20fd-6a96-4d02-a430-49baef6db27c`                             |
| **Entra user**              | `tiqs-devsecops@tiqs.net` (`0f52a134-d673-43ca-b0b5-82bde364f0c9`) |
| **Security group**          | `SEIR_ARC_Users` (`4effd135-e7d9-48da-9eb8-5024365ef87b`)          |
| **VM login role**           | **Removed** (Gate 7 final state)                                   |

Arc resource ID:

```text
/subscriptions/<SUBSCRIPTION_ID>/resourceGroups/SEIR-ARC-RG/providers/Microsoft.HybridCompute/machines/seir-crosscloud-01
```

Do not confuse the lab user with the pre-existing similar accounts:
`<AZURE_ADMIN_UPN>`,
`TIQS-DevSecOps-AWS@theinternationalquietstorm.com`,
and `<GCP_ADMIN_UPN>`. Always select by UPN or object ID.

---

## **Restart Checklist**

Terraform manages the VM, the firewall rule, and the login role, so change them there. A change
made with `gcloud`, `az`, or a portal is put back by the next apply.

1. Check your home IP:

   ```bash
   curl -sS --ssl-no-revoke https://api.ipify.org; echo
   ```

2. In `terraform/terraform.tfvars`, set `vm_running = true`. If your home IP changed, also set
   `rdp_source_cidr` to `<NEW_HOME_IP>/32`. Then start the VM and get its new IP:

   ```bash
   cd terraform
   terraform workspace select root
   terraform plan     # expect 0 to add and 0 to destroy
   terraform apply
   terraform output -raw external_ip
   ```

3. Update the hosts entry (Administrator PowerShell, workstation):

   ```powershell
   $hosts = "C:\Windows\System32\drivers\etc\hosts"
   (Get-Content $hosts) -replace '^\S+\s+seir-crosscloud-01$', "NEW_VM_IP`tseir-crosscloud-01" | Set-Content $hosts
   ```

4. Wait for Arc to reconnect (a few minutes):

   ```bash
   az connectedmachine show --name seir-crosscloud-01 --resource-group SEIR-ARC-RG \
       --query "{Name:name,Status:status}" -o table
   ```

5. Re-verify:

   ```bash
   python python/verify_final_all_gates.py --user-upn tiqs-devsecops@tiqs.net \
       --report reports/final_all_gates_report.json
   ```

**Logging in while Gate 7 is in effect:** Entra login is intentionally denied.
Use the local account instead — `mstsc`, web-account sign-in **off**, user
`.\seir-local-admin`. Lost password:
`gcloud compute reset-windows-password seir-crosscloud-01 --zone=us-central1-a --user=seir-local-admin`.

**To show a working Entra login** (Gate 6 state), set `gate = 6` in
`terraform/identity/terraform.tfvars` and apply. This gives the role back to the **group**,
not the user:

```bash
cd terraform/identity
terraform workspace select identity
terraform plan     # expect 1 to add and 0 to destroy
terraform apply
```

This breaks the Gate 7 checks in the final verifier. Set `gate = 7` and apply again afterward.

**When you are finished,** set `vm_running = false` in `terraform/terraform.tfvars` and apply
again to stop the VM.

---

## **Workstation Gotchas**

| **Gotcha**                                                      | **Fix**                                                          |
|-----------------------------------------------------------------|------------------------------------------------------------------|
| **`az ... --scope /subscriptions/...` → `MissingSubscription`** | `az() { MSYS_NO_PATHCONV=1 command az "$@"; }`                   |
| **`gcloud` → `C:\c\Program Files ...` not found**               | Never `export MSYS_NO_PATHCONV=1` globally                       |
| **`curl` → `CRYPT_E_NO_REVOCATION_CHECK`**                      | Add `--ssl-no-revoke`                                            |
| **`!` commands run in workstation bash**                        | `azcmagent`, `Get-Service`, `dsregcmd` must run in VM PowerShell |
| **Extension state blank**                                       | Query `properties.provisioningState`                             |
| **`userType` / `accountEnabled` blank**                         | `az rest` to Graph with `$select`                                |
| **`az ad device list` not found**                               | `az rest` to Graph `/devices`                                    |
| **Web-account RDP `AADSTS293004`**                              | Connect to `seir-crosscloud-01` (Entra device name), not the IP  |

---

## **Files Created or Changed**

| **File**                                  | **Change**                                                                                 |
|-------------------------------------------|--------------------------------------------------------------------------------------------|
| **`CLAUDE.md`**                           | Created — guidance for Claude Code in this repo                                            |
| **`python/1-4-verify_all_gates.py`**      | Fixed for Windows `.CMD` launch, user query, device query, `--all` flag                    |
| **`python/verify_final_all_gates.py`**    | Same four fixes                                                                            |
| **`evidence/gate01` … `evidence/gate07`** | Created — screenshot folders                                                               |
| **`reports/`**                            | Created — verifier JSON reports moved here                                                 |
| **`reports/troubleshooting-*.md`**        | 8 troubleshooting reports                                                                  |
| **`reports/troubleshooting-index.md`**    | Index of all troubleshooting reports                                                       |
| **`deliverables/discussion.md`**          | This file                                                                                  |
| **`gates/`, `python/`, `deliverables/`**  | Created 2026-11-16 — gate docs, verifier scripts, and this log moved here                  |
| **`README.md`**                           | Rewritten as the student deliverable; original saved as `gates/readme-lab-instructions.md` |

Original (unmodified) verifier scripts were backed up to the session scratchpad:
`C:\Users\<USER>\AppData\Local\Temp\claude\011ca066b4940d99\b622bbcc-e6b0-429b-a68a-e4ee8037417c\scratchpad\`.
That folder is temporary and may be cleaned up by the system.

---

## **Open Items**

| **Item**                                                                   | **Where**                                       |
|----------------------------------------------------------------------------|-------------------------------------------------|
| **~~`50206`~~ resolved 2026-11-16: first-connection consent prompt**       | `reports/troubleshooting-gate5-aadsts293004.md` |
| **~~Screenshots~~ done 2026-11-17, reviewed again 2026-12-13: 33 images** | `evidence/`                                     |
| **~~Report doc/script bugs~~ done 2026-11-17**                             | `deliverables/instructor-feedback.md`           |
| **Final cleanup (only when done): hosts entry, VM, Arc, user, group**      | Not started — do not delete before grading      |
