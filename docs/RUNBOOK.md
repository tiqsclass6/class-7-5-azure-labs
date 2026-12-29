# **Runbook: One Entra ID User for AWS and Google Cloud**

Step-by-step procedure to deploy, test, revoke, and remove the project with Terraform. The overview is in [**README.md**](../README.md).

All commands run from **Git Bash** on Windows. In PowerShell, the `\` line breaks and `\$` in these commands fail.

Commands use shell variables such as `$TENANT_ID`, loaded once in [**section 2.0**](#20-load-the-values-once-per-git-bash-window) from `terraform/terraform.tfvars` and your current logins. Copy each block exactly as written; nothing needs editing, and no real ID has to be typed or pasted. Text in angle brackets, such as `<TENANT_ID>`, appears only in comments and descriptions.

---

## **Contents**

Follow sections 1 to 12 in order. Sections 7 to 11 need a live deployment.

### **Status**

- [**Current status**](#current-status)

### **Deploy**

- [**1. Configure**](#1-configure)
- [**2. Preflight (read-only)**](#2-preflight-read-only)
  - [**2.0 Load the values (once per Git Bash window)**](#20-load-the-values-once-per-git-bash-window)
  - [**2.1 Tools**](#21-tools)
  - [**2.2 Microsoft Entra ID**](#22-microsoft-entra-id)
  - [**2.3 Google Cloud**](#23-google-cloud)
  - [**2.4 AWS**](#24-aws)
  - [**2.5 Terraform**](#25-terraform)
- [**3. Prepare a rebuild (skip on a first deployment)**](#3-prepare-a-rebuild-skip-on-a-first-deployment)
  - [**3.1 Check the workforce pool**](#31-check-the-workforce-pool)
  - [**3.2 Restore a deleted pool and provider**](#32-restore-a-deleted-pool-and-provider)
  - [**3.3 Let stage 1 import them**](#33-let-stage-1-import-them)
  - [**3.4 Delete the old AWS user**](#34-delete-the-old-aws-user)
- [**4. Stage 1: user, MFA, Google Cloud, AWS app assignment**](#4-stage-1-user-mfa-google-cloud-aws-app-assignment)
  - [**4.1 Verify Entra**](#41-verify-entra)
  - [**4.2 Verify Google Cloud**](#42-verify-google-cloud)
- [**5. AWS access: SCIM sync and stage 2**](#5-aws-access-scim-sync-and-stage-2)
  - [**5.1 SCIM sync to AWS**](#51-scim-sync-to-aws)
  - [**5.2 Stage 2: AWS permission set**](#52-stage-2-aws-permission-set)
- [**6. First sign-in and access tests**](#6-first-sign-in-and-access-tests)
  - [**6.1 Password and MFA**](#61-password-and-mfa)
  - [**6.2 AWS**](#62-aws)
  - [**6.3 Google Cloud**](#63-google-cloud)
  - [**6.4 Sign-in logs**](#64-sign-in-logs)

### **Check and test (while deployed)**

- [**7. Gate checks**](#7-gate-checks)
  - [**7.1 Run it**](#71-run-it)
  - [**7.2 Reading the results**](#72-reading-the-results)
  - [**7.3 Offline tests**](#73-offline-tests)
  - [**7.4 First run (2026-12-20)**](#74-first-run-2026-12-20)
- [**8. AI audit agent in Entra**](#8-ai-audit-agent-in-entra)
  - [**8.1 Test the permissions**](#81-test-the-permissions)
  - [**8.2 Stop the agent**](#82-stop-the-agent)
- [**9. Server login test (optional)**](#9-server-login-test-optional)
  - [**9.1 Create the VM**](#91-create-the-vm)
  - [**9.2 Log in as the new user**](#92-log-in-as-the-new-user)
  - [**9.3 Delete the VM**](#93-delete-the-vm)
- [**10. Add four users (optional)**](#10-add-four-users-optional)
  - [**10.1 Before you apply**](#101-before-you-apply)
  - [**10.2 Apply**](#102-apply)
  - [**10.3 Verify**](#103-verify)
  - [**10.4 First sign-in**](#104-first-sign-in)
  - [**10.5 Revoke an added user**](#105-revoke-an-added-user)
  - [**10.6 Remove the added users (keep the rest)**](#106-remove-the-added-users-keep-the-rest)
  - [**10.7 Teardown**](#107-teardown)
- [**11. Revocation test**](#11-revocation-test)

### **Remove**

- [**12. Teardown**](#12-teardown)
  - [**12.1 Before you start**](#121-before-you-start)
  - [**12.2 Tear down and keep the workforce pool**](#122-tear-down-and-keep-the-workforce-pool)
  - [**12.3 Tear down everything**](#123-tear-down-everything)
  - [**12.4 What happens, and checks afterwards**](#124-what-happens-and-checks-afterwards)

### **Separate project**

- [**13. OpenVAS on Google Cloud**](#13-openvas-on-google-cloud)
  - [**13.1 Before you start**](#131-before-you-start)
  - [**13.2 Stage 1: network, identities, bucket, registry, test target**](#132-stage-1-network-identities-bucket-registry-test-target)
  - [**13.3 Build the images and stage 2: MCP server**](#133-build-the-images-and-stage-2-mcp-server)
  - [**13.4 First scan of the test target**](#134-first-scan-of-the-test-target)
  - [**13.5 Reports**](#135-reports)
  - [**13.6 AI agents (MCP)**](#136-ai-agents-mcp)
  - [**13.7 Teardown**](#137-teardown)
  - [**13.8 Troubleshooting**](#138-troubleshooting)
  - [**13.9 Offline tests**](#139-offline-tests)

### **References**

- [**14. Evidence and masking**](#14-evidence-and-masking)
- [**15. Troubleshooting**](#15-troubleshooting)
  - [**15.1 Layers**](#151-layers)
  - [**15.2 Known problems**](#152-known-problems)
  - [**15.3 Commands**](#153-commands)
- [**16. Version history**](#16-version-history)

---

## **Current status**

**Nothing is deployed (2026-12-29, 15:30 UTC).** The last full run of this runbook passed, and everything was torn down afterwards.

| **Part**                                           | **Status**                                                                        | **Before the next deployment**      |
|----------------------------------------------------|-----------------------------------------------------------------------------------|-------------------------------------|
| **Main deployment** (sections 4 and 5)             | Torn down 2026-12-29, 06:58 UTC; Terraform state empty                            | Start with sections 1 and 3         |
| **Google workforce pool and provider**             | Deleted; Google keeps them until 2027-01-28                                       | Restore and import them (section 3) |
| **AWS test user**                                  | Disabled; the `CrossCloud_EntraID_Users` group is gone from AWS                   | Delete the old user (section 3.4)   |
| **Added users** (section 10)                       | Removed                                                                           | Nothing                             |
| **Server login test VM** (section 9)               | Deleted                                                                           | Nothing                             |
| **OpenVAS** (section 13)                           | Torn down 2026-12-29, 15:30 UTC; Terraform state empty; its empty project is kept | Use the kept project (section 13.1) |
| **Local settings** (both `terraform.tfvars` files) | Reset to the starting values on 2026-12-29                                        | Nothing; section 1 checks them      |

| **Last full run (2026-12-29)**      | **Result**                                      |
|-------------------------------------|-------------------------------------------------|
| **Sign-in with MFA**                | Passed for AWS and Google Cloud                 |
| **Gate checks**                     | 13 of 13 gates, 77 checks                       |
| **AI audit agent and server login** | Passed                                          |
| **Revocation**                      | Entra refused new sign-ins to both clouds       |
| **OpenVAS**                         | Scan finished; AI agent permission tests passed |

Update this section after every apply or destroy, and add a row to the [**version history**](#16-version-history). All earlier deployments, tests, and teardowns are listed there.

---

## **1. Configure**

In this runbook, command blocks have no comments, so you can paste them whole. What to expect is listed after each block.

Create the settings file. This keeps an existing file, which already holds the real values:

```bash
cd ~/Documents/TheoWAF/class7.5/GCP/Terraform/azure-labs/cross-cloud-iam-entra-id-user-deployment/terraform
[ -f terraform.tfvars ] || cp terraform.tfvars.example terraform.tfvars
git check-ignore -v terraform.tfvars
```

**Expect:** one line that names a `.gitignore` rule. No output means Git would track the file: stop.

- **New file:** fill in `tenant_id`, `aws_account_id`, and `gcp_organization_id`.
- **Existing file (rebuild):** the switches may still be set from the last deployment. Reset them:

```bash
cd "$(git rev-parse --show-toplevel)/terraform"
sed -i 's/^aws_group_synced.*/aws_group_synced = false/; s/^user_in_group.*/user_in_group    = true/; s/^vm_login_test.*/vm_login_test    = false/; s/^ai_agent_enabled.*/ai_agent_enabled = true/' terraform.tfvars
grep -E '^(aws_group_synced|user_in_group|vm_login_test|ai_agent_enabled)' terraform.tfvars
```

**Expect** (the order can differ):

```text
aws_group_synced = false
user_in_group    = true
vm_login_test    = false
ai_agent_enabled = true
```

- **No `vm_login_test` or `ai_agent_enabled` line:** fine, the defaults are the same.
- **No `aws_group_synced` line:** this is the wrong file. Run the block again from the `cd` line.

| **Setting**        | **Start with** | **Changes in**                                  |
|--------------------|----------------|-------------------------------------------------|
| `aws_group_synced` | `false`        | Section 5.2 (set to `true` after the SCIM sync) |
| `vm_login_test`    | `false`        | Section 9 (optional; set to `true`, then back)  |
| `user_in_group`    | `true`         | Section 11 (set to `false`, then back)          |
| `ai_agent_enabled` | `true`         | Section 8.2 (set to `false`, then back)         |

---

## **2. Preflight (read-only)**

Nothing in this section changes any cloud.

### **2.0 Load the values (once per Git Bash window)**

These come from the settings file ([**section 1**](#1-configure)).

```bash
cd ~/Documents/TheoWAF/class7.5/GCP/Terraform/azure-labs/cross-cloud-iam-entra-id-user-deployment
export CLOUDSDK_ACCESSIBILITY_SCREEN_READER=false

tfvar() { sed -nE "s/^$1 *= *\"([^\"]*)\".*/\1/p" terraform/terraform.tfvars; }
TENANT_ID=$(tfvar tenant_id)
AWS_ACCOUNT_ID=$(tfvar aws_account_id)
GCP_ORG_ID=$(tfvar gcp_organization_id)

printf '%-26s %s\n' \
  "VALUE" "LENGTH" \
  "Entra tenant ID" "${#TENANT_ID}" \
  "AWS account ID" "${#AWS_ACCOUNT_ID}" \
  "Google organization ID" "${#GCP_ORG_ID}"
```

It prints only the lengths, so no ID appears on screen or in a screenshot. The `export` line makes `gcloud` print tables instead of lists in this window only; leave it out if you use a screen reader.

**Expect:**

| **Value**                  | **Expect** |
|----------------------------|------------|
| **Entra tenant ID**        | 36         |
| **AWS account ID**         | 12         |
| **Google organization ID** | Not 0      |

### **2.1 Tools**

```bash
printf '%-26s %s\n' \
  "TOOL" "VERSION" \
  "Terraform" "$(terraform version | head -1)" \
  "Azure CLI" "$(az version --query '"azure-cli"' -o tsv)" \
  "Google Cloud CLI" "$(gcloud version | head -1)" \
  "AWS CLI" "$(aws --version)"
```

**Expect:** a version on every line, with Terraform 1.10 or later.

### **2.2 Microsoft Entra ID**

```bash
az login --tenant "$TENANT_ID" --output none
```

Azure CLI 2.61 and later opens a Windows sign-in window, not the browser (section 15.2). After signing in, run the checks:

```bash
GRAPH=https://graph.microsoft.com/v1.0
printf '%-26s %s\n' \
  "CHECK" "RESULT" \
  "Azure tenant" "$([ "$(az account show --query tenantId -o tsv)" = "$TENANT_ID" ] && echo OK || echo WRONG)" \
  "Domain verified" "$(az rest --method get --url "$GRAPH/domains?\$select=id,isVerified" --query "value[?id=='tiqs.net'].isVerified" -o tsv)" \
  "Test users found" "$(az ad user list --upn entra-id-test-user@tiqs.net --query "length(@)" -o tsv)" \
  "Licenses enabled" "$(az rest --method get --url "$GRAPH/subscribedSkus" --query "join(', ', value[?capabilityStatus=='Enabled'].skuPartNumber)" -o tsv)" \
  "AWS app needs assignment" "$(az ad sp list --display-name "AWS IAM Identity Center (successor to AWS Single Sign-On)" --query "[0].appRoleAssignmentRequired" -o tsv)"
```

**Expect:**

| **Check**                    | **Expect**                        | **Why**                                                                             |
|------------------------------|-----------------------------------|-------------------------------------------------------------------------------------|
| **Azure tenant**             | `OK`                              | You are signed in to the lab tenant                                                 |
| **Domain verified**          | `true`                            | The user's domain, `tiqs.net`, is ready                                             |
| **Test users found**         | `0`                               | The user must not exist yet                                                         |
| **Licenses enabled**         | Includes `AAD_PREMIUM_P2` (or P1) | Conditional Access needs it                                                         |
| **AWS app needs assignment** | `true`                            | The AWS app from `cross-cloud-iam-azure-to-aws-lab` exists; blank means it does not |

### **2.3 Google Cloud**

Workforce pools belong to the organization, so Terraform must run as the organization admin.

```bash
gcloud auth login
gcloud auth application-default login
```

Choose the organization admin account in the browser both times. The second login is Terraform's. Then run the checks:

```bash
GCP_ORG_ADMIN=$(gcloud config get-value account 2>/dev/null)
printf '%-26s %s\n' \
  "CHECK" "RESULT" \
  "Project organization" "$([ "$(gcloud projects describe class-6-5-tiqs --format='value(parent.id)')" = "$GCP_ORG_ID" ] && echo OK || echo WRONG)" \
  "Admin roles" "$(gcloud organizations get-iam-policy "$GCP_ORG_ID" --flatten="bindings[].members" --filter="bindings.members:user:$GCP_ORG_ADMIN" --format="value(bindings.role)" | tr -d '\r' | grep -E "workforcePoolAdmin|roles/owner" | paste -sd' ')" \
  "Terraform login domain" "$(curl -s "https://oauth2.googleapis.com/tokeninfo?access_token=$(gcloud auth application-default print-access-token)" | grep -o '"email": *"[^"]*"' | sed 's/.*@//; s/"//')" \
  "APIs enabled" "$(gcloud services list --project class-6-5-tiqs --enabled --filter="config.name:(iam.googleapis.com OR sts.googleapis.com OR iamcredentials.googleapis.com)" --format="value(config.name)" | tr -d '\r' | paste -sd' ')"
