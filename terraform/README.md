# **SEIR-1 Cross-Cloud IAM Lab in Terraform**

This folder builds the same lab as the gate documents, with the same names, so the gate documents and both Python verifiers work unchanged.

**Status (2026-12-12):** both configurations pass `terraform validate` and `terraform plan`, and they match the lab that was built by hand apart from the differences listed below. On the same date, both took over that lab. Each apply reported 3 imported, 0 added, 1 changed, 0 destroyed, and a plan afterward showed no changes. A later apply removed the VM's GCP service account. **A new build has not been applied**, so building from scratch, `connect_arc.ps1`, and `terraform destroy` are untested.

**Current state (2026-12-13):** paused until grading is done, with the VM stopped (`vm_running = false`) and deletion protection on (`protect_vm = true`). Do not remove the lab before then: a rebuild gets new IDs that would not match the existing evidence.

> **Already built the lab by hand?** Take it over instead of building a second one. See [Take over a hand-built lab](#take-over-a-hand-built-lab). A new build uses the same names, so it fails while the old lab exists.

---

## **What is covered**

There are two configurations with separate state. The second one needs the Arc machine, which is created from inside the VM between the two.

| **Folder**            | **Builds**                                                                | **Gates**     | **Cost**                            |
|-----------------------|---------------------------------------------------------------------------|---------------|-------------------------------------|
| `terraform/`          | GCP VM, RDP firewall rule, Azure resource group                           | 1, start of 2 | VM and disk billed while they exist |
| `terraform/identity/` | Entra login extension, Entra user, security group, membership, login role | 3 to 7        | Free                                |

One setting, `gate`, moves `identity/` through the lab:

| **`gate`** | **What exists**                       | **Who can sign in over RDP** |
|------------|---------------------------------------|------------------------------|
| **3**      | Login extension and Entra device      | Nobody                       |
| **4**      | Plus the Entra user                   | Nobody                       |
| **5**      | Plus the login role on the user       | The user                     |
| **6**      | Plus the group; the role moves to it  | Members of the group         |
| **7**      | Same as gate 6, with the role removed | Nobody                       |

### **What stays manual, and why**

| **Gate**   | **Step**                          | **Why Terraform does not do it**                                                              |
|------------|-----------------------------------|-----------------------------------------------------------------------------------------------|
| **1**      | Create the local administrator    | `gcloud` generates the password, which would otherwise end up in Terraform state              |
| **2**      | Connect the server to Azure Arc   | Sign-in happens in a browser on the VM. Automating it would put a secret in the VM's settings |
| **4**      | Set the user's temporary password | Terraform stores a random one in state, so it is replaced in the Entra admin center           |
| **5 to 7** | The RDP sign-in tests             | These prove behavior, so a person has to do them                                              |

### **Differences from the hand-built lab**

| **Difference**                                   | **Reason**                                                                                                                                                                     |
|--------------------------------------------------|--------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| **The VM has no GCP service account**            | Nothing in the lab calls a GCP API from the VM. `gcloud` attaches the default one, which could let anyone signed in to the VM read the project's storage. An import removes it |
| **The VM is protected from deletion**            | The `protect_vm` setting. It also blocks deletion from `gcloud` and the console                                                                                                |
| **The user's alias comes from the sign-in name** | The hand-built user has a custom alias and display name. Neither affects the lab                                                                                               |

---

## **Scripts**

| **Script**                                                                   | **Run it in**                          | **What it does**                                                                                  |
|------------------------------------------------------------------------------|----------------------------------------|---------------------------------------------------------------------------------------------------|
| [`scripts/preflight.sh`](scripts/preflight.sh)                               | Git Bash, before each first apply      | Read-only. Checks sign-ins, APIs, leftovers, and any firewall rule that opens RDP to the internet |
| [`scripts/connect_arc.ps1`](scripts/connect_arc.ps1)                         | PowerShell as Administrator, in the VM | Installs the Arc agent, after checking Microsoft's signature, and connects the server             |
| [`../python/1-4-verify_all_gates.py`](../python/1-4-verify_all_gates.py)     | Git Bash, after gate 4                 | Checks Gates 1 to 4                                                                               |
| [`../python/verify_final_all_gates.py`](../python/verify_final_all_gates.py) | Git Bash, after gate 7                 | Checks the final state                                                                            |

---

## **Take over a hand-built lab**

This puts the existing VM and its Azure and Entra objects under Terraform. It builds nothing and deletes nothing. Stop the VM first, because its service account can only be removed while it is stopped. The lab must be at its final state, Gate 7.

Sign in and copy the two example settings files as in steps 1, 2, and 6 below, then set these values:

| **File**                              | **Settings**                                                                                    |
|---------------------------------------|-------------------------------------------------------------------------------------------------|
| `terraform/terraform.tfvars`          | `import_existing = true`, `protect_vm = true`, and `vm_running = false`                         |
| `terraform/identity/terraform.tfvars` | `import_existing = true`, `gate = 7`, `create_user = false`, and the existing user's `user_upn` |

`rdp_source_cidr` must match the existing firewall rule, or the apply changes the rule.

```bash
cd terraform
terraform init
terraform workspace select -or-create root
bash scripts/preflight.sh
terraform plan        # expect 3 to import, 0 to add, 1 to change, 0 to destroy
terraform apply

cd identity
terraform init
terraform workspace select -or-create identity
bash ../scripts/preflight.sh identity
terraform plan        # expect 3 to import, 0 to add, 1 to change, 0 to destroy
terraform apply
```

**If either plan shows anything to add or destroy, stop and do not apply.**

| **The one change in** | **What it is**                                                                               |
|-----------------------|----------------------------------------------------------------------------------------------|
| `terraform/`          | Turns on deletion protection for the VM and removes its GCP service account                  |
| `terraform/identity/` | A Terraform-only setting that refuses duplicate group names. The group itself stays the same |

A warning that the Arc machine is not Connected is expected while the VM is stopped.

Afterward, Terraform owns these objects. **`terraform destroy` in `identity/` deletes the real group and login extension, with no safeguard.** The VM is protected until you turn `protect_vm` off. To start the VM, set `vm_running = true` and apply.

---

## **Run the lab**

These steps build a new lab.

You need Terraform 1.10 or later, `gcloud`, `az`, and Python. Run the commands in **Git Bash** unless a step says otherwise.

### **1. Sign in**

```bash
gcloud auth login
gcloud config set project <gcp-project-id>
gcloud auth application-default login
az login
az account set --subscription <subscription-id>
```

Terraform uses the third command's sign-in, which is separate from the first.

### **2. Fill in the settings**

```bash
cd terraform
cp terraform.tfvars.example terraform.tfvars
```

Edit `terraform.tfvars`. Git ignores it. If you are not using the original lab's bucket, also change `bucket` in both `1-backend.tf` files to a private GCS bucket of your own with versioning turned on. `rdp_source_cidr` is your workstation's public IP address followed by `/32`.

### **3. Build the VM**

```bash
terraform init
terraform workspace select -or-create root
bash scripts/preflight.sh
terraform plan        # expect 3 to add, 0 to change, 0 to destroy
terraform apply       # billing starts here
```

### **4. Create the local administrator and sign in**

Give Windows a few minutes to finish starting, then run the command that this prints:

```bash
terraform output -raw reset_password_command
```

It shows the password once. Keep it out of screenshots and files. Connect with `mstsc` to the address from `terraform output -raw external_ip`, as `.\seir-local-admin`.

### **5. Connect the server to Azure Arc**

Copy `scripts/connect_arc.ps1` to the VM. In the VM, open PowerShell as Administrator and run:

```powershell
powershell -ExecutionPolicy Bypass -File .\connect_arc.ps1 -SubscriptionId <subscription-id> -TenantId <tenant-id>
```

Sign in when the browser opens. It finishes with `Agent Status : Connected`.

### **6. Build gates 3 to 7**

```bash
cd identity
cp terraform.tfvars.example terraform.tfvars     # then edit it; leave gate = 3
terraform init
terraform workspace select -or-create identity
bash ../scripts/preflight.sh identity
terraform apply
```

Then raise `gate` in `identity/terraform.tfvars` one number at a time, and run `terraform apply` after each change.

| **`gate`** | **After the apply**                                                                                                                              |
|------------|--------------------------------------------------------------------------------------------------------------------------------------------------|
| **3**      | In the VM, `dsregcmd /status` shows `AzureAdJoined : YES`                                                                                        |
| **4**      | In the Entra admin center, reset the user's password. Sign in once at `https://myaccount.microsoft.com` to change it. Run the Gates 1–4 verifier |
| **5**      | Add the hosts entry from [Gate 5](../gates/gate5.md), then sign in over RDP as the user. For the removal test, go back to `4`, then to `5`       |
| **6**      | Sign in again. For the group test, set `user_in_group` to `false`, then to `true`, with an apply each time                                       |
| **7**      | A fresh sign-in is refused. Run the final verifier                                                                                               |

Do not go below `4` once the user exists, or below `6` once the group exists, unless you mean to delete them. Going from `6` to `5` deletes the group. Do not change `create_user` partway through, because that also deletes the user.

Change access through these settings and not in the portal. Otherwise the next apply puts back what you removed. The one exception is disabling the user's account, which Terraform leaves alone.

### **7. Run the verifiers**

From the lab root:

```bash
python python/1-4-verify_all_gates.py --user-upn <user-upn> --report reports/all_gates_verification.json
python python/verify_final_all_gates.py --user-upn <user-upn> --report reports/final_all_gates_report.json
```

The hand-built lab returned 37 PASS after gate 4 and 49 PASS after gate 7, with no failures. A Terraform build should match. These commands overwrite the existing reports, so use another file name to keep them.

### **8. Pause the lab**

Set `vm_running = false` in `terraform/terraform.tfvars` and run `terraform apply`. Compute charges stop, but the disk is still billed. The VM gets a new external IP when it starts again, so update your hosts entry.

### **9. Remove the lab**

Keep the VM running until step c, and follow this order:

| **Step** | **Do this**                                                                                                                                                                             |
|----------|-----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| **a**    | In `terraform/identity`, run `terraform destroy`. This deletes the login extension, role, and group, and the user if Terraform created it                                               |
| **b**    | In the VM, as `.\seir-local-admin`, run `azcmagent disconnect` in PowerShell opened as Administrator                                                                                    |
| **c**    | In `terraform/`, set `protect_vm = false` and run `terraform apply`. Then run `terraform destroy`. This permanently deletes the VM, its disk, the firewall rule, and the resource group |
| **d**    | In the Entra admin center, delete the `seir-crosscloud-01` device. A leftover device makes the next build fail at Gate 3                                                                |
| **e**    | Remove the hosts entry from your workstation                                                                                                                                            |

If you imported the lab, set `import_existing = false` in both files before you build again.

---

## **State and Secrets**

- **State is in a private GCS bucket**, `class-7-5-assignments`, which keeps older versions of each file. It holds the subscription ID, object IDs, and IP addresses, so do not make the bucket public.
  - `terraform/` uses workspace `root`: `cross-cloud-iam-identity/root.tfstate`
  - `terraform/identity/` uses workspace `identity`: `cross-cloud-iam-identity/identity.tfstate`
- **The workspace matters.** GCS names each file after its workspace. Both configurations stop with an error in any other one.
- **`terraform.tfvars` stays on your computer.** Git ignores it, along with saved plans and any local state.
- **The local administrator's password is never in state.**
- **The Entra user's first password is in state**, but it is random and stops working when you reset it in gate 4.
- **No Azure sign-in secret exists** for Arc, because onboarding uses the browser.

---

## **Troubleshooting**

| **Problem**                                                 | **Likely cause and fix**                                                                                                                           |
|-------------------------------------------------------------|----------------------------------------------------------------------------------------------------------------------------------------------------|
| **`No valid value for ...` from preflight**                 | Run `terraform init` in that folder, then check `terraform.tfvars`                                                                                 |
| **`Wrong workspace`**                                       | In `terraform/`, run `terraform workspace select root`. In `identity/`, run `terraform workspace select identity`                                  |
| **Preflight says RDP is open to the internet**              | A broader rule, usually `default-allow-rdp`, overrides the `/32` rule. See the [firewall report](../reports/troubleshooting-gate1-rdp-firewall.md) |
| **RDP times out**                                           | Your public IP may have changed. Update `rdp_source_cidr` and apply                                                                                |
| **`external_ip` is empty or old**                           | Run `terraform apply -refresh-only`                                                                                                                |
| **Warning: `The Arc machine is not Connected`**             | The VM is stopped or still starting. Revoking access still works                                                                                   |
| **Web account sign-in fails with `AADSTS293004`**           | Connect to `seir-crosscloud-01`, not the IP address. See the [report](../reports/troubleshooting-gate5-aadsts293004.md)                            |
| **`terraform destroy` says deletion protection is enabled** | Working as intended. Do step 9c only if you mean to delete the VM for good                                                                         |
| **Importing says an object does not exist**                 | It was deleted or has another name. Set `import_existing = false` if nothing is left to import                                                     |
| **Removing the resource group is refused**                  | The Arc machine is still in it. Do step 9b first                                                                                                   |
| **The VM shows no change after a new Windows image**        | Expected. Image changes are ignored, so a joined server is never replaced                                                                          |
