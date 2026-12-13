# **Balerica Bank in Terraform**

This folder builds the same lab as `make deploy`, with the same names and tags, so the gate documents and the checker work unchanged.

**Status (2026-12-12):** both configurations pass `terraform validate` and `terraform plan` against the lab account. The infrastructure plan creates 40 resources. **Neither has been applied yet**, so the domain join and the password step below are untested in a live build.

> **Use Terraform or `make deploy`, not both at once.** They create resources with the same names. Remove one build before you start the other. Do not run `make cleanup` or `make teardown` on a Terraform build, because they delete resources Terraform still tracks.

---

## **What is covered**

There are two configurations with separate state, so removing the billable lab never removes the identity connections.

| **Folder**            | **Builds**                                                                                                               | **Gates**  | **Cost**               |
|-----------------------|--------------------------------------------------------------------------------------------------------------------------|------------|------------------------|
| `terraform/`          | Network, NAT gateway, EC2 role, Managed AD, `BALBANK-APP01` and its domain join, `NOT-BALERICA-TEST01` (stopped), tags   | 01, 02, 08 | Billed while it exists |
| `terraform/identity/` | The three Entra groups, their assignment to the Entra app, the `BalericaBank-Operator` permission set and its assignment | 07, 09     | Free                   |

### **What stays manual, and why**

| **Gate**  | **Step**                                         | **Why Terraform does not do it**                                                                                |
|-----------|--------------------------------------------------|-----------------------------------------------------------------------------------------------------------------|
| **03**    | Enable the Identity Center organization instance | Enabled once per organization, in the AWS console                                                               |
| **04**    | Create the Entra gallery app                     | Microsoft Graph refused to create it from the gallery template during this lab, so it was created in the portal |
| **05**    | Complete SAML and change the identity source     | The identity source is changed in the AWS console                                                               |
| **06**    | Enable SCIM                                      | Terraform would store the SCIM token in its state file                                                          |
| **07**    | Add people to the groups                         | If Terraform managed members, its next run would restore the access Gate 12 removes                             |
| **10–12** | Access and revocation tests                      | These prove behavior, so a person and the checker run them                                                      |

---

## **Scripts**

Run these in **Git Bash**.

| **Script**                                                                               | **When**             | **What it does**                                                                                         |
|------------------------------------------------------------------------------------------|----------------------|----------------------------------------------------------------------------------------------------------|
| [`scripts/preflight.sh`](scripts/preflight.sh)                                           | Before apply         | Read-only. Checks the AWS account and the password secret, and that no `make deploy` build is in the way |
| [`scripts/post_apply.sh`](scripts/post_apply.sh)                                         | After apply          | Sets the directory Admin password from Secrets Manager and confirms the domain join                      |
| [`../python/Final_All_Gates_Checker.py`](../python/Final_All_Gates_Checker.py)           | After sign-in        | Checks Gates 01–12. Run it with `make check` and `make check-revoked` from the repo root                 |
| [`../policies/balerica_operator_policy.json`](../policies/balerica_operator_policy.json) | Read by `identity/`  | The Operator policy. Terraform fills in `<AWS_ACCOUNT_ID>`                                               |
| [`../policies/trust.json`](../policies/trust.json)                                       | Read by `terraform/` | Trust policy for the EC2 role                                                                            |

---

## **Run the lab**

If the Entra app, SAML, SCIM, groups, and permission set already exist, as they do in the original lab account, do steps 1 to 3, skip step 4, and go to step 5. Applying `identity/` there fails, because the groups and the permission set already exist.

### **1. Set the account and tenant**

```bash
export EXPECTED_ACCOUNT_ID=<12-digit-account-id>
export EXPECTED_TENANT_ID=<entra-tenant-id>
export TF_VAR_expected_account_id="$EXPECTED_ACCOUNT_ID"
export TF_VAR_expected_tenant_id="$EXPECTED_TENANT_ID"
```

Terraform stops if the AWS login is for a different account. The secret `balerica/directory-admin-password` must already exist (see [RUNBOOK section 1](../docs/RUNBOOK.md)).

### **2. Build the infrastructure**

```bash
cd terraform
bash scripts/preflight.sh
terraform init
terraform plan        # expect 40 to add, 0 to change, 0 to destroy
terraform apply       # billing starts here; the directory alone takes about 35 minutes
```

### **3. Set the directory password and confirm the join**

```bash
bash scripts/post_apply.sh
```

Do not skip this. Until it runs, the directory's Admin password is a random value that does not match Secrets Manager.

### **4. Build the identity side (new accounts only)**

| **Step** | **Do this**                                                                                                      |
|----------|------------------------------------------------------------------------------------------------------------------|
| **a**    | Enable Identity Center as an organization instance ([Gate 03](../gates/gate03.md))                               |
| **b**    | `cd identity`, then `terraform init` and `terraform apply`. This creates the three Entra groups                  |
| **c**    | Create the gallery app, then complete SAML ([Gate 04](../gates/gate04.md), [Gate 05](../gates/gate05.md))        |
| **d**    | `terraform apply -var assign_groups_to_app=true`                                                                 |
| **e**    | Enable SCIM, then wait until `AWS_Balerica_Operators` appears in Identity Center ([Gate 06](../gates/gate06.md)) |
| **f**    | `terraform apply -var assign_groups_to_app=true -var create_operator_access=true`                                |
| **g**    | Add the test user to `AWS_Balerica_Operators` ([RUNBOOK section 4](../docs/RUNBOOK.md))                          |

From step d onward, keep the earlier settings on every run. Leaving one out tells Terraform to delete what it created. Copying `terraform.tfvars.example` to `terraform.tfvars` and changing the values there avoids that.

### **5. Check the result**

From the repo root:

```bash
aws sso login --profile balerica-operator
make check USER_UPN=<test-user-upn> OPERATOR_PROFILE=balerica-operator
```

The three `make deploy` builds each returned 105 PASS, 0 FAIL, and 0 ERROR. A Terraform build should match. For Gate 12, follow [RUNBOOK section 7](../docs/RUNBOOK.md).

### **6. Remove the lab**

```bash
cd terraform
terraform destroy
```

This permanently deletes the servers, directory, NAT gateway, network, and EC2 role. It does not touch `identity/`. Destroy `identity/` only if you are finished with the lab for good.

---

## **State and secrets**

- **State is local and excluded from Git**, along with `*.tfvars` and saved plans. State holds the account ID.
- **The real directory password is never in state.** The AWS provider records the password it creates the directory with, so Terraform uses a random one and `post_apply.sh` replaces it.
- **The SCIM token is never in Terraform**, because that step is manual.

---

## **Troubleshooting**

| **Problem**                                               | **Likely cause and fix**                                                                                                                                   |
|-----------------------------------------------------------|------------------------------------------------------------------------------------------------------------------------------------------------------------|
| **`AWS account ID not allowed`**                          | The AWS login is for another account. Sign in to the lab account                                                                                           |
| **Preflight reports an existing VPC, directory, or role** | A `make deploy` build is still there. Run `make teardown`, then try again                                                                                  |
| **The domain join times out**                             | Check that `BALBANK-APP01` is Online in Systems Manager, then read the `balerica-domain-join` association history. Running `terraform apply` again resumes |
| **`identity/` says a group already exists**               | The groups were created by `make deploy` or an earlier run. Skip step 4, or import them                                                                    |
| **`BALBANK-APP01` shows no change after a new AWS image** | Expected. Image changes are ignored, so a joined server is never replaced                                                                                  |