```

**Expect:**

| **Check**                  | **Expect**                                             | **Why**                                                                |
|----------------------------|--------------------------------------------------------|------------------------------------------------------------------------|
| **Project organization**   | `OK`                                                   | The project belongs to the organization in `terraform.tfvars`          |
| **Admin roles**            | `roles/iam.workforcePoolAdmin` or `roles/owner`        | Needed to manage the workforce pool                                    |
| **Terraform login domain** | The organization's domain, not `gmail.com`             | Terraform's login must be the same account; only the domain is printed |
| **APIs enabled**           | `iam`, `iamcredentials`, and `sts` (`.googleapis.com`) | The workforce pool uses them                                           |

### **2.4 AWS**

```bash
INSTANCE_ARN=$(aws sso-admin list-instances --query "Instances[0].InstanceArn" --output text)
SETS=$(for ps in $(aws sso-admin list-permission-sets --instance-arn "$INSTANCE_ARN" --query "PermissionSets[]" --output text); do
  aws sso-admin describe-permission-set --instance-arn "$INSTANCE_ARN" --permission-set-arn "$ps" \
    --query "PermissionSet.Name" --output text
done)
printf '%-26s %s\n' \
  "CHECK" "RESULT" \
  "AWS account" "$([ "$(aws sts get-caller-identity --query Account --output text)" = "$AWS_ACCOUNT_ID" ] && echo OK || echo WRONG)" \
  "BalericaBank-Operator" "$(grep -q '^BalericaBank-Operator' <<<"$SETS" && echo found || echo MISSING)"
```

**Expect:**

| **Check**                 | **Expect** |
|---------------------------|------------|
| **AWS account**           | `OK`       |
| **BalericaBank-Operator** | `found`    |

If the default credentials are not the lab account's admin, set `aws_profile` in `terraform.tfvars`.

### **2.5 Terraform**

```bash
cd "$(git rev-parse --show-toplevel)/terraform"
terraform init -upgrade
terraform fmt -check
terraform validate
```

**Expect:**

| **Command**               | **Expect**                                     |
|---------------------------|------------------------------------------------|
| `terraform init -upgrade` | `Terraform has been successfully initialized!` |
| `terraform fmt -check`    | No output                                      |
| `terraform validate`      | `Success! The configuration is valid.`         |

---

## **3. Prepare a rebuild (skip on a first deployment)**

A teardown leaves two things behind that block the next deployment: the workforce pool in Google Cloud and a disabled user in AWS. Clear both before stage 1.

### **3.1 Check the workforce pool**

```bash
cd "$(git rev-parse --show-toplevel)/terraform"
gcloud iam workforce-pools describe entra-cross-cloud-pool --location=global --format="table(state,expireTime)"
```

| **Result**                       | **Meaning**                                                | **Do**             |
|----------------------------------|------------------------------------------------------------|--------------------|
| `DELETED  <date>`                | Destroyed less than 30 days ago; restorable until `<date>` | 3.2, 3.3, then 3.4 |
| `ACTIVE`                         | Kept by section 12.2, or already restored                  | 3.3, then 3.4      |
| `NOT_FOUND` or a not found error | Purged after 30 days; the ID is free again                 | Skip to 3.4        |

### **3.2 Restore a deleted pool and provider**

```bash
gcloud iam workforce-pools undelete entra-cross-cloud-pool --location=global
gcloud iam workforce-pools providers describe entra-oidc --workforce-pool=entra-cross-cloud-pool --location=global --format="table(state)"
```

**If the provider's state is `DELETED`,** restore it too. If it is `ACTIVE`, skip this:

```bash
gcloud iam workforce-pools providers undelete entra-oidc --workforce-pool=entra-cross-cloud-pool --location=global
```

### **3.3 Let stage 1 import them**

This writes a temporary file of `import` blocks. Section 4 deletes it. Without it, stage 1 fails with 409 "already exists".

```bash
cd "$(git rev-parse --show-toplevel)/terraform"
cat > import-workforce.tf <<'EOF'
import {
  to = google_iam_workforce_pool.entra
  id = "locations/global/workforcePools/entra-cross-cloud-pool"
}

import {
  to = google_iam_workforce_pool_provider.entra
  id = "locations/global/workforcePools/entra-cross-cloud-pool/providers/entra-oidc"
}
EOF
```

### **3.4 Delete the old AWS user**

The old user would block the new one. SCIM disables the old user after a teardown, but it still holds the email. It is usually renamed to `<32 hex characters>entra-id-test-user@tiqs.net`; after a revocation test it can keep its normal name (seen on 2026-12-27), so these commands look for disabled users. Run them only when the project is torn down: a revoked user in a live deployment is disabled too. List it first:

```bash
STORE_ID=$(aws sso-admin list-instances --query "Instances[0].IdentityStoreId" --output text)
for name in entra-id-test-user; do
  aws identitystore list-users --identity-store-id "$STORE_ID" \
    --query "Users[?ends_with(UserName, '${name}@tiqs.net') && UserStatus=='DISABLED'].{User:UserName,Status:UserStatus}" --output table
done
```

**Expect:** one row per old user, with the status `DISABLED`. No rows means SCIM has not run since the teardown: wait up to 40 minutes and list again.

If you rebuild the added users too, add their names after `entra-id-test-user` in both loops.

If the list shows only old users, delete them. This is permanent:

```bash
for name in entra-id-test-user; do
  id=$(aws identitystore list-users --identity-store-id "$STORE_ID" \
    --query "Users[?ends_with(UserName, '${name}@tiqs.net') && UserStatus=='DISABLED'].UserId | [0]" --output text)
  [ -n "$id" ] && [ "$id" != "None" ] && aws identitystore delete-user --identity-store-id "$STORE_ID" --user-id "$id" && echo "deleted old $name"
done
```

---

## **4. Stage 1: user, MFA, Google Cloud, AWS app assignment**

```bash
cd "$(git rev-parse --show-toplevel)/terraform"
grep '^aws_group_synced' terraform.tfvars
terraform plan
terraform apply
```

**Expect** `aws_group_synced = false` first. If it is `true`, answer `no` to the apply and do section 1. Then compare the plan with this table:

| **Case**                                     | **Expect**                          |
|----------------------------------------------|-------------------------------------|
| First deployment, or the pool was purged     | 21 to add                           |
| Rebuild with the pool imported (section 3.3) | 2 to import, 19 to add, 1 to change |

Nine of the added resources are the AI audit agent (section 8). The one change points the provider at the new Google app. Stop if the plan wants to destroy anything.

**Only after the apply succeeds,** delete the temporary file from section 3.3 (if any) and check:

```bash
rm -f import-workforce.tf
terraform plan
```

**Expect:** `No changes. Your infrastructure matches the configuration.`

**Creates:** the generated password, the Entra user and group, the Google Cloud Entra app with its service principal and group assignment, the Conditional Access policy, the group's assignment to the AWS app, the workforce pool and provider, the project role, and the AI audit agent. The Google app gets admin consent for `openid`, `profile`, and `email` (`5-entra-gcp-app.tf`), so users do not see "Need admin approval".

### **4.1 Verify Entra**

```bash
cd "$(git rev-parse --show-toplevel)/terraform"
GROUP_ID=$(terraform output -raw group_object_id)
GRAPH=https://graph.microsoft.com/v1.0
APPS=$(az rest --method get --url "$GRAPH/groups/$GROUP_ID/appRoleAssignments" --query "value[].resourceDisplayName" -o tsv)
printf '%-26s %s\n' \
  "CHECK" "RESULT" \
  "User enabled" "$(az rest --method get --url "$GRAPH/users/entra-id-test-user@tiqs.net?\$select=accountEnabled" --query accountEnabled -o tsv)" \
  "Group members" "$(az ad group member list --group "$GROUP_ID" --query "join(', ', [].userPrincipalName)" -o tsv)" \
  "AWS app assigned" "$(grep -q '^AWS IAM Identity Center' <<<"$APPS" && echo yes || echo NO)" \
  "Google app assigned" "$(grep -q '^Google Cloud Workforce Identity Federation' <<<"$APPS" && echo yes || echo NO)" \
  "MFA policy" "$(az rest --method get --url "$GRAPH/identity/conditionalAccess/policies" --query "value[?displayName=='Require MFA for cross-cloud users'].state" -o tsv)"
```

**Expect:**

| **Check**               | **Expect**                                          |
|-------------------------|-----------------------------------------------------|
| **User enabled**        | `true`                                              |
| **Group members**       | `entra-id-test-user@tiqs.net` (and any added users) |
| **AWS app assigned**    | `yes`                                               |
| **Google app assigned** | `yes`                                               |
| **MFA policy**          | `enabled`                                           |

### **4.2 Verify Google Cloud**

```bash
cd "$(git rev-parse --show-toplevel)/terraform"
TENANT_ID=$(sed -n 's/^tenant_id *= *"\(.*\)"/\1/p' terraform.tfvars)
GROUP_ID=$(terraform output -raw group_object_id)
provider() { gcloud iam workforce-pools providers describe entra-oidc --workforce-pool=entra-cross-cloud-pool --location=global --format="value($1)"; }
printf '%-26s %s\n' \
  "CHECK" "RESULT" \
  "Workforce pool" "$(gcloud iam workforce-pools describe entra-cross-cloud-pool --location=global --format="value(state)")" \
  "Provider" "$(provider state)" \
  "Issuer is the lab tenant" "$([ "$(provider oidc.issuerUri)" = "https://login.microsoftonline.com/$TENANT_ID/v2.0" ] && echo OK || echo WRONG)" \
  "Response type" "$(provider oidc.webSsoConfig.responseType)" \
  "Group's project role" "$(gcloud projects get-iam-policy class-6-5-tiqs --flatten="bindings[].members" --filter="bindings.members:workforcePools/entra-cross-cloud-pool" --format="value(bindings.role,bindings.members)" | grep "/group/$GROUP_ID" | cut -f1)"
```

**Expect:**

| **Check**                    | **Expect**     |
|------------------------------|----------------|
| **Workforce pool**           | `ACTIVE`       |
| **Provider**                 | `ACTIVE`       |
| **Issuer is the lab tenant** | `OK`           |
| **Response type**            | `ID_TOKEN`     |
| **Group's project role**     | `roles/editor` |

---

## **5. AWS access: SCIM sync and stage 2**

### **5.1 SCIM sync to AWS**

Assigning the group to the AWS app put it in SCIM scope. The provisioning service copies the group and the user to AWS on its next cycle, which can take up to 40 minutes.

**To sync now (Entra admin center):**

1. **Enterprise applications** > **AWS IAM Identity Center (successor to AWS Single Sign-On)** > **Provisioning** > **Provision on demand**.
2. Search for and select the group **CrossCloud_EntraID_Users**, select the member, then **Provision**.
3. Expect **Success** for the group and the user.

**Confirm in AWS:**

```bash
STORE_ID=$(aws sso-admin list-instances --query "Instances[0].IdentityStoreId" --output text)
printf '%-26s %s\n' \
  "CHECK" "RESULT" \
  "Group in AWS" "$(aws identitystore get-group-id --identity-store-id "$STORE_ID" --alternate-identifier '{"UniqueAttribute":{"AttributePath":"DisplayName","AttributeValue":"CrossCloud_EntraID_Users"}}' >/dev/null && echo yes || echo "NOT YET")" \
  "User in AWS" "$(aws identitystore get-user-id --identity-store-id "$STORE_ID" --alternate-identifier '{"UniqueAttribute":{"AttributePath":"userName","AttributeValue":"entra-id-test-user@tiqs.net"}}' >/dev/null && echo yes || echo "NOT YET")"
```

**Expect:**

| **Check**        | **Expect** |
|------------------|------------|
| **Group in AWS** | `yes`      |
| **User in AWS**  | `yes`      |

Both must say `yes` before stage 2. `NOT YET` comes with an AWS error: `ResourceNotFoundException` means SCIM has not copied it. If the user is missing and the provisioning log shows **Conflict**, the old AWS user is still there: do section 3.4, then provision again.

### **5.2 Stage 2: AWS permission set**

Only after section 5.1 shows the group in AWS. The `sed` line sets `aws_group_synced = true`:

```bash
cd "$(git rev-parse --show-toplevel)/terraform"
sed -i 's/^aws_group_synced.*/aws_group_synced = true/' terraform.tfvars
grep '^aws_group_synced' terraform.tfvars
terraform plan
terraform apply
terraform output aws_access
```

**Expect:**

| **Command**       | **Expect**                                                              |
|-------------------|-------------------------------------------------------------------------|
| `grep`            | `aws_group_synced = true` (if it is `false`, the plan shows no changes) |
| `terraform plan`  | 1 to add: `aws_ssoadmin_account_assignment.cross_cloud[0]`              |
| `terraform apply` | `Apply complete! Resources: 1 added, 0 changed, 0 destroyed.`           |

**Verify:**

```bash
terraform state show 'aws_ssoadmin_account_assignment.cross_cloud[0]' | grep -E 'principal_type|target_type'
```

**Expect:**

```text
principal_type = "GROUP"
target_type    = "AWS_ACCOUNT"
```

---

## **6. First sign-in and access tests**

Use a **private browser window** for every test, so no other account's session is reused.

### **6.1 Password and MFA**

After a rebuild the user is new: it has a new first password and registers MFA again.

```bash
cd "$(git rev-parse --show-toplevel)/terraform"
terraform output -raw initial_password; echo
```

Read the password once. Do not copy it into any file.

1. Open **<https://myapps.microsoft.com>** and sign in as `entra-id-test-user@tiqs.net` with the first password.
2. Entra asks for a new password. Set one that is not stored anywhere in the project.
3. Entra asks the user to register MFA (for example Microsoft Authenticator). Complete it.
4. My Apps shows two tiles: **AWS IAM Identity Center** and **Google Cloud Workforce Identity Federation**.

**Expected result:** sign-in succeeds only after the MFA prompt.

### **6.2 AWS**

1. In the same private window, open the AWS access portal: `terraform output -raw aws_access_portal_url`. AWS sends the user to Entra and back, without another password.

   Start from this URL, not the **AWS IAM Identity Center** tile in My Apps. The URL starts an SP-initiated sign-in: AWS asks Entra for an email-format Name ID and gets the UPN. The tile starts an IdP-initiated sign-in, which the shared AWS app answers with a persistent Name ID, and AWS shows "Something doesn't compute" (see [**section 15.2**](#152-known-problems)). Verified 2026-12-20: the URL works, the tile does not.
2. Expand the lab account and select **BalericaBank-Operator** > **Management console**.
3. In **EC2 > Instances** (us-east-1), the list loads. The permission set can view EC2 instances, volumes, security groups, subnets, and VPCs, and can Start, Stop, and Reboot only instances tagged `Project=BalericaBank` and `Environment=SEIR`. It has no access to CloudWatch or AWS Health, so **Access denied** under **Instance alarm states**, **Service health**, and **Health events** is normal.

**Optional CLI test.** Run the first command alone and answer its questions before you paste anything else:

```bash
aws configure sso --profile entra-cross-cloud --no-browser
```

| **Question**                 | **Answer**                                                                                       |
|------------------------------|--------------------------------------------------------------------------------------------------|
| **SSO session name**         | `entra-cross-cloud`                                                                              |
| **SSO start URL**            | The AWS access portal URL from step 1                                                            |
| **SSO region**               | `us-east-1`                                                                                      |
| **SSO registration scopes**  | Press Enter                                                                                      |
| **The sign-in URL it shows** | Open it in the test user's private window, choose **Allow access**, then come back to the window |
| **Account and role**         | The lab account and `BalericaBank-Operator`, if it asks                                          |
| **Region and output format** | `us-east-1`, then press Enter                                                                    |

The profile is saved only after the last question. Check it, then use it:

```bash
aws configure list-profiles | grep -x entra-cross-cloud || echo "NOT SAVED"
```

**Expect:** `entra-cross-cloud`. `NOT SAVED` means the setup stopped early (seen on 2026-12-28): run the first command again.

```bash
aws ec2 describe-instances --profile entra-cross-cloud --region us-east-1 \
  --query "Reservations[].Instances[].{Instance:InstanceId,State:State.Name}" --output table
aws sso logout --profile entra-cross-cloud
```

**Expect:** a table of instances, or no rows if there are none. An `UnauthorizedOperation` error means the role is wrong. `aws sso logout` signs out every AWS SSO session on this computer, not only this one.

### **6.3 Google Cloud**

```bash
terraform output -raw gcp_console_sign_in_url; echo
```

1. Open the URL in the same private window. Google redirects to Entra; the existing Entra session and MFA are reused.
2. The Google Cloud console opens as the federated user.
3. Select project **class-6-5-tiqs**. Pages such as **Compute Engine > VM instances** load, and the user can create and edit resources (`roles/editor`) but cannot change IAM.

**Expected result:** one Entra sign-in with MFA opens both clouds.

### **6.4 Sign-in logs**

**Entra admin center > Users > Entra ID Test User > Sign-in logs.** Each sign-in to the two apps shows **Conditional Access: Success** and **Authentication requirement: Multifactor authentication**.

---

## **7. Gate checks**

`python/gate_checker.py` checks each part of the project and reports **PASS**, **FAIL**, **ERROR**, or **MANUAL** for every check. It only reads: it changes nothing, runs `terraform plan` with `-lock=false`, never reads the password outputs, and masks the tenant, account, and organization IDs in its output and report. It needs Python 3.9 or later and no extra packages. Sign in first (sections 2.2 to 2.4). All 13 gates can pass only while the project is deployed, after the first sign-in to both clouds (section 6).

| **Gate** | **Checks**                        | **Passes when**                                                                                                                                                                                                                          |
|----------|-----------------------------------|------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| **01**   | Tools and sign-in                 | terraform, az, aws, gcloud, and git are installed; az, aws, and gcloud are signed in to the lab tenant, account, and organization; the domain is verified                                                                                |
| **02**   | Terraform code and state          | `terraform validate` passes and `terraform plan` shows no changes (run with `-lock=false`)                                                                                                                                               |
| **03**   | Entra user                        | The user exists, is enabled, and has a first name, last name, and `mail`                                                                                                                                                                 |
| **04**   | Entra group and membership        | The security group exists and its members match the code (`user_in_group`, added users, `revoked_new_users`)                                                                                                                             |
| **05**   | MFA policy and licensing          | The policy is on, requires MFA, covers exactly the project's users (no All, groups, or roles), and there is a P1/P2 license per covered user                                                                                             |
| **06**   | Google Cloud app in Entra         | Single tenant, ID tokens, correct redirect URI, assigned groups in the token, no client secret, assignment required, group assigned, tenant-wide admin consent for exactly `openid profile email`                                        |
| **07**   | Google Cloud workforce federation | Pool and provider active; issuer, client ID, attribute mapping, tenant condition, and one-hour sessions correct; the group has the project role                                                                                          |
| **08**   | AWS app assignment and SCIM       | The group is assigned to the AWS app; the SCIM job runs, is not quarantined, and its last result for each user succeeded                                                                                                                 |
| **09**   | AWS IAM Identity Center           | The group and users are in AWS with names, AWS group members match Entra, and `BalericaBank-Operator` is assigned to the group                                                                                                           |
| **10**   | Sign-ins with MFA                 | Each current user (by ID, so not a deleted user with the same name) signed in to both apps with MFA in the last 7 days; with `--expect-revoked`, the latest attempt was refused as not assigned (AADSTS50105); any other error is MANUAL |
| **11**   | Added users                       | The added users in `terraform.tfvars` exist with the right names; with none, no extra members remain and `--removed-users` are gone                                                                                                      |
| **12**   | Repository hygiene                | `terraform.tfvars`, state, and generated reports cannot be committed; the lock file is kept; no real tenant, account, or organization ID in the files                                                                                    |
| **13**   | AI agent identity                 | The audit agent's app is single tenant with one unexpired client secret; it holds exactly the read-only Graph permissions in `11-ai-agent.tf`, no permissions on other apps, and no directory roles or groups; enabled or stopped as set |

### **7.1 Run it**

```bash
cd "$(git rev-parse --show-toplevel)"
python python/gate_checker.py
```

This runs all gates in about 3 minutes; `terraform plan` is most of it. Options:

| **Option**                                             | **Use it for**                         |
|--------------------------------------------------------|----------------------------------------|
| `--gates 3-5`                                          | Only some gates                        |
| `--skip-plan`                                          | Everything except `terraform plan`     |
| `--expect-revoked`                                     | The revocation test (section 11)       |
| `--gates 11 --removed-users john.smith,kevin.williams` | Checks that these added users are gone |
| `--color always`                                       | Colors, if the terminal shows none     |

When the gates finish, the checker writes two reports to `reports/`. Git ignores both, and the next run overwrites them, even a run of one gate (add `--report` to keep the full one):

| **File**           | **Contents**                                                                     |
|--------------------|----------------------------------------------------------------------------------|
| `gate_report.json` | Every check with its status and detail, per-gate counts, and totals, for scripts |
| `gate_report.txt`  | The run as printed: header, every check by gate, and the FINAL SCOREBOARD        |

IDs are masked in both, but the files still describe the lab, so review them before sharing. `--report <path>.json` changes the location; the `.txt` goes next to it with the same name. The exit code is 0 when there is no FAIL or ERROR, and 2 otherwise.

The formatted PDF of the 2026-12-29 run (05:17 UTC, 13 of 13 gates, 77 checks) is kept in Git: [**gate report**](../reports/gate_report.pdf). It was made from that run's JSON and text, not by the checker, and has them attached.

### **7.2 Reading the results**

After gate 13 (or the last gate you selected) the checker prints a **FINAL SCOREBOARD**: one line per gate with its PASS, FAIL, ERROR, and MANUAL counts and the gate's result, the totals, how many gates fully passed, and a RESULT line:

```text
Gate 09: AWS IAM Identity Center            PASS=07  FAIL=00  ERROR=00  MANUAL=01  -> MANUAL
...
RESULT: AUTOMATED CHECKS PASSED - complete the remaining MANUAL items.
```

In a terminal, PASS is green, FAIL is red, ERROR and MANUAL are yellow, and headings are cyan. Colors are off when the output is piped or `NO_COLOR` is set; `--color always` or `--color never` overrides that. The JSON and text reports have no color codes.

- `ALL 13 GATES PASSED`: every check passed.
- `AUTOMATED CHECKS PASSED`: no FAIL or ERROR, but some MANUAL items are left.
- `NOT READY`: at least one FAIL or ERROR (exit code 2).

- **FAIL:** something differs from the code or the lab design. The detail line says what, and usually what to do.
- **ERROR:** a lookup failed, often an expired sign-in. Sign in again and rerun that gate.
- **MANUAL:** the checker can't decide from reading alone, for example no sign-in found in the last 7 days (gate 10; Entra lists new sign-ins with a delay, so right after signing in, wait 10 minutes and run `--gates 10` again) or users deleted in Entra that SCIM has not removed from AWS yet (gate 09). Do the step it names and rerun.

**When to run which gates:**

| **After**                             | **Gates**                          |
|---------------------------------------|------------------------------------|
| Preflight (section 2)                 | 01                                 |
| Stage 1 (section 4)                   | 01–07, 12, 13                      |
| SCIM sync and stage 2 (section 5)     | 08, 09                             |
| First sign-in (section 6)             | 10, then all                       |
| Adding or removing users (section 10) | 04, 05, 09, 11                     |
| Revocation (section 11)               | 04, 09, 10 with `--expect-revoked` |
| OpenVAS changes (section 13)          | 12                                 |
| Before a commit                       | 12                                 |

### **7.3 Offline tests**

These test the checker's logic and make no cloud calls:

```bash
cd "$(git rev-parse --show-toplevel)"
python python/offline_tests.py --suites 1
```

**Expect:** a scoreboard with `PASS=58  FAIL=00  ERROR=00` and `RESULT: SELECTED SUITES PASSED.` After the setup in section 13.9, leave out `--suites 1` to run the OpenVAS tests too.

### **7.4 First run (2026-12-20)**

73 PASS, 0 FAIL, 0 ERROR, 1 MANUAL. The MANUAL: the five removed users are still listed in the AWS group under renamed usernames until Entra deletes them permanently.

---

## **8. AI audit agent in Entra**

`terraform/11-ai-agent.tf` creates an identity for an AI agent that audits this lab: the app registration and service principal `CrossCloud AI Audit Agent`. It can read the lab's Entra objects and change nothing. Stage 1 (section 4) creates it; it needs no steps of its own.

| **Microsoft Graph permission** | **The agent needs it to check**                     |
|--------------------------------|-----------------------------------------------------|
| `User.Read.All`                | The lab users                                       |
| `GroupMember.Read.All`         | The group and its members                           |
| `Application.Read.All`         | The AWS and Google Cloud apps and their assignments |
| `Policy.Read.All`              | The MFA policy                                      |
| `AuditLog.Read.All`            | Sign-ins with MFA                                   |

- **Read-only:** `terraform plan` refuses any permission in the list that is not a Read permission, and gate 13 fails on extra ones.
- **Whole tenant:** Graph has no per-object scope for these, so the agent can read users, sign-ins, and policies outside the lab too. `Policy.Read.ConditionalAccess` looks narrower, but Graph refused it for reading the MFA policy (tested 2026-12-23), and Microsoft's page for that call lists only `Policy.Read.All`. Keep its secret as private as an admin's.
- **Credential:** one client secret that expires after `ai_agent_secret_days` (30). The first apply after that makes a new one, so `terraform plan` shows a change then. It exists only in the Terraform state.
- **No MFA:** Conditional Access policies for users do not cover service principals. The short-lived secret and read-only permissions are the controls.

### **8.1 Test the permissions**

This signs in as the agent in a temporary Azure CLI profile, so your own `az` login stays as it is. The secret is not printed.

```bash
cd "$(git rev-parse --show-toplevel)/terraform"
TENANT_ID=$(sed -n 's/^tenant_id *= *"\(.*\)"/\1/p' terraform.tfvars)
export AZURE_CONFIG_DIR=$(mktemp -d)
az login --service-principal --username "$(terraform output -raw ai_agent_client_id)" \
  --password "$(terraform output -raw ai_agent_client_secret)" --tenant "$TENANT_ID" --allow-no-subscriptions --output none

GRAPH=https://graph.microsoft.com/v1.0
printf '%-26s %s\n' \
  "AGENT ACTION" "RESULT" \
  "Read the user" "$(az rest --method get --url "$GRAPH/users/entra-id-test-user@tiqs.net" --query userPrincipalName -o tsv)" \
  "Read the MFA policy" "$(az rest --method get --url "$GRAPH/identity/conditionalAccess/policies" --query "value[?displayName=='Require MFA for cross-cloud users'].state" -o tsv)" \
  "Change the user" "$(az rest --method patch --url "$GRAPH/users/entra-id-test-user@tiqs.net" --body '{"jobTitle":"changed by the AI agent"}' 2>&1 | grep -q Authorization_RequestDenied && echo refused || echo "NOT REFUSED")"

rm -rf "$AZURE_CONFIG_DIR"; unset AZURE_CONFIG_DIR
```

**Expect:**

| **Agent action**        | **Expect**                                               |
|-------------------------|----------------------------------------------------------|
| **Read the user**       | `entra-id-test-user@tiqs.net`                            |
| **Read the MFA policy** | `enabled`                                                |
| **Change the user**     | `refused` (Entra answered `Authorization_RequestDenied`) |

`NOT REFUSED` with both reads blank means the sign-in failed, not that the agent changed something.

New permissions can take a few minutes to work. If a read is refused right after the apply, wait, then run the block again from `export`.

### **8.2 Stop the agent**

Set `ai_agent_enabled = false` in `terraform.tfvars` and apply. Entra then refuses new sign-ins by the agent; a token it already has works until it expires, about an hour. Set it back to `true` and apply to restore it.

```bash
cd "$(git rev-parse --show-toplevel)"
python python/gate_checker.py --gates 13 --report "$(mktemp -d)/gate13.json"
```

`--report` keeps the full report from section 7.1; without it, this run would overwrite that report.

**Expect:** gate 13 passes. It follows `ai_agent_enabled`, so it checks that the agent is stopped when the setting is `false`.

---

## **9. Server login test (optional)**

`terraform/12-vm-login-test.tf` creates a small Ubuntu VM on Google Cloud that the Entra group can open a shell on, with the same Entra sign-in and MFA as the console. It is off by default (`vm_login_test = false`). First login: 2026-12-23, 20:03 UTC.

- **Access:** SSH arrives only through Identity-Aware Proxy; the VM has no external IP. The group gets `roles/compute.osLogin` and `roles/iap.tunnelResourceAccessor` on this VM only. Its users still get **sudo**: the group's project-wide `roles/editor` includes `compute.instances.osAdminLogin` (Google's log shows `ADMIN_LOGIN` allowed on 2026-12-28).
- **Username:** the provider maps `google.posix_username` to the part of the sign-in name before the `@`, plus `_` and the first 8 characters of the user's Entra object ID, for example `entra_id_test_user_1a2b3c4d` (Google turned hyphens into underscores on 2026-12-23). Each rebuilt user needs a new name, because Google keeps the old one reserved. OS Login usernames must not contain a period, so the added users (`first.last`) may be refused.
- **Preview:** Google lists OS Login for workforce users as a Preview feature.
- **Cost:** an `e2-micro` VM with a 10 GB disk, billed while it exists. Turn it off after the test.

### **9.1 Create the VM**

Stage 1 (section 4) must be in place. In `terraform.tfvars`, add this line or change the existing one:

```hcl
vm_login_test = true
```

```bash
cd "$(git rev-parse --show-toplevel)/terraform"
terraform plan
terraform apply
terraform output -raw vm_login_test_url; echo
```

**Expect:** on a running deployment, 9 to add and 1 to change (the workforce provider), then the VM login URL.

If the first apply says an API is not enabled yet, wait a minute and apply again.

### **9.2 Log in as the new user**

1. Open the `vm_login_test_url` address in a private window and sign in as `entra-id-test-user@tiqs.net` with MFA. The first sign-in also sets a password (section 6).
2. On the VM's page, choose **SSH**. A user who was already signed in must sign out and in again to get the Linux username.
3. In the shell, run:

```bash
whoami; hostname; date -u
```

**Expect:**

```text
entra_id_test_user_<8 characters>
entra-login-test.us-central1-a.c.<PROJECT_ID>.internal
<the current time in UTC>
```

Take a screenshot of the shell and mask it (section 14). New roles can take a few minutes to work; if SSH is refused right after the apply, wait and try again. The yellow warning about `iap.tunnelInstances.accessViaIAP` can appear even when the IAP connection works.

If the sign-in link answers with a Google 403 page, check that its `continueUrl` uses `console.cloud.google` (federated users), not `console.cloud.google.com`.

### **9.3 Delete the VM**

Set `vm_login_test = false` in `terraform.tfvars` and apply. This deletes the VM, its network, and its roles, and removes the username mapping. The three Google Cloud APIs stay enabled, because other work in the project may use them.

---

## **10. Add four users (optional)**

Four more users get the same access as the first one, which makes five in total: AWS with `BalericaBank-Operator` and Google Cloud with the project role, both behind MFA. The code is in `terraform/10-additional-users.tf`. Access still comes from the group, so neither cloud changes: SCIM copies the users to AWS, and Google Cloud reads the group from the sign-in token.

The code has room for a fifth added user (`new_user_5`); it stays empty here.

### **10.1 Before you apply**

- **Run the full gate check first** (section 7). Gate 05 fails while the added users exist, so this is the run that can pass all 13 gates.
- **Usernames** are `first.last` (for example `jane.doe`): letters and hyphens, one dot. Terraform adds `@tiqs.net` and takes the first and last names from the username, because AWS SCIM needs both. An empty value means no user.
- **Reused names:** a user from an earlier deployment can still be in AWS, disabled, and block the new one. Use new names, or delete the old users in section 3.4 before you deploy.
- **Licensing:** Conditional Access needs an Entra ID P1 or P2 license for each user it covers: five here. The tenant has one. MFA is still enforced without the extra licenses, but Microsoft's terms require them. Remove the users (section 10.6) as soon as the tests are done.
- **Run it in Git Bash**, signed in as in section 2.2. After apply, Terraform runs `bash` and `az rest` to start the SCIM sync. In PowerShell, `bash` can open WSL instead, which has no Azure CLI login.

### **10.2 Apply**

In `terraform.tfvars`, fill in four names and leave the fifth empty:

```hcl
new_user_1 = "jane.doe"
new_user_2 = "john.smith"
new_user_3 = "mary.jones"
new_user_4 = "kevin.williams"
new_user_5 = ""
```

```bash
cd "$(git rev-parse --show-toplevel)/terraform"
grep '^new_user_' terraform.tfvars
terraform plan
terraform apply
```

**Expect:**

| **Item**      | **Expect**                                                                 |
|---------------|----------------------------------------------------------------------------|
| **Settings**  | Four names, and `new_user_5 = ""`                                          |
| **Plan**      | `9 to add, 2 to change, 0 to destroy`                                      |
| **To add**    | 4 passwords, 4 users, and the SCIM sync                                    |
| **To change** | The group members and the MFA policy                                       |
| **Last line** | `SCIM: provision on demand requested for the group and 4 added users. ...` |

- **The member lists show the first user's ID with a `-` and then `(known after apply)`.** That is normal: the new list can't be known until the users exist, and it still contains the first user.
- **Keep the names in `terraform.tfvars` until section 10.6.** A different name replaces that user, with a new password. If a line is missing, every `plan`, `apply`, and `destroy` asks for that name; press Enter for no user.

### **10.3 Verify**

**Entra:**

```bash
terraform output new_user_upns
printf '%-26s %s\n' \
  "CHECK" "RESULT" \
  "Entra group members" "$(az ad group member list --group CrossCloud_EntraID_Users --query "length(@)" -o tsv)"
```

**Expect:** the four sign-in names, then `5` group members (the first user and the four added ones).

**SCIM:** in the Entra admin center, go to **Enterprise applications** > **AWS IAM Identity Center (successor to AWS Single Sign-On)** > **Provisioning logs**. Expect **Success** for the group and the four users. If a user shows **Failure**, see section 15.2.

**AWS:**

```bash
STORE_ID=$(aws sso-admin list-instances --query "Instances[0].IdentityStoreId" --output text)
GROUP_AWS=$(aws identitystore get-group-id --identity-store-id "$STORE_ID" \
  --alternate-identifier '{"UniqueAttribute":{"AttributePath":"DisplayName","AttributeValue":"CrossCloud_EntraID_Users"}}' \
  --query GroupId --output text)
printf '%-40s %s\n' "USER" "IN AWS"
for upn in $(terraform output -json new_user_upns | jq -r '.[]' | tr -d '\r'); do
  printf '%-40s %s\n' "$upn" "$(aws identitystore get-user-id --identity-store-id "$STORE_ID" \
    --alternate-identifier "{\"UniqueAttribute\":{\"AttributePath\":\"userName\",\"AttributeValue\":\"$upn\"}}" >/dev/null && echo yes || echo "NOT YET")"
done
printf '%-40s %s\n' "AWS group members" "$(aws identitystore list-group-memberships --identity-store-id "$STORE_ID" --group-id "$GROUP_AWS" --query "length(GroupMemberships)" --output text)"
```

**Expect:** `yes` for each of the four users, then `5` group members.

If the count is lower, the group request may have finished before the users existed in AWS. Run **Provision on demand** for the group in the portal (up to five members at a time), or wait for the next SCIM cycle (up to 40 minutes).

### **10.4 First sign-in**

Give each user their sign-in name and first password, privately and one at a time:

```bash
terraform output -json new_user_initial_passwords | jq -r '."jane.doe"'
```

Each user follows section 6: sign in at **<https://myapps.microsoft.com>** in a private window, set a new password, and register MFA. Then AWS through the `aws_access_portal_url` output, and Google Cloud through the `gcp_console_sign_in_url` output.

When all four have signed in to both clouds, wait 10 minutes for the Entra log and run the gates again. `--report` keeps the full report from section 7.1:

```bash
cd "$(git rev-parse --show-toplevel)"
python python/gate_checker.py --report "$(mktemp -d)/gates-added-users.json"
```

**Expect:** the result is `NOT READY`, because gate 05 fails on `Enough Entra ID P1/P2 licenses for the covered users` (`5 covered user(s), 1 license(s)`). The number of gates that pass depends on who has signed in:

| **Signed in to both clouds**            | **Gates passed** | **Gate 10** |
|-----------------------------------------|------------------|-------------|
| **All four added users**                | 12 of 13         | PASS        |
| **Only some of them** (2026-12-29: one) | 11 of 13         | MANUAL      |

### **10.5 Revoke an added user**

Add their username to `revoked_new_users` in `terraform.tfvars` and apply:

```hcl
revoked_new_users = ["jane.doe"]
```

Terraform removes them from the group, so Entra refuses new sign-ins to both clouds with AADSTS50105 (verified for AWS and Google Cloud on 2026-12-29, evidence 31). AWS disables them on the next SCIM cycle; run **Provision on demand** for that user to do it now. The user stays in Entra. Remove the name from the list and apply again to restore access.

### **10.6 Remove the added users (keep the rest)**

Use this to go back to the single licensed user. Empty the names in `terraform.tfvars`, and clear the revoked list if you used it:

```hcl
revoked_new_users = []
new_user_1 = ""
new_user_2 = ""
new_user_3 = ""
new_user_4 = ""
new_user_5 = ""
```

```bash
terraform plan
terraform apply
```

**Expect:** 0 to add, 2 to change, 9 to destroy. The first user stays in the group and the MFA policy.

- **Entra:** the users go to **Deleted users** for 30 days, then Entra deletes them permanently. They no longer count toward the Conditional Access policy.
- **AWS:** SCIM can't provision on demand for users deleted in Entra, so their AWS users stay until the next SCIM cycle (up to 40 minutes), which disables them. They can't sign in in the meantime, because the Entra sign-in no longer exists. Don't delete them in AWS by hand while the project is deployed: SCIM manages them. Before a rebuild with the same names, do section 3.4.
- **To add users again:** fill in the names and apply (section 10.2).

### **10.7 Teardown**

`terraform destroy` (section 12) asks for any `new_user_` name that is not set in `terraform.tfvars`, and deletes any added users along with everything else.

---

## **11. Revocation test**

Terraform manages the group membership, so revoke through Terraform. A change made in the portal would be undone by the next apply.

1. Set `user_in_group = false` in `terraform.tfvars`.
2. Apply:

   ```bash
   cd "$(git rev-parse --show-toplevel)/terraform"
   grep '^user_in_group' terraform.tfvars
   terraform plan
   terraform apply
   ```

   **Expect:** `user_in_group = false`, then 1 to change (the members of `azuread_group.cross_cloud`).

3. **AWS:** wait for the next SCIM cycle (every 40 minutes). **Provision on demand** for the group did not remove the member on 2026-12-27: it only reported `skipped`, and the automatic cycle removed the member 18 minutes after the apply. That cycle also disables the user in AWS. Then confirm the user is no longer a member:

   ```bash
   STORE_ID=$(aws sso-admin list-instances --query "Instances[0].IdentityStoreId" --output text)
   GROUP_AWS=$(aws identitystore get-group-id --identity-store-id "$STORE_ID" \
     --alternate-identifier '{"UniqueAttribute":{"AttributePath":"DisplayName","AttributeValue":"CrossCloud_EntraID_Users"}}' \
     --query GroupId --output text)
   printf '%-26s %s\n' \
     "CHECK" "RESULT" \
     "AWS group members" "$(aws identitystore list-group-memberships --identity-store-id "$STORE_ID" --group-id "$GROUP_AWS" --query "length(GroupMemberships)" --output text)"
   ```

   **Expect:** `0`. `1` means the cycle has not run yet: wait and run it again.

4. **Fresh-session test.** Close every browser window, open a new private window, and sign in again:
   - My Apps shows neither tile.
   - The Google sign-in URL fails with AADSTS50105: the user is no longer assigned to the Google app.
   - The AWS access portal URL fails with AADSTS50105 too: Entra refuses the sign-in before AWS opens.

   Verified 2026-12-29 (evidence 32 to 34).

5. **Restore:** set `user_in_group = true`, save the file, and apply again (expect 1 to change; no changes means the file was not saved). Then run **Provision on demand** again so AWS gets the member back.

**Sessions opened before revocation keep working until they expire:** up to one hour in AWS (`BalericaBank-Operator` session duration) and in Google Cloud (pool session duration 3600 seconds). Use fresh sessions for revocation evidence. For an urgent removal, also revoke the user's sessions in Entra (**Users > Entra ID Test User > Revoke sessions**).

---

## **12. Teardown**

### **12.1 Before you start**

- **Evidence:** capture and mask what you need first (section 14), including the gate report (section 7) and the Entra sign-in log.
- **Added users:** `terraform destroy` asks for any `new_user_` name that is not set in `terraform.tfvars` (section 10.7).
- **Choose one:** 12.2 if you plan to rebuild, 12.3 to remove everything. Both delete the server login test VM if it exists.

Except that VM (section 9), none of these resources is billed by the hour, so leaving the project deployed has no running cost. Remove it when testing is finished so that the test user and its access do not linger.

### **12.2 Tear down and keep the workforce pool**

Terraform forgets the pool and provider, so `terraform destroy` leaves them in place. They cost nothing and grant nothing on their own: the project role is destroyed, and the provider trusts only the Google app, which is deleted too. The next rebuild imports them (section 3.3) with no undelete and no 30-day limit.

```bash
cd "$(git rev-parse --show-toplevel)/terraform"
terraform state rm google_iam_workforce_pool_provider.entra google_iam_workforce_pool.entra
terraform plan -destroy
terraform destroy
```

**Expect:** no `google_iam_workforce_pool` or provider in the plan. If one is listed, answer `no` to the destroy.

To remove them later as well: `gcloud iam workforce-pools delete entra-cross-cloud-pool --location=global` (Google keeps it for 30 days).

### **12.3 Tear down everything**

```bash
cd "$(git rev-parse --show-toplevel)/terraform"
terraform plan -destroy
terraform destroy
```

**Expect:** `Destroy complete!` (22 destroyed without the VM or added users).

Google Cloud keeps the deleted workforce pool for 30 days, and the ID `entra-cross-cloud-pool` cannot be reused during that time. Section 3.2 brings it back.

**If the destroy stops with a 404 on the AI agent's secret** ("Removing password credential"), run `terraform destroy` again (section 15.2).

### **12.4 What happens, and checks afterwards**

- The account assignment, app assignments, Conditional Access policy, Google app, AI audit agent, and project role are removed.
- The Entra user goes to **Deleted users** for 30 days and can be restored there.
- Once the group leaves the AWS app, the next SCIM cycle deletes the group in AWS but only **disables** the user. The disabled user keeps its email, which blocks a rebuilt user with the same email (section 3.4).

```bash
cd "$(git rev-parse --show-toplevel)/terraform"
printf '%-26s %s\n' \
  "CHECK" "RESULT" \
  "Terraform resources" "$(terraform state list | wc -l)" \
  "Test users found" "$(az ad user list --upn entra-id-test-user@tiqs.net --query "length(@)" -o tsv)" \
  "Workforce pool" "$(gcloud iam workforce-pools describe entra-cross-cloud-pool --location=global --format="value(state)")" \
  "Project roles left" "$(gcloud projects get-iam-policy class-6-5-tiqs --flatten="bindings[].members" --filter="bindings.members:workforcePools/entra-cross-cloud-pool" --format="value(bindings.role)" | wc -l)"
```

**Expect:**

| **Check**               | **Expect**                            |
|-------------------------|---------------------------------------|
| **Terraform resources** | `0`                                   |
| **Test users found**    | `0`                                   |
| **Workforce pool**      | `DELETED` (`ACTIVE` if you used 12.2) |
| **Project roles left**  | `0`                                   |

Then update [**Current status**](#current-status) and add a row to the [**version history**](#16-version-history). To deploy again, start at section 1.

---

## **13. OpenVAS on Google Cloud**

Greenbone Community Edition (OpenVAS) as an on-demand vulnerability scanner, from the class's `openvas-ecs-Multi` project without its AWS parts or GitHub pipeline. How it works, the file list, and cost: [**openvas/README.md**](../openvas/README.md).

It is a separate Terraform root (`openvas/terraform`) with its own state, `gs://class-7-5-assignments/cross-cloud-iam-entra-id-user-deployment-openvas`. Applying or destroying it cannot change the main deployment. Only gate 12 looks at it: it scans the files.

**Rules:**

- **Dedicated project.** The MCP server and scheduler can create VMs in it (only VMs named `openvas-scan-*`). Never use `class-6-5-tiqs` or the paused GCP lab's project.
- **Authorized targets only.** The lab target is the test VM at `10.60.0.10`. The MCP server refuses anything outside `allowed_target_cidrs` (defaults to `scan_targets`).
- **Reports stay out of Git and the chat.** They describe real vulnerabilities. `scanctl fetch` saves them to the Desktop.
- **Evidence:** `scanctl` records your Windows username in the scan's `requested-by` label and the report's `REQUESTED_BY`. Mask it, along with the project number and bearer tokens.

### **13.1 Before you start**

Sign in as the organization admin (`<GCP_ORG_ADMIN>`), the same account as section 2.3. Both logins must be that account: it creates the project and links billing.

```bash
export CLOUDSDK_ACCESSIBILITY_SCREEN_READER=false
gcloud auth login
gcloud auth application-default login
printf '%-26s %s\n' \
  "TOOL" "RESULT" \
  "Docker" "$(docker info --format '{{.ServerVersion}}')" \
  "jq" "$(command -v jq)" \
  "openssl" "$(command -v openssl)"
```

Choose the account in the browser both times. The second login is Terraform's.

**Expect:**

| **Tool**    | **Expect**                                                     |
|-------------|----------------------------------------------------------------|
| **Docker**  | A version number; an error means Docker Desktop is not running |
| **jq**      | A path (`scanctl` needs it)                                    |
| **openssl** | A path (`scanctl` needs it)                                    |

> [!NOTE]
> **Use the active project if you have one.** The dedicated OpenVAS project from the last deployment is kept, empty, and set in `openvas/terraform/terraform.tfvars`. Create a new project only if you have none to use or restore.

**Check the project first:**

```bash
cd "$(git rev-parse --show-toplevel)/openvas/terraform"
OV_PROJECT=$(sed -n 's/^project_id *= *"\(.*\)"/\1/p' terraform.tfvars)
printf '%-26s %s\n' \
  "CHECK" "RESULT" \
  "Project" "$OV_PROJECT" \
  "State" "$(gcloud projects describe "$OV_PROJECT" --format="value(lifecycleState)")" \
  "images_pushed" "$(sed -n 's/^images_pushed *= *//p' terraform.tfvars)"
```

`images_pushed` must be `false` (stage 1). Find the **State** in this table:

| **Result**                      | **Meaning**                                    | **Do**              |
|---------------------------------|------------------------------------------------|---------------------|
| `ACTIVE`                        | Kept from the last deployment and ready to use | Option A, then 13.2 |
| `DELETE_REQUESTED`              | Deleted less than 30 days ago; can be restored | Option B, then 13.2 |
| A permission or not found error | Deleted for good, or the ID is wrong           | Option C, then 13.2 |
| No `terraform.tfvars` file      | First deployment on this computer              | Option C, then 13.2 |

**Option A: use the active project (recommended).**

```bash
gcloud services enable serviceusage.googleapis.com cloudresourcemanager.googleapis.com --project "$OV_PROJECT"
gcloud billing projects describe "$OV_PROJECT" --format="table(billingEnabled)"
```

**Expect:** `True`. If it is `False`, run the two `BILLING` lines in option B.

**Option B: restore the deleted project.** This brings back the one in `terraform.tfvars`, so the settings stay as they are:

```bash
cd "$(git rev-parse --show-toplevel)/openvas/terraform"
OV_PROJECT=$(sed -n 's/^project_id *= *"\(.*\)"/\1/p' terraform.tfvars)
gcloud projects undelete "$OV_PROJECT"
BILLING=$(gcloud billing projects describe class-6-5-tiqs --format='value(billingAccountName)')
gcloud billing projects link "$OV_PROJECT" --billing-account="${BILLING#billingAccounts/}" --format="table(billingEnabled)"
gcloud services enable serviceusage.googleapis.com cloudresourcemanager.googleapis.com --project "$OV_PROJECT"
```

**Expect:** `True` for billing.

**Option C: create a dedicated project (only if you have none)** next to `class-6-5-tiqs` (same parent, same billing account). The parent's ID stays in a variable and is not printed; the billing account ID is, so mask it in screenshots.

```bash
read -r PARENT_TYPE PARENT_ID <<<"$(gcloud projects describe class-6-5-tiqs --format='value(parent.type,parent.id)')"
BILLING=$(gcloud billing projects describe class-6-5-tiqs --format='value(billingAccountName)')
OV_PROJECT="openvas-lab-$(openssl rand -hex 3)"
printf '%-26s %s\n' \
  "VALUE" "RESULT" \
  "Billing account" "$BILLING" \
  "New project ID" "$OV_PROJECT"

gcloud projects create "$OV_PROJECT" --name="OpenVAS lab" --"$PARENT_TYPE"="$PARENT_ID"
gcloud billing projects link "$OV_PROJECT" --billing-account="${BILLING#billingAccounts/}" --format="table(billingEnabled)"
gcloud services enable serviceusage.googleapis.com cloudresourcemanager.googleapis.com --project "$OV_PROJECT"
```

**Expect:**

| **Value**           | **Expect**                                                                                       |
|---------------------|--------------------------------------------------------------------------------------------------|
| **Billing account** | `billingAccounts/...`, the same account as **Billing > Account management** for `class-6-5-tiqs` |
| **New project ID**  | `openvas-lab-xxxxxx` (project IDs are global, so the end is random)                              |
| **Billing enabled** | `True`                                                                                           |

Terraform charges its API calls to this project (`billing_project` in `versions.tf`), which is why Service Usage is enabled here first. To use an existing empty project that is not in `terraform.tfvars`, skip the three create lines, set `OV_PROJECT` to its ID, and run the settings block below.

**Settings for option C (this replaces an existing `terraform.tfvars`):**

```bash
cd "$(git rev-parse --show-toplevel)/openvas/terraform"
cp terraform.tfvars.example terraform.tfvars
sed -i "s/^project_id *= *\".*\"/project_id = \"$OV_PROJECT\"/" terraform.tfvars
grep '^project_id' terraform.tfvars
```

**Expect:** `project_id = "openvas-lab-xxxxxx"`, with your new ID.

Run the create lines only once. Running them again (for example in a new window) makes a second, empty project; check with `gcloud projects list --filter="projectId:openvas-lab-*"`. In a new Git Bash window, reload the project ID from the settings file instead:

```bash
cd "$(git rev-parse --show-toplevel)/openvas/terraform"
OV_PROJECT=$(sed -n 's/^project_id *= *"\(.*\)"/\1/p' terraform.tfvars)
```

The example settings already have the lab values:

| **Setting**          | **Value**           | **Why**                                                   |
|----------------------|---------------------|-----------------------------------------------------------|
| `create_network`     | `true`              | Creates `openvas-vpc`, the `10.60.0.0/24` subnet, and NAT |
| `create_test_target` | `true`              | Ubuntu + nginx VM at `10.60.0.10`, internal IP only       |
| `scan_targets`       | `["10.60.0.10/32"]` | Only the test target                                      |
| `images_pushed`      | `false`             | Stage 1 has no Cloud Run service                          |
| `mcp_agents`         | viewer and operator | Two AI agents, one per role (section 13.6)                |
| `schedule_enabled`   | `false`             | No monthly scan; start scans by hand                      |
| `max_scan_hours`     | `6`                 | The runner stops and uploads a partial report             |
| `feed_wait_hours`    | `4`                 | Feeds usually load in 1–3 hours                           |

### **13.2 Stage 1: network, identities, bucket, registry, test target**

```bash
cd "$(git rev-parse --show-toplevel)/openvas/terraform"
terraform init
terraform plan
terraform apply
```

**Expect:** no `google_cloud_run_v2_service` in the plan, because `images_pushed = false`. If the first apply stops with a 403 "API has not been used", wait a minute and apply again (section 13.8).

Verify:

```bash
cd "$(git rev-parse --show-toplevel)/openvas/terraform"
OV_PROJECT=$(sed -n 's/^project_id *= *"\(.*\)"/\1/p' terraform.tfvars)
printf '%-26s %s\n' \
  "OUTPUT" "VALUE" \
  "Image registry" "$(terraform output -raw image_base)" \
  "Test target IP" "$(terraform output -raw test_target_ip)"
gcloud compute instances list --project "$OV_PROJECT" \
  --format="table[box,title='VMs'](name,status,networkInterfaces[0].networkIP:label=INTERNAL_IP,networkInterfaces[0].accessConfigs[0].natIP:label=EXTERNAL_IP)"
gcloud compute firewall-rules list --project "$OV_PROJECT" --filter="name:openvas" \
  --format="table[box,title='Firewall'](name,sourceServiceAccounts.list().split('@').slice(0:1).join():label=FROM,targetServiceAccounts.list().split('@').slice(0:1).join():label=TO)"
```

**Expect:**

| **Check**          | **Expect**                                                                     |
|--------------------|--------------------------------------------------------------------------------|
| **Image registry** | `us-central1-docker.pkg.dev/openvas-lab-xxxxxx/openvas`                        |
| **Test target IP** | `10.60.0.10`                                                                   |
| **VMs**            | `openvas-test-target`, `RUNNING`, `10.60.0.10`, no external IP                 |
| **Firewall**       | `openvas-scan-to-test-target`, from `openvas-scan-vm` to `openvas-test-target` |

### **13.3 Build the images and stage 2: MCP server**

```bash
cd "$(git rev-parse --show-toplevel)/openvas/terraform"
OV_PROJECT=$(sed -n 's/^project_id *= *"\(.*\)"/\1/p' terraform.tfvars)
../build-images.sh
sed -i 's/^images_pushed *= *false/images_pushed = true/' terraform.tfvars
terraform plan
terraform apply
gcloud run services list --project "$OV_PROJECT" --format="table(metadata.name:label=SERVICE,status.conditions[0].status:label=READY)"
```

**Expect:**

| **Command**                | **Expect**                                           |
|----------------------------|------------------------------------------------------|
| `build-images.sh`          | `Wrote .../images.auto.tfvars (tag YYYYMMDD-HHMMSS)` |
| `terraform plan`           | `google_cloud_run_v2_service.mcp[0]` will be created |
| `gcloud run services list` | `openvas-mcp`, `True`                                |

`True` means the service's startup probe got `200` from `/healthz` inside the container. Don't test `/healthz` with `curl` from outside: Cloud Run reserves some paths that end in `z`, so Google's front end answers `404` before the request reaches the app.

### **13.4 First scan of the test target**

```bash
cd "$(git rev-parse --show-toplevel)/openvas/terraform"
OV_PROJECT=$(sed -n 's/^project_id *= *"\(.*\)"/\1/p' terraform.tfvars)
../scanctl run 10.60.0.10/32
SCAN_ID=$(gcloud compute instances list --project "$OV_PROJECT" --filter="labels.openvas-scan=true" \
  --sort-by=~creationTimestamp --limit=1 --format="value(name)")
echo "$SCAN_ID"
```

**Expect:** `started openvas-scan-YYYYMMDD-HHMMSS-xxxx`, then the same scan ID. The first heartbeat comes after about 10 to 20 minutes (Docker install and image pulls; 18 minutes on 2026-12-29). Until then `scanctl status` says `no heartbeat yet`. Loading the feeds then takes 1–3 hours before scanning starts.

**Follow the scan.** Run one command at a time; the serial and log output is long:

```bash
../scanctl status "$SCAN_ID"
```

| **Command**                    | **Shows**                                                            |
|--------------------------------|----------------------------------------------------------------------|
| `../scanctl status "$SCAN_ID"` | Phase, progress, and the last log lines, from the runner's heartbeat |
| `../scanctl serial "$SCAN_ID"` | Boot output: Docker install and image pulls                          |
| `../scanctl logs "$SCAN_ID"`   | Runner logs from Cloud Logging                                       |

When the runner finishes, the VM deletes itself. `../scanctl status` then lists no scan VMs.

To stop early: `../scanctl stop "$SCAN_ID"` uploads a partial report within a minute. If the feeds are still loading, there is no report, and section 13.5 has nothing to download. A VM that is still booting reads the request only after its containers start (about 10 minutes). `--force` deletes the VM at once, with no report.

### **13.5 Reports**

```bash
cd "$(git rev-parse --show-toplevel)/openvas/terraform"
../scanctl reports
```

**Expect:** run IDs, newest first, for example `20261221T153000Z`. `no reports yet` means there is nothing to download, so stop here. Otherwise download the newest:

```bash
RUN_ID=$(../scanctl reports | head -1)
../scanctl fetch "$RUN_ID"
```

**Expect:** `report.xml`, `report.csv`, `report.txt`, and `summary.json` in `~/Desktop/OpenVAS-Reports/<RUN_ID>/`.

### **13.6 AI agents (MCP)**

Terraform creates the AI agents. Each entry in `mcp_agents` (`terraform.tfvars`) gets its own token and one role:

| **Agent in the example settings** | **Role**   | **Can**                      | **Cannot**                                   |
|-----------------------------------|------------|------------------------------|----------------------------------------------|
| `claude-code-viewer`              | `viewer`   | Read scan status and reports | Start or stop scans                          |
| `claude-code-operator`            | `operator` | Also start and stop scans    | Scan anything outside `allowed_target_cidrs` |

An agent never holds a Google Cloud credential. The MCP server acts for it with its own service account, `openvas-mcp`:

| **`openvas-mcp` may**                                         | **Limited to**                                              | **Granted by (`iam.tf`)**                                  |
|---------------------------------------------------------------|-------------------------------------------------------------|------------------------------------------------------------|
| Create, read, and delete VMs and create their boot disks      | Names that start with `openvas-scan-`, in one zone          | Custom role `openvas_scan_launcher` with a condition       |
| List VMs, use the scan template and subnet, follow operations | The dedicated project                                       | Custom role `openvas_scan_launch_context`                  |
| Run VMs as a service account                                  | Only the scan VM's account                                  | `roles/iam.serviceAccountUser` on that account             |
| Read the scans bucket                                         | That bucket                                                 | `roles/storage.objectViewer`                               |
| Write and clear scan requests                                 | `requests/` only, never `config/`, `status/`, or `reports/` | Custom role `openvas_scan_request_writer` with a condition |
| Read the agents' token hashes                                 | One secret                                                  | `roles/secretmanager.secretAccessor`                       |
| Sign report download links                                    | Its own account                                             | `roles/iam.serviceAccountTokenCreator`                     |
| Pull its image                                                | One registry                                                | `roles/artifactregistry.reader`                            |

**Connect Claude Code** after stage 2. The token goes straight from the Terraform state to Claude Code and is not shown:

```bash
cd "$(git rev-parse --show-toplevel)/openvas/terraform"
../scanctl mcp-agents
../scanctl mcp-connect claude-code-viewer
../scanctl mcp-connect claude-code-operator
```

**Expect:**

| **Command**                        | **Expect**                                                        |
|------------------------------------|-------------------------------------------------------------------|
| `mcp-agents`                       | `claude-code-operator  operator` and `claude-code-viewer  viewer` |
| `mcp-connect claude-code-viewer`   | `added openvas-claude-code-viewer to Claude Code`                 |
| `mcp-connect claude-code-operator` | `added openvas-claude-code-operator to Claude Code`               |

Claude Code keeps the token in `~/.claude.json`. Don't share that file or the output of `claude mcp get`, which can show the header.

**Permission tests.** Start a new Claude Code session and ask for each step. Add "use only the MCP tools, no shell commands"; otherwise Claude Code may fall back to `scanctl`, which uses your own Google sign-in and tests nothing. The same goes for a `scanctl` command you run yourself, also with `!` in Claude Code. The server runs one scan at a time, so do the last test only after the scan from section 13.4 has finished.

| **Ask Claude Code**                                  | **Expect**                                                                  |
|------------------------------------------------------|-----------------------------------------------------------------------------|
| "Call whoami on both OpenVAS servers"                | `viewer` without `scans:write`; `operator` with it                          |
| "With the viewer, start a scan of 10.60.0.10/32"     | Refused: `is not allowed to do this (scans:write)`                          |
| "With the operator, start a scan of 203.0.113.10/32" | Refused: `outside the allowed scan ranges`                                  |
| "With the operator, start a scan of 10.60.0.10/32"   | A scan ID; the VM starts, which also proves the custom roles are sufficient |

To end the last test without the 1–3 hour feed load, ask the operator to stop that scan with `force`. That deletes the VM within a minute or two with no report, and it also tests the delete permission. Without `force` the VM keeps running while it boots, and a teardown in that time fails (section 13.7).

**Permissions as deployed (read-only).** Mask the project ID before you save the output:

```bash
OV_PROJECT=$(sed -n 's/^project_id *= *"\(.*\)"/\1/p' terraform.tfvars)
gcloud projects get-iam-policy "$OV_PROJECT" --flatten="bindings[].members" --filter="bindings.members:openvas-mcp@" \
  --format="table[box](bindings.role.basename():label=ROLE,bindings.condition.expression:label=CONDITION)"
```

**Expect:**

| **Role**                      | **Condition**                              |
|-------------------------------|--------------------------------------------|
| `openvas_scan_launch_context` | None                                       |
| `openvas_scan_launcher`       | Only names that start with `openvas-scan-` |

**Revoke or rotate.** To revoke an agent, delete its line from `mcp_agents` and apply; the server stops accepting its token within about a minute. For a new token, replace it and connect again:

```bash
terraform apply -replace='random_password.mcp_agent["claude-code-viewer"]'
../scanctl mcp-connect claude-code-viewer
```

Then start a new Claude Code session and ask "Call whoami on the OpenVAS viewer server". **Expect:** `viewer`, which shows that the new token works.

### **13.7 Teardown**

**First, check that no scan VM is left.** The destroy deletes the service account that a scan VM uses to delete itself. A VM that is still running then stays, is billed until its 12-hour limit, and blocks the subnet's deletion.

```bash
cd "$(git rev-parse --show-toplevel)/openvas/terraform"
OV_PROJECT=$(sed -n 's/^project_id *= *"\(.*\)"/\1/p' terraform.tfvars)
gcloud compute instances list --project "$OV_PROJECT" --filter="labels.openvas-scan=true" --format="table(name,zone.basename(),status)"
```

**Expect:** no VMs. A warning that the filter key was not present means the same. If a scan VM is listed, delete it. This removes the VM and its disk without asking, and leaves no report:

```bash
gcloud compute instances list --project "$OV_PROJECT" --filter="labels.openvas-scan=true" --format="value(name,zone.basename())" \
  | tr -d '\r' | while read -r VM ZONE; do
      gcloud compute instances delete "$VM" --project "$OV_PROJECT" --zone "$ZONE" --quiet </dev/null
    done
```

**Then destroy:**

```bash
cd "$(git rev-parse --show-toplevel)/openvas/terraform"
BUCKET=$(terraform output -raw bucket)
gcloud storage rm --recursive --all-versions "gs://$BUCKET/**"
terraform destroy
printf '%-26s %s\n' "Terraform resources left" "$(terraform state list | wc -l)"
```

**Expect:** `Destroy complete!` (52 destroyed with the example settings), then `0` resources left. The bucket is emptied first because it has `force_destroy = false`. That also deletes the two config files Terraform put there, so the count is 2 lower than the 54 resources the two stages created.

If the destroy stops partway, fix the cause (section 13.8) and run `terraform destroy` again. If Terraform asks for a backend initialization, for example after the offline tests (section 13.9), run `terraform init -reconfigure` first.

`terraform destroy` removes the VPC, NAT, test target, service accounts, bucket, registry (with its images), secret, Cloud Run service, and scheduler job. The APIs stay enabled. To remove everything, delete the dedicated project in the console afterwards.

Reset the local settings so a redeploy starts at stage 1 (the image tags point at the destroyed registry), and remove the local copies of the images:

```bash
rm -f images.auto.tfvars
sed -i 's/^images_pushed *= *true/images_pushed = false/' terraform.tfvars
docker images --format '{{.Repository}}:{{.Tag}}' | grep '/openvas/\(mcp\|runner\):' | xargs -r docker rmi
```

Remove the two agents from Claude Code; their server is gone:

```bash
claude mcp remove --scope user openvas-claude-code-viewer
claude mcp remove --scope user openvas-claude-code-operator
```

### **13.8 Troubleshooting**

| **Symptom**                                                                                                                                      | **Cause**                                                                                                                                                                                                                                | **Fix**                                                                                                                                                                                                                                                                                                      |
|--------------------------------------------------------------------------------------------------------------------------------------------------|------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|--------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| **`gcloud projects create`: "already in use" or "already exists"**                                                                               | Project IDs are unique across all of Google Cloud                                                                                                                                                                                        | Run the `OV_PROJECT=` line again for a new random part, then the create line                                                                                                                                                                                                                                 |
| **`gcloud billing projects link`: permission denied**                                                                                            | `$BILLING` names a billing account the organization admin cannot use (compare the `resource:` in the error with `echo "$BILLING"`), often a stale value from another shell; or the admin lacks Billing Account User on the right account | Reset it: `BILLING=$(gcloud billing projects describe class-6-5-tiqs --format='value(billingAccountName)')`, check with `gcloud billing accounts list`, then rerun only the link line. If the account is right, add `<GCP_ORG_ADMIN>` as Billing Account User (Billing > Account management > Add principal) |
| **Stage 2 apply: an organization policy blocks the Cloud Run service**                                                                           | The organization requires the Cloud Run invoker IAM check, which this design turns off (it uses its own bearer tokens)                                                                                                                   | Stop and decide before changing any organization policy; the alternative is `mcp_domain_name` with the Cloud Armor allowlist                                                                                                                                                                                 |
| **Plan: "images_pushed = true needs runner_image_tag..."**                                                                                       | `images_pushed` set before the images were built                                                                                                                                                                                         | Run `../build-images.sh`, which writes `images.auto.tfvars`                                                                                                                                                                                                                                                  |
| **`build-images.sh`: "failed to connect to the docker API"**                                                                                     | Docker Desktop is not running                                                                                                                                                                                                            | Start Docker Desktop, wait for it to say running, and rerun                                                                                                                                                                                                                                                  |
| **First apply: "API has not been used in project" or 403**                                                                                       | The APIs were just enabled and are still propagating                                                                                                                                                                                     | Wait a minute and apply again                                                                                                                                                                                                                                                                                |
| **`scanctl status`: "no heartbeat yet" for more than 30 minutes**                                                                                | The VM is still installing Docker or pulling images, or the startup failed                                                                                                                                                               | `../scanctl serial "$SCAN_ID"`; for a deeper look set `enable_iap_ssh = true` and `keep_vm_on_failure = true`                                                                                                                                                                                                |
| **`scanctl serial`: `startup-script: cannot execute: required file not found` (exit status 127)**                                                | `files/startup.sh` has Windows line endings, so `#!/bin/bash\r` is not a valid interpreter; the VM then sits idle until `max_run_duration` deletes it                                                                                    | Convert the `openvas/` files to LF (`sed -i 's/\r$//' <file>`); `terraform test` now fails on CRLF. Apply (the instance template is replaced), then `../scanctl stop <SCAN_ID> --force` and start a new scan                                                                                                 |
| **Scan VM deletes itself within minutes, no heartbeat; startup log: `failed to copy ... dial tcp ...:443: i/o timeout`**                         | Cloud NAT ran out of ports during the parallel image pulls (NAT log: `allocation_status: DROPPED`)                                                                                                                                       | `network.tf` now uses dynamic port allocation (1,024 to 8,192 per VM). Apply, then start a new scan. Read the startup log with `gcloud logging read 'logName:"google_metadata_script_runner"' --project "$OV_PROJECT" --freshness 1h`                                                                        |
| **Scan VM deletes itself during image pulls; startup log: `failed to copy: read tcp ... read: connection timed out`, no NAT `DROPPED` entries**  | A download from Greenbone's registry stalled                                                                                                                                                                                             | `startup.sh` now retries the pull up to 5 times; the log shows `pulling images (attempt N of 5)`. If all 5 fail, the registry is down: try again later                                                                                                                                                       |
| **`scanctl status`: `phase: failed` right after "feeds ready"; log ends in `GvmResponseError: Response Error 400. Error in host specification`** | gvmd rejects IPv4 CIDR blocks narrower than /30, such as `10.60.0.10/32`                                                                                                                                                                 | Fixed in `runner/scan.py` (`gvm_hosts`): rebuild with `../build-images.sh`, apply, and scan again. On an older runner image, pass a plain IP: `../scanctl run 10.60.0.10`                                                                                                                                    |
| **`curl .../healthz` from outside: `404`, HTML page, nothing in the Cloud Run logs**                                                             | Cloud Run reserves some paths that end in `z`; Google's front end answers before the app                                                                                                                                                 | Not a fault. Check readiness with `gcloud run services list` (section 13.3)                                                                                                                                                                                                                                  |
| **Two `openvas-lab-*` projects**                                                                                                                 | The create lines in 13.1 were run twice                                                                                                                                                                                                  | Keep the one in `terraform.tfvars`; delete the other with `gcloud projects delete <ID>` (recoverable for 30 days)                                                                                                                                                                                            |
| **The scan finds no hosts**                                                                                                                      | The target is down, or the firewall rule is missing                                                                                                                                                                                      | Check section 13.2's instance and firewall listings                                                                                                                                                                                                                                                          |
| **`scanctl mcp-connect`: "no agent ..."**                                                                                                        | The name is not in `mcp_agents`, or it was added but not applied                                                                                                                                                                         | Add it to `terraform.tfvars` and run `terraform apply`                                                                                                                                                                                                                                                       |
| **Stage 1 apply: `Role (.../openvas_...) does not exist in the resource's hierarchy`**                                                           | A custom role was created seconds earlier and is not visible everywhere yet                                                                                                                                                              | Run `terraform apply` again                                                                                                                                                                                                                                                                                  |
| **Stage 2 apply: `container failed the configured startup probe checks`, no error in the service's logs**                                        | The container started too slowly                                                                                                                                                                                                         | Run `terraform apply` again; it replaces the failed service. The limit is 2 minutes (`startup_probe` in `mcp.tf`)                                                                                                                                                                                            |
| **`gcloud billing projects link` or `services enable`: permission denied right after `projects undelete`**                                       | The restored project is not visible to every Google service yet                                                                                                                                                                          | Wait a minute and run the command again                                                                                                                                                                                                                                                                      |
| **An agent's `start_scan` fails with 403 `Required 'compute...' permission`**                                                                    | The custom roles in `iam.tf` lack a permission, for example after a change to the VM template                                                                                                                                            | Add the named permission to `scan_launcher` (acts on the VM or its disk) or `scan_launch_context` (anything else), then apply                                                                                                                                                                                |
| **`terraform plan`: "Project ... has been deleted"**                                                                                             | The dedicated project is pending deletion                                                                                                                                                                                                | Restore it (section 13.1)                                                                                                                                                                                                                                                                                    |
| **`terraform destroy`: `resourceInUseByAnotherResource` on the `openvas-scanner` subnet**                                                        | A scan VM is still running in the subnet. Its service account is already deleted, so it cannot delete itself                                                                                                                             | List and delete the scan VM (first block of section 13.7), then run `terraform destroy` again                                                                                                                                                                                                                |
| **`terraform destroy` stops at the bucket**                                                                                                      | The bucket still holds objects or old versions                                                                                                                                                                                           | Run the `gcloud storage rm --all-versions` line in section 13.7, then destroy again                                                                                                                                                                                                                          |
| **`terraform` (any command): `invalid_grant` "reauth related error (invalid_rapt)"**                                                             | The organization makes Google sign-ins expire; Terraform's Application Default Credentials timed out. Nothing ran                                                                                                                        | `gcloud auth application-default login` (Terraform) and `gcloud auth login` (gcloud, `scanctl`), then run the command again                                                                                                                                                                                  |
| **`terraform destroy`: "Error acquiring the state lock", `Error 412 ... conditionNotMet`**                                                       | An earlier run ended (expired sign-in, Ctrl+C) without releasing its lock                                                                                                                                                                | Check that no other `terraform.exe` is running (`tasklist \| grep -i terraform`; VS Code's `ms-terraform-lsp.exe` takes no locks), then `terraform force-unlock` with the lock ID from the error; `terraform plan -destroy` shows what is left                                                               |

### **13.9 Offline tests**

These need no credentials and make no cloud calls. Run them after any change in `openvas/` or `python/`.

**Set up once:**

```bash
cd "$(git rev-parse --show-toplevel)/openvas/terraform"
terraform init -backend=false
cd ../mcp_server
python -m venv .venv
.venv/Scripts/python -m pip install --quiet --disable-pip-version-check -r requirements.txt -r requirements-dev.txt
```

`-backend=false` leaves the state bucket alone. Run that `terraform init` line again if the Terraform suite says a provider is missing.

**Run all the tests:**

```bash
cd "$(git rev-parse --show-toplevel)"
python python/offline_tests.py
```

**Expect** (about 10 seconds; the times vary):

```text
================================================================================================
FINAL SCOREBOARD - OFFLINE TESTS
================================================================================================
Suite 1: Gate checker and runner (unittest) PASS=58  FAIL=00  ERROR=00  TIME=  0s  -> PASS
Suite 2: OpenVAS Terraform plans            PASS=10  FAIL=00  ERROR=00  TIME=  5s  -> PASS
Suite 3: OpenVAS MCP server lint (ruff)     PASS=01  FAIL=00  ERROR=00  TIME=  0s  -> PASS
Suite 4: OpenVAS MCP server (pytest)        PASS=27  FAIL=00  ERROR=00  TIME=  6s  -> PASS
------------------------------------------------------------------------------------------------
PASS   : 96
FAIL   : 0
ERROR  : 0
Suites fully passed: 4 of 4

RESULT: ALL 4 SUITES PASSED.
```

- **PASS:** every test in the suite passed.
- **FAIL:** a test failed. The suite's last lines are printed above the scoreboard.
- **ERROR:** the suite did not run, crashed, or is not set up yet.

The exit code is 0 when every suite passed, and 2 otherwise. To run only some suites, use for example `--suites 2 4`. The Terraform tests use a mock Google provider, and your `terraform.tfvars` does not change the results.

**What the 10 Terraform tests check:**

| **Test**                            | **Checks**                                                                                                                                                    |
|-------------------------------------|---------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `stage1_defaults`                   | Stage 1 has no Cloud Run service; the monthly job is paused; no test target unless asked; the startup script and the two `config/` files have LF line endings |
| `stage1_with_domain`                | With `mcp_domain_name` set, stage 1 still plans (the load balancer waits for stage 2)                                                                         |
| `stage2_with_domain`                | Stage 2 creates Cloud Run and the load balancer                                                                                                               |
| `stage2_needs_image_tags`           | `images_pushed = true` without image tags is refused                                                                                                          |
| `test_target`                       | The test target is at `10.60.0.10` with no external IP                                                                                                        |
| `scan_vm_bucket_access_by_prefix`   | The scan VM only reads `config/`, and its write access never reaches `config/` or `requests/`                                                                 |
| `launchers_reach_only_scan_vms`     | The MCP server and scheduler can change only VMs named `openvas-scan-*`; the test target does not match; the role without a condition cannot change VMs       |
| `mcp_server_writes_only_requests`   | The MCP server reads the bucket and writes only `requests/`                                                                                                   |
| `agent_tokens_are_stored_as_hashes` | Secret Manager gets each agent's role and token hash, never a token                                                                                           |
| `agent_role_must_be_known`          | A role other than `viewer` or `operator` is refused                                                                                                           |

---

## **14. Evidence and masking**

Capture screenshots as you go through sections 4 to 11, and always before a teardown. Before saving or publishing any capture, cover:

| **Value**                                                                                    | **Placeholder in text**                                 |
|----------------------------------------------------------------------------------------------|---------------------------------------------------------|
| Entra tenant ID (also in sign-in URLs) and organization name                                 | `<TENANT_ID>`                                           |
| AWS account ID, and role IDs starting `AROA`                                                 | `############`                                          |
| AWS account name and email, and the access portal ID (`d-...` in its URL)                    | `<AWS_ACCOUNT_NAME>`, `<PERSONAL_EMAIL>`, `<PORTAL_ID>` |
| Google Cloud organization ID                                                                 | `<GCP_ORGANIZATION_ID>`                                 |
| Google Cloud project number, and `csesidx` in console URLs                                   | `<PROJECT_NUMBER>`                                      |
| Object, client, request, correlation, and session IDs; the ID at the end of a Linux username | `<ID>`                                                  |
| IP addresses, sign-in locations, and billing amounts                                         | Solid box                                               |
| Organization admin and Azure admin accounts                                                  | `<GCP_ORG_ADMIN>`, `<AZURE_ADMIN_UPN>`                  |
| Personal emails, Windows username, PC name                                                   | `<PERSONAL_EMAIL>`, `<user>`                            |
| Profile photos and the bookmarks bar                                                         | Solid box                                               |

Never capture the password, MFA codes or QR codes, session tokens, or cookies. Lab names stay visible: the test user, the group, the pool and provider IDs, the app names, and `class-6-5-tiqs`.

---

## **15. Troubleshooting**

### **15.1 Layers**

Work through the layers in order: **Entra sign-in and MFA** > **app assignment** > **token claims** > **cloud trust (SAML or workforce provider)** > **cloud permissions**. Fix the first layer that fails.

### **15.2 Known problems**

| **Symptom**                                                                              | **Layer**               | **Cause**                                                                                                                                                                                                                                                                                                                             | **Fix**                                                                                                                                                                                                                                                                                                                     |
|------------------------------------------------------------------------------------------|-------------------------|---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|-----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| **`aws_ssoadmin_account_assignment`: group not found**                                   | SCIM                    | The group is not in AWS yet                                                                                                                                                                                                                                                                                                           | Section 5.1: Provision on demand, then apply again                                                                                                                                                                                                                                                                          |
| **Google: "not authorized" or 403 after sign-in**                                        | Token claims or IAM     | No `groups` claim in the token, or the role is not bound                                                                                                                                                                                                                                                                              | Check the group is assigned to the Google app; use **Debug IdP token** on the provider in the console                                                                                                                                                                                                                       |
| **Google: AADSTS50105 "not assigned to a role for the application"**                     | App assignment          | The user is not in the group (or revoked)                                                                                                                                                                                                                                                                                             | Check `user_in_group = true` and the group's members                                                                                                                                                                                                                                                                        |
| **Google: AADSTS50011 redirect URI mismatch**                                            | Entra app               | Pool or provider ID changed after the app was created                                                                                                                                                                                                                                                                                 | Apply again so the app's redirect URI matches                                                                                                                                                                                                                                                                               |
| **Workforce pool: permission denied**                                                    | Google IAM              | Application Default Credentials are not the organization admin                                                                                                                                                                                                                                                                        | `gcloud auth application-default login` as `<GCP_ORG_ADMIN>`                                                                                                                                                                                                                                                                |
| **Workforce pool: ID already exists**                                                    | Google                  | The pool was kept at teardown, or deleted less than 30 days ago, and was not imported                                                                                                                                                                                                                                                 | Sections 3.1 to 3.3, then apply again; what the failed apply created stays. Or set a new `workforce_pool_id`                                                                                                                                                                                                                |
| **Plan: "allowed_account_ids" error**                                                    | AWS credentials         | The AWS login is for another account                                                                                                                                                                                                                                                                                                  | Set `aws_profile` or sign in to the lab account                                                                                                                                                                                                                                                                             |
| **Sign-in blocked by another policy**                                                    | Conditional Access      | A tenant-wide policy applies                                                                                                                                                                                                                                                                                                          | Sign-in logs > the failed sign-in > **Conditional Access** tab                                                                                                                                                                                                                                                              |
| **Entra sign-in error 53004**, shortly after the first sign-in                           | MFA registration        | Seen once, for `jane.doe` on 2026-12-29 at 05:46 UTC; Microsoft describes 53004 as MFA registration blocked because of suspicious activity                                                                                                                                                                                            | Wait a few minutes and sign in again in a new private window; it worked by 05:50 UTC                                                                                                                                                                                                                                        |
| **SCIM: user `Failure`, "The attribute name is required"**                               | SCIM provisioning       | AWS IAM Identity Center needs a first and last name, and the user had neither                                                                                                                                                                                                                                                         | Terraform sets `user_given_name` and `user_surname`; apply, then provision the user on demand again                                                                                                                                                                                                                         |
| **AWS: "Something doesn't compute. We couldn't verify your sign-in credentials."**       | SAML (AWS app)          | CloudTrail `signin.amazonaws.com` `ExternalIdPDirectoryLogin`: "Response contains invalid name id policy format". Sign-in started from the My Apps tile (IdP-initiated); the decoded SAML response had a `persistent` Name ID and Entra's default claims, not the app's custom claims (Graph returns 404 for the app's claims policy) | Start from the AWS access portal URL (`terraform output -raw aws_access_portal_url`) instead. To fix the tile too (changes the AWS lab's shared app): re-save the **Unique User Identifier (Name ID)** claim with format **Email address**, or set **Sign on URL** in **Basic SAML Configuration** to the access portal URL |
| **Google sign-in: "Need admin approval" for Google Cloud Workforce Identity Federation** | Google app consent      | The app had no admin consent, and the tenant's user consent setting does not let users consent to it                                                                                                                                                                                                                                  | Terraform now grants admin consent for `openid`, `profile`, and `email` (`5-entra-gcp-app.tf`); apply, then sign in again in a new private window                                                                                                                                                                           |
| **SCIM: user `Failure`, Conflict "Duplicate unique attribute value for emails.value"**   | SCIM provisioning       | A disabled AWS user from before a teardown still holds the email                                                                                                                                                                                                                                                                      | Section 3.4: delete the old user in AWS, then Provision on demand again                                                                                                                                                                                                                                                     |
| **`az login`: no browser opens**                                                         | Azure CLI sign-in       | Azure CLI 2.61+ uses a Windows sign-in window, which can open behind other windows                                                                                                                                                                                                                                                    | Alt + Tab to find it; or `az login --tenant "$TENANT_ID" --use-device-code`; or `az config set core.enable_broker_on_windows=false` to use the browser                                                                                                                                                                      |
| **`bash: <NAME>: No such file or directory`**                                            | Shell                   | A placeholder in angle brackets was run as a command; bash reads `<` as "read from a file"                                                                                                                                                                                                                                            | Run section 2.0, then copy the block unchanged                                                                                                                                                                                                                                                                              |
| **`gcloud auth login`: "You attempted to log in as account [...]"**                      | Google sign-in          | Something other than an account (for example an ID) was given after `login`                                                                                                                                                                                                                                                           | Run `gcloud auth login` with nothing after it, and choose the account in the browser                                                                                                                                                                                                                                        |
| **SSH-in-browser: "An error occurred while requesting for the public key certificate"**  | Google OS Login         | The Linux username is still held by a deleted user of the same name ("The specified username or UID is not unique"), so Google creates no Linux account for the new user                                                                                                                                                              | The mapping in `8-gcp-workforce.tf` adds part of the object ID to the username. Apply it, close all private windows, and sign in again (section 9.2)                                                                                                                                                                        |
| **`terraform destroy`: 404 "Unable to read the company information from the directory"** | Entra (Microsoft Graph) | Seen twice, on 2026-12-27 and 2026-12-28. Terraform deleted the AI agent's service principal and its secret at the same time; Entra's audit log shows the secret's removal failing (`DirectoryObjectNotFoundException`) within milliseconds of the service principal's deletion                                                       | Fixed on 2026-12-28: the code removes the secret first (`depends_on` in `11-ai-agent.tf`), and the 2026-12-29 teardown finished in one run. If it still happens, run `terraform destroy` again. Do not use `terraform state rm`: it would leave the app and its secret in Entra                                             |
| **Stage 1 fails on `aws_ssoadmin_account_assignment` although the switches were reset**  | Local settings          | The reset ran in the repo root, on a second `terraform.tfvars` there. Terraform reads only `terraform/terraform.tfvars`                                                                                                                                                                                                               | Run the reset in section 1 again, from its `cd` line, and delete the file in the repo root                                                                                                                                                                                                                                  |

### **15.3 Commands**

```bash
cd "$(git rev-parse --show-toplevel)/terraform"
terraform state list
```

```bash
terraform output
```

```bash
az rest --method get --url "https://graph.microsoft.com/v1.0/users/entra-id-test-user@tiqs.net?\$select=accountEnabled" --query "{UserEnabled:accountEnabled}" -o table
```

```bash
gcloud iam workforce-pools providers describe entra-oidc --workforce-pool=entra-cross-cloud-pool --location=global \
  --format="table(state,oidc.webSsoConfig.responseType:label=RESPONSE_TYPE)"
```

```bash
aws sso-admin list-instances --query "Instances[].{Name:Name,Status:Status}" --output table
```

| **Command**                  | **Shows**                                           |
|------------------------------|-----------------------------------------------------|
| `terraform state list`       | What Terraform manages                              |
| `terraform output`           | Sign-in URLs and status (the password stays hidden) |
| `az rest`                    | Whether the user is enabled                         |
| `gcloud iam workforce-pools` | Whether the workforce provider is active            |
| `aws sso-admin`              | Whether IAM Identity Center is active               |

---

## **16. Version history**

Every deployment, test, and teardown, oldest first. Each row describes the state at that time; the state now is in [**Current status**](#current-status). The numbers are this runbook's own and do not match the README's versions.

| **Version** | **Date**   | **Changes**                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                               |
|-------------|------------|---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| **0.1**     | 2026-12-19 | Code complete. `terraform validate` passes; `terraform plan` shows 11 to add, 0 to change, 0 to destroy.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                  |
| **0.2**     | 2026-12-19 | **Stage 1 applied** (03:01 UTC on 2026-12-20): 11 resources created. Entra user, group, MFA policy, Google app, workforce pool and provider, and project role verified. Waiting for SCIM to copy the group to AWS before stage 2.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                         |
| **1.0**     | 2026-12-20 | **Stage 2 applied**: `BalericaBank-Operator` assigned to the group. Fixes: user given a first name, last name, and `mail` (SCIM and SAML need them). AWS sign-in **verified** through the access portal URL with MFA; the My Apps AWS tile still fails (section 6.2). Google Cloud console sign-in **verified** with MFA (Entra sign-in log: Success, multifactor). Project access on `class-6-5-tiqs` confirmed (console opens the project). The sign-in URL output now opens that project.                                                                                                                                                                                                                                                                              |
| **1.1**     | 2026-12-20 | **Revocation verified**: `user_in_group = false` applied (Entra removed the member at 05:38 UTC); AWS group membership 0 after SCIM. At 05:42 UTC, fresh sign-ins failed: Google Cloud blocked by Entra (AADSTS50105, not assigned), AWS refused at sign-in. Before revocation, AWS console sign-in as `BalericaBank-Operator` succeeded (CloudTrail `ConsoleLogin`, 05:32 UTC). Access not yet restored (`user_in_group` still `false`).                                                                                                                                                                                                                                                                                                                                 |
| **1.2**     | 2026-12-20 | **Access restored**: `user_in_group = true` applied; the user is back in `CrossCloud_EntraID_Users`. `terraform plan` shows no changes.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                   |
| **1.3**     | 2026-12-20 | **Five users added** (section 10): `terraform apply` asked for the five usernames; 11 added, 2 changed. The SCIM sync step ran at 06:20 UTC: all five users created in AWS and added to the group (AWS members 6, Entra members 6). MFA policy covers 6 users. `terraform plan` with the same names shows no changes. First sign-ins not yet tested.                                                                                                                                                                                                                                                                                                                                                                                                                      |
| **1.4**     | 2026-12-20 | **Five added users removed** (section 10.6) to stay within the single P2 license: the five names set to `""` in `terraform.tfvars`; 0 added, 2 changed, 11 destroyed (06:31 UTC). Entra group has 1 member again; MFA policy covers 1 user; the five are in Entra's Deleted users. Their AWS users remain until the next SCIM cycle disables them. `terraform plan` shows no changes.                                                                                                                                                                                                                                                                                                                                                                                     |
| **1.5**     | 2026-12-21 | **OpenVAS code added** (section 13): `openvas/`, Google Cloud only, own Terraform state, optional test target. Code review fixes applied. `terraform validate` and 6 offline plan tests pass; MCP server lint and 24 tests pass; gate 12 passes. **Not deployed**: needs a dedicated project with billing.                                                                                                                                                                                                                                                                                                                                                                                                                                                                |
| **1.6**     | 2026-12-22 | **Main deployment destroyed** (02:11 UTC): `terraform destroy` removed every resource; the workforce pool and provider were soft-deleted (Google keeps them 30 days). The old Entra user went to Deleted users.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                           |
| **1.7**     | 2026-12-22 | **Stage 1 rebuilt** (section 4): 9 of 11 created at 02:19 UTC with new Entra IDs (user, group, Google app, MFA policy); the pool failed with 409 "already exists". Fix: `gcloud iam workforce-pools undelete` for the pool and provider, then an apply with `import` blocks at 02:27 UTC: 2 imported, 1 added, 1 changed (provider pointed at the new Google app). `terraform plan` shows no changes.                                                                                                                                                                                                                                                                                                                                                                     |
| **1.8**     | 2026-12-22 | **Sections 5, 6, 11, and 14 redone**: six disabled AWS users from before the destroy were deleted (their emails blocked SCIM with a Conflict), then the test user was provisioned. Google sign-in first stopped at "Need admin approval"; Terraform now grants admin consent for `openid`, `profile`, `email`. Applies at 02:55, 03:08, 03:21 UTC; revocation confirmed (My Apps without tiles, evidence 18).                                                                                                                                                                                                                                                                                                                                                             |
| **1.9**     | 2026-12-22 | **Torn down** (section 12.2) at 04:21 UTC: state empty; Entra user, group, Google app, MFA policy, and project role removed. Workforce pool and provider kept (`ACTIVE`) for the next rebuild (section 3).                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                |
| **1.10**    | 2026-12-22 | **OpenVAS deployed** (section 13) in a new dedicated project: stage 1 (44 added), images built, stage 2 (1 added, 2 changed); Cloud Run service ready. A stale `$BILLING` and a second, empty project came up in 13.1 (troubleshooting rows added).                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                       |
| **1.11**    | 2026-12-22 | **First OpenVAS scan failed at boot**: `startup.sh` had CRLF line endings (exit status 127). Files converted to LF; `terraform test` checks it. Idle VM deleted; apply 05:32 (1 add, 4 change, 1 destroy); rescan at 05:33 reached "starting stack".                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                      |
| **1.12**    | 2026-12-22 | **Second OpenVAS scan failed at image pull** (05:35): Cloud NAT dropped connections (64 ports per VM). Dynamic ports applied 05:40; third scan pulled all images with no drops, heartbeat 05:47 (`loading_feeds`).                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                        |
| **1.13**    | 2026-12-22 | **Third OpenVAS scan failed after feed loading** (06:56): gvmd refused `10.60.0.10/32` ("Error in host specification"). Runner now sends a plain IP. Pending: rebuild images, apply, rescan.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                              |
| **1.14**    | 2026-12-22 | **Images rebuilt** (07:13). **Fourth scan failed at image pull** (07:22, registry stall). Pull retries applied 07:27; fifth scan pulled in 9 min on attempt 1, heartbeat 07:40 (`loading_feeds`).                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                         |
| **1.15**    | 2026-12-22 | **Fifth scan finished** (09:34, exit 0). Feeds ready 09:25 (199,103 tests); target created as `10.60.0.10` (the `/32` fix works); scan took 9 min; report uploaded (2 Low, 17 Log) and the VM deleted itself. Test target still running.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                  |
| **1.16**    | 2026-12-22 | **OpenVAS torn down** (about 18:05 UTC). First destroy hit an expired Google sign-in and left a stale lock after removing most resources; after a re-login and `force-unlock`, the second destroy removed the last 12 (bucket and API entries). State empty; no VMs, Cloud Run, VPC, registry, secrets, or buckets left in the project. APIs stay enabled (no cost). The duplicate project was deleted (restorable for 30 days); the deployed project remains for a redeploy.                                                                                                                                                                                                                                                                                             |
| **1.17**    | 2026-12-22 | **Local cleanup:** Python and lint caches and old gate reports deleted; `openvas/terraform/images.auto.tfvars` deleted and `images_pushed = false`, so a redeploy starts at stage 1; the 4 local OpenVAS images removed from Docker Desktop.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                              |
| **1.18**    | 2026-12-22 | **AI agent permissions written, not deployed yet** (sections 13.6 and 8): read-only Entra audit agent; MCP agents and tokens in Terraform; custom roles replace `roles/compute.instanceAdmin.v1`; gate 13. Plans: main 21 to add, OpenVAS 10 offline tests pass. Both `openvas-lab-*` projects are now pending deletion, the deployed one included: restore it (section 13.1) before a redeploy.                                                                                                                                                                                                                                                                                                                                                                          |
| **1.19**    | 2026-12-22 | **OpenVAS redeployed with the AI agents** (about 21:00 UTC) in the restored project. Two errors on the way: a new custom role was not visible yet (apply again), and the MCP server passed its 30-second startup limit (now 2 minutes). `terraform plan` shows no changes.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                |
| **1.20**    | 2026-12-22 | **AI agent permission tests passed** (21:32 UTC, section 13.6): viewer refused, operator refused outside the allowed range, operator started and force-stopped a scan. The audit log shows `openvas-mcp` created and deleted the VM. Before that, `scan_status` and `start_scan` failed for every agent; fixed in `backends/gcp.py`. Entra agent (section 8) not deployed yet.                                                                                                                                                                                                                                                                                                                                                                                            |
| **1.21**    | 2026-12-22 | **OpenVAS torn down again** (about 22:00 UTC): bucket emptied, 52 destroyed, state empty. Both agents removed from Claude Code; local settings back to stage 1. The dedicated project is kept (no cost when empty) for a redeploy.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                        |
| **1.22**    | 2026-12-22 | **Main deployment rebuilt** (section 3, 21:53 UTC): 2 imported, 19 added, 1 changed, including the Entra AI audit agent; after the SCIM sync, stage 2 added the AWS assignment. Gate checker: 13 of 13 gates passed, gate 13 for the first time on a live agent.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                          |
| **1.23**    | 2026-12-22 | **OpenVAS redeployed** (22:25 UTC, stage 2 at about 22:29): 53 added, then 1 added and 2 changed; Cloud Run service ready. Scan `openvas-scan-20261222-223020-182a` started with `scanctl` at 22:30 and finished at 00:21 UTC on 2026-12-23 (exit code 0); report downloaded. **Torn down** by 00:42 UTC (section 13.7): state empty, and no VMs, disks, addresses, routers, buckets, Cloud Run services, image repositories, or secrets left. Project kept.                                                                                                                                                                                                                                                                                                              |
| **1.24**    | 2026-12-23 | **Entra AI audit agent tested** (section 8.1; 00:46 to 00:54 UTC): the first run could not read the MFA policy, so `Policy.Read.All` replaced `Policy.Read.ConditionalAccess` (1 added, 1 changed, 1 destroyed). Second run: user and MFA policy read, change to the user refused, gate 13 passed 8 of 8.                                                                                                                                                                                                                                                                                                                                                                                                                                                                 |
| **1.25**    | 2026-12-23 | **Main deployment torn down** by 01:14 UTC (section 12.2): 20 destroyed, state empty; user, group, MFA policy, Google app, AI agent, project role, and AWS assignment gone. Workforce pool and provider kept (`ACTIVE`). The group and the user were still listed in AWS, with no access, until the next SCIM cycle. Nothing from this project is deployed.                                                                                                                                                                                                                                                                                                                                                                                                               |
| **1.26**    | 2026-12-23 | **Main deployment rebuilt with the server login test** (section 9; `vm_login_test = true`, stage 1 only, `aws_group_synced = false`). The first sign-in link failed with a Google 403: it used `console.cloud.google.com` instead of `console.cloud.google`; fixed. At 20:03 UTC the test user opened a shell on `entra-login-test` through Entra as `entra_id_test_user`. Evidence 22 (shell) and 23 (MFA sign-in log).                                                                                                                                                                                                                                                                                                                                                  |
| **1.27**    | 2026-12-23 | **Server login test VM deleted** (section 9.3; `vm_login_test = false`) by 20:12 UTC: the VM, its disk, network, and roles are gone, and `terraform plan` shows no changes. Still deployed: stage 1 (user, group, MFA policy, Google app, workforce pool and provider, project role) and the Entra AI audit agent. None of it is billed by the hour. The AWS assignment is not deployed.                                                                                                                                                                                                                                                                                                                                                                                  |
| **1.28**    | 2026-12-23 | **Main deployment torn down again** (section 12.2) at about 20:27 UTC: state empty; user, group, MFA policy, Google app, AI agent, and project role gone. Workforce pool and provider kept (`ACTIVE`). Nothing from this project that grants access or costs money is deployed.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                           |
| **1.29**    | 2026-12-26 | **Main deployment rebuilt** (section 3), stages 1 and 2. The first apply failed with 409 "already exists" because the kept workforce pool had not been imported; `import` blocks fixed it. SCIM then failed with a Conflict until the old disabled AWS user was removed; the test user was created in AWS at 21:40 UTC and is in the AWS group. `BalericaBank-Operator` is assigned.                                                                                                                                                                                                                                                                                                                                                                                      |
| **1.30**    | 2026-12-26 | **Main deployment torn down** (section 12.3) at about 22:15 UTC: state empty; user, group, MFA policy, Google app, AI agent, project role, and AWS assignment gone. The workforce pool and provider were deleted too this time.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                           |
| **1.31**    | 2026-12-27 | **Main deployment rebuilt** (sections 3 to 5), stages 1 and 2: the test user was created at 02:40 UTC, the workforce pool is `ACTIVE`, and `terraform plan` shows no changes. **AI agent tested again** (section 8.1, 03:46 UTC): reads allowed, the change refused, the user unchanged. All 13 gates pass (03:47 UTC; gates 04 and 11 in a second run with empty added-user names).                                                                                                                                                                                                                                                                                                                                                                                      |
| **1.32**    | 2026-12-27 | **Server login test repeated** (section 9): the VM was created at 03:52 UTC. SSH first failed because the deleted test user still held the Linux username; adding part of the object ID to the username fixed it (section 15.2). The rebuilt user opened a shell by 04:26 UTC (evidence 24). VM, network, and roles deleted afterwards (section 9.3).                                                                                                                                                                                                                                                                                                                                                                                                                     |
| **1.33**    | 2026-12-27 | **Main deployment torn down** (section 12.2) at about 04:45 UTC: state empty; user, group, MFA policy, Google app, AI agent, project role, and AWS assignment gone. Workforce pool and provider kept (`ACTIVE`): the next rebuild imports them (sections 3.3 and 3.4). `aws_group_synced` is still `true` in `terraform.tfvars`: reset it first (section 1).                                                                                                                                                                                                                                                                                                                                                                                                              |
| **1.34**    | 2026-12-27 | **Main deployment rebuilt** (sections 3 to 5): stage 1 at 05:22 UTC (2 imported, 19 added, 1 changed), then stage 2. Sign-ins with MFA: AWS 05:40, Google Cloud 05:41 UTC. Gates: 12 of 13; gate 10 MANUAL, not run again. AI agent test passed again (05:45 UTC), and the agent was disabled and enabled again. Server login test passed: VM created at 05:50 UTC, SSH login worked, VM deleted (section 9).                                                                                                                                                                                                                                                                                                                                                             |
| **1.35**    | 2026-12-27 | **Revocation tested again** (section 11): Entra removed the member at 05:59 UTC; SCIM removed it in AWS and disabled the user at 06:17 UTC (membership 0). A new Google Cloud sign-in was refused at 07:41 UTC (AADSTS50105); the Entra log shows no new AWS sign-in attempt. Membership then restored in Entra; the sync back to AWS was not checked before the teardown.                                                                                                                                                                                                                                                                                                                                                                                                |
| **1.36**    | 2026-12-27 | **Main deployment torn down** (section 12.3) by 07:53 UTC: the first destroy stopped with a 404 on the AI agent's secret, and a second run removed the last 3 resources. State empty; the group is gone from AWS, where the old user is disabled. The workforce pool is `DELETED`: the next rebuild starts with sections 1 and 3.1 to 3.4.                                                                                                                                                                                                                                                                                                                                                                                                                                |
| **1.37**    | 2026-12-27 | **Main deployment rebuilt** (sections 3 to 5): stage 1 at 21:40 UTC (2 imported, 19 added, 1 changed), then stage 2. MFA sign-ins: AWS 21:59, Google Cloud 22:05 UTC. Gates: 12 of 13, no FAIL; gate 10 MANUAL, Google sign-in not found yet (the Entra log has it). AI agent test passed (22:13 UTC); agent then stopped, gate 13 passed. Server login test passed: SSH login worked (22:18 UTC), VM deleted. Section 10 skipped.                                                                                                                                                                                                                                                                                                                                        |
| **1.38**    | 2026-12-27 | **Revocation tested, then main deployment torn down** (sections 11 and 12.3): Entra removed the member at 22:25 UTC; SCIM removed it in AWS and disabled the user at 22:32 UTC (membership 0). No new sign-in was tried, so refusal was not tested this time. Destroy at 22:46 UTC: 22 destroyed, state empty; SCIM deleted the AWS group at 22:57 UTC. The workforce pool is `DELETED`: start the next rebuild with sections 1 and 3.1 to 3.4.                                                                                                                                                                                                                                                                                                                           |
| **1.39**    | 2026-12-28 | **OpenVAS deployed in a new project, then torn down** (section 13). Scan started 23:07 UTC on 2026-12-27, stopped before scanning: no report. MCP permission tests passed. The first destroy (about 00:50 UTC) failed on the subnet: the scan VM from the last MCP test was still running and could no longer delete itself. VM deleted by hand, second destroy finished at 01:06 UTC: state empty, nothing left. Project then deleted; the older empty one is kept.                                                                                                                                                                                                                                                                                                      |
| **1.40**    | 2026-12-28 | **Main deployment rebuilt** (sections 3 to 5): stage 1 at 02:03 UTC (2 imported, 19 added, 1 changed), SCIM sync 02:17, stage 2 at 02:36. MFA sign-ins: AWS 02:39, Google Cloud 02:50 UTC. **All 13 gates passed** (77 PASS, 0 MANUAL). AI agent test passed; agent stopped at 03:29, gate 13 passed. Server login test: VM created 04:40, SSH login allowed 04:41, VM deleted. The AWS CLI test did not finish (section 6.2). Section 10 skipped.                                                                                                                                                                                                                                                                                                                        |
| **1.41**    | 2026-12-28 | **Revocation tested, then main deployment torn down** (sections 11 and 12.3): Entra removed the member at 04:51 UTC; SCIM removed it in AWS and disabled the user at 04:57 (membership 0). No new sign-in was tried. Membership restored 05:01. The first destroy (05:10) hit the 404 on the agent's secret; the second finished at 05:13. State empty, AWS group gone. Pool `DELETED`: start with sections 1 and 3.1 to 3.4.                                                                                                                                                                                                                                                                                                                                             |
| **1.42**    | 2026-12-29 | **Main deployment rebuilt** (sections 3 to 9): stage 1 at about 04:45 UTC (2 imported, 19 added, 1 changed), then stage 2 (1 added). MFA sign-ins: AWS 05:05, Google Cloud 05:10 UTC. **All 13 gates passed** (05:17 UTC; 77 PASS, 0 MANUAL). AI agent test passed. Server login test: shell on the VM at 05:28 UTC, VM deleted. Evidence 25 to 28.                                                                                                                                                                                                                                                                                                                                                                                                                       |
| **1.43**    | 2026-12-29 | **Four users added, then removed** (section 10): 9 added, 2 changed at about 05:40 UTC. Only `jane.doe` signed in, to both clouds (evidence 29 and 30), so 11 of 13 gates passed: gate 05 FAIL (licenses), gate 10 MANUAL. After `jane.doe` was revoked, Entra refused new sign-ins to AWS (06:12) and Google Cloud (06:13) with AADSTS50105 (evidence 31). Removal: 2 changed, 9 destroyed.                                                                                                                                                                                                                                                                                                                                                                              |
| **1.44**    | 2026-12-29 | **Revocation tested, then main deployment torn down** (sections 11 and 12.3): Entra refused the test user's new sign-ins to AWS (06:27 UTC) and Google Cloud (06:28 UTC) with AADSTS50105; My Apps showed neither tile (evidence 32 to 34). Destroy at about 06:58 UTC: 22 destroyed in one run, no 404. State empty; AWS group gone, AWS user disabled. Pool `DELETED`: start with sections 1 and 3.1 to 3.4.                                                                                                                                                                                                                                                                                                                                                            |
| **1.45**    | 2026-12-29 | **OpenVAS deployed, scanned, tested, then torn down** (section 13): stage 1 (53 added), stage 2 (1 added, 2 changed). Scan `20261229T072948Z` of `10.60.0.10` started 07:11 UTC and finished with status `Done`; its VM deleted itself at 09:25 (2 Low, 17 Log, the same counts as on 2026-12-22); report downloaded. MCP tests all passed: viewer refused, operator refused outside the allowed range, and the operator started a scan (15:06) and stopped it with `force` (15:16); the audit log shows `openvas-mcp` did both. Viewer token replaced. Offline tests: 4 of 4 suites (96 PASS). Teardown by 15:30 UTC: 52 destroyed in one run, state empty, nothing left in the project, which is kept. Agents and local images removed; local settings back to stage 1. |
