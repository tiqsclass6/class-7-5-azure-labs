# **Runbook: One Entra ID User for AWS and Google Cloud**

Step-by-step procedure to deploy, test, revoke, and remove the project with Terraform. The overview is in [**README.md**](../README.md).

All commands run from **Git Bash** on Windows. In PowerShell, the `\` line breaks and `\$` in these commands fail.

Commands use shell variables such as `$TENANT_ID`, loaded once in [**section 1.0**](#10-load-the-values-once-per-git-bash-window) from `terraform/terraform.tfvars` and your current logins. Copy each block exactly as written; nothing needs editing, and no real ID has to be typed or pasted. Text in angle brackets, such as `<TENANT_ID>`, appears only in comments and descriptions.

---

## **Contents**

1. [**Current status**](#current-status)
2. [**Preflight (read-only)**](#1-preflight-read-only)
3. [**Configure**](#2-configure)
4. [**Stage 1: user, MFA, Google Cloud, AWS app assignment**](#3-stage-1-user-mfa-google-cloud-aws-app-assignment)
5. [**SCIM sync to AWS**](#4-scim-sync-to-aws)
6. [**Stage 2: AWS permission set**](#5-stage-2-aws-permission-set)
7. [**First sign-in and access tests**](#6-first-sign-in-and-access-tests)
8. [**Revocation test**](#7-revocation-test)
9. [**Evidence and masking**](#8-evidence-and-masking)
10. [**Teardown**](#9-teardown)
11. [**Troubleshooting**](#10-troubleshooting)
12. [**Add five users**](#11-add-five-users)
13. [**Gate checks**](#12-gate-checks)
14. [**OpenVAS on Google Cloud**](#13-openvas-on-google-cloud)
15. [**AI audit agent in Entra**](#14-ai-audit-agent-in-entra)
16. [**Server login test**](#15-server-login-test)

---

## **Current status**

| **Date**   | **State**                                                                                                                                                                                                                                                                                                                                                                                                                                                                                    |
|------------|----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| 2026-12-19 | Code complete. `terraform validate` passes; `terraform plan` shows 11 to add, 0 to change, 0 to destroy.                                                                                                                                                                                                                                                                                                                                                                                     |
| 2026-12-19 | **Stage 1 applied** (03:01 UTC on 2026-12-20): 11 resources created. Entra user, group, MFA policy, Google app, workforce pool and provider, and project role verified. Waiting for SCIM to copy the group to AWS before stage 2.                                                                                                                                                                                                                                                            |
| 2026-12-20 | **Stage 2 applied**: `BalericaBank-Operator` assigned to the group. Fixes: user given a first name, last name, and `mail` (SCIM and SAML need them). AWS sign-in **verified** through the access portal URL with MFA; the My Apps AWS tile still fails (section 6.2). Google Cloud console sign-in **verified** with MFA (Entra sign-in log: Success, multifactor). Project access on `class-6-5-tiqs` confirmed (console opens the project). The sign-in URL output now opens that project. |
| 2026-12-20 | **Revocation verified**: `user_in_group = false` applied (Entra removed the member at 05:38 UTC); AWS group membership 0 after SCIM. At 05:42 UTC, fresh sign-ins failed: Google Cloud blocked by Entra (AADSTS50105, not assigned), AWS refused at sign-in. Before revocation, AWS console sign-in as `BalericaBank-Operator` succeeded (CloudTrail `ConsoleLogin`, 05:32 UTC). Access not yet restored (`user_in_group` still `false`).                                                    |
| 2026-12-20 | **Access restored**: `user_in_group = true` applied; the user is back in `CrossCloud_EntraID_Users`. `terraform plan` shows no changes.                                                                                                                                                                                                                                                                                                                                                      |
| 2026-12-20 | **Five users added** (section 11): `terraform apply` asked for the five usernames; 11 added, 2 changed. The SCIM sync step ran at 06:20 UTC: all five users created in AWS and added to the group (AWS members 6, Entra members 6). MFA policy covers 6 users. `terraform plan` with the same names shows no changes. First sign-ins not yet tested.                                                                                                                                         |
| 2026-12-20 | **Five added users removed** (section 11.6) to stay within the single P2 license: the five names set to `""` in `terraform.tfvars`; 0 added, 2 changed, 11 destroyed (06:31 UTC). Entra group has 1 member again; MFA policy covers 1 user; the five are in Entra's Deleted users. Their AWS users remain until the next SCIM cycle disables them. `terraform plan` shows no changes.                                                                                                        |
| 2026-12-21 | **OpenVAS code added** (section 13): `openvas/`, Google Cloud only, own Terraform state, optional test target. Code review fixes applied. `terraform validate` and 6 offline plan tests pass; MCP server lint and 24 tests pass; gate 12 passes. **Not deployed**: needs a dedicated project with billing.                                                                                                                                                                                   |
| 2026-12-22 | **Main deployment destroyed** (02:11 UTC): `terraform destroy` removed every resource; the workforce pool and provider were soft-deleted (Google keeps them 30 days). The old Entra user went to Deleted users.                                                                                                                                                                                                                                                                              |
| 2026-12-22 | **Stage 1 rebuilt** (section 3): 9 of 11 created at 02:19 UTC with new Entra IDs (user, group, Google app, MFA policy); the pool failed with 409 "already exists". Fix: `gcloud iam workforce-pools undelete` for the pool and provider, then an apply with `import` blocks at 02:27 UTC: 2 imported, 1 added, 1 changed (provider pointed at the new Google app). `terraform plan` shows no changes.                                                                                        |
| 2026-12-22 | **Sections 4–8 redone**: six disabled AWS users from before the destroy were deleted (their emails blocked SCIM with a Conflict), then the test user was provisioned. Google sign-in first stopped at "Need admin approval"; Terraform now grants admin consent for `openid`, `profile`, `email`. Applies at 02:55, 03:08, 03:21 UTC; revocation confirmed (My Apps without tiles, evidence 18).                                                                                             |
| 2026-12-22 | **Torn down** (section 9 with 9.1) at 04:21 UTC: state empty; Entra user, group, Google app, MFA policy, and project role removed. Workforce pool and provider kept (`ACTIVE`) for the next rebuild (section 9.2).                                                                                                                                                                                                                                                                           |
| 2026-12-22 | **OpenVAS deployed** (section 13) in a new dedicated project: stage 1 (44 added), images built, stage 2 (1 added, 2 changed); Cloud Run service ready. A stale `$BILLING` and a second, empty project came up in 13.1 (troubleshooting rows added).                                                                                                                                                                                                                                          |
| 2026-12-22 | **First OpenVAS scan failed at boot**: `startup.sh` had CRLF line endings (exit status 127). Files converted to LF; `terraform test` checks it. Idle VM deleted; apply 05:32 (1 add, 4 change, 1 destroy); rescan at 05:33 reached "starting stack".                                                                                                                                                                                                                                         |
| 2026-12-22 | **Second OpenVAS scan failed at image pull** (05:35): Cloud NAT dropped connections (64 ports per VM). Dynamic ports applied 05:40; third scan pulled all images with no drops, heartbeat 05:47 (`loading_feeds`).                                                                                                                                                                                                                                                                           |
| 2026-12-22 | **Third OpenVAS scan failed after feed loading** (06:56): gvmd refused `10.60.0.10/32` ("Error in host specification"). Runner now sends a plain IP. Pending: rebuild images, apply, rescan.                                                                                                                                                                                                                                                                                                 |
| 2026-12-22 | **Images rebuilt** (07:13). **Fourth scan failed at image pull** (07:22, registry stall). Pull retries applied 07:27; fifth scan pulled in 9 min on attempt 1, heartbeat 07:40 (`loading_feeds`).                                                                                                                                                                                                                                                                                            |
| 2026-12-22 | **Fifth scan finished** (09:34, exit 0). Feeds ready 09:25 (199,103 tests); target created as `10.60.0.10` (the `/32` fix works); scan took 9 min; report uploaded (2 Low, 17 Log) and the VM deleted itself. Test target still running.                                                                                                                                                                                                                                                     |
| 2026-12-22 | **OpenVAS torn down** (about 18:05 UTC). First destroy hit an expired Google sign-in and left a stale lock after removing most resources; after a re-login and `force-unlock`, the second destroy removed the last 12 (bucket and API entries). State empty; no VMs, Cloud Run, VPC, registry, secrets, or buckets left in the project. APIs stay enabled (no cost). The duplicate project was deleted (restorable for 30 days); the deployed project remains for a redeploy.                |
| 2026-12-22 | **Local cleanup:** Python and lint caches and old gate reports deleted; `openvas/terraform/images.auto.tfvars` deleted and `images_pushed = false`, so a redeploy starts at stage 1; the 4 local OpenVAS images removed from Docker Desktop.                                                                                                                                                                                                                                                 |
| 2026-12-22 | **AI agent permissions written, not deployed yet** (sections 13.6 and 14): read-only Entra audit agent; MCP agents and tokens in Terraform; custom roles replace `roles/compute.instanceAdmin.v1`; gate 13. Plans: main 21 to add, OpenVAS 10 offline tests pass. Both `openvas-lab-*` projects are now pending deletion, the deployed one included: restore it (section 13.1) before a redeploy.                                                                                            |
| 2026-12-22 | **OpenVAS redeployed with the AI agents** (about 21:00 UTC) in the restored project. Two errors on the way: a new custom role was not visible yet (apply again), and the MCP server passed its 30-second startup limit (now 2 minutes). `terraform plan` shows no changes.                                                                                                                                                                                                                   |
| 2026-12-22 | **AI agent permission tests passed** (21:32 UTC, section 13.6): viewer refused, operator refused outside the allowed range, operator started and force-stopped a scan. The audit log shows `openvas-mcp` created and deleted the VM. Before that, `scan_status` and `start_scan` failed for every agent; fixed in `backends/gcp.py`. Entra agent (section 14) not deployed yet.                                                                                                              |
| 2026-12-22 | **OpenVAS torn down again** (about 22:00 UTC): bucket emptied, 52 destroyed, state empty. Both agents removed from Claude Code; local settings back to stage 1. The dedicated project is kept (no cost when empty) for a redeploy.                                                                                                                                                                                                                                                           |
| 2026-12-22 | **Main deployment rebuilt** (section 9.2, 21:53 UTC): 2 imported, 19 added, 1 changed, including the Entra AI audit agent; after the SCIM sync, stage 2 added the AWS assignment. Gate checker: 13 of 13 gates passed, gate 13 for the first time on a live agent.                                                                                                                                                                                                                           |
| 2026-12-22 | **OpenVAS redeployed** (22:25 UTC, stage 2 at about 22:29): 53 added, then 1 added and 2 changed; Cloud Run service ready. Scan `openvas-scan-20261222-223020-182a` started with `scanctl` at 22:30 and finished at 00:21 UTC on 2026-12-23 (exit code 0); report downloaded. **Torn down** by 00:42 UTC (section 13.7): state empty, and no VMs, disks, addresses, routers, buckets, Cloud Run services, image repositories, or secrets left. Project kept.                                 |
| 2026-12-23 | **Entra AI audit agent tested** (section 14.1; 00:46 to 00:54 UTC): the first run could not read the MFA policy, so `Policy.Read.All` replaced `Policy.Read.ConditionalAccess` (1 added, 1 changed, 1 destroyed). Second run: user and MFA policy read, change to the user refused, gate 13 passed 8 of 8.                                                                                                                                                                                   |
| 2026-12-23 | **Main deployment torn down** by 01:14 UTC (sections 9 and 9.1): 20 destroyed, state empty; user, group, MFA policy, Google app, AI agent, project role, and AWS assignment gone. Workforce pool and provider kept (`ACTIVE`). The group and the user were still listed in AWS, with no access, until the next SCIM cycle. Nothing from this project is deployed.                                                                                                                            |
| 2026-12-23 | **Main deployment rebuilt with the server login test** (section 15; `vm_login_test = true`, stage 1 only, `aws_group_synced = false`). The first sign-in link failed with a Google 403: it used `console.cloud.google.com` instead of `console.cloud.google`; fixed. At 20:03 UTC the test user opened a shell on `entra-login-test` through Entra as `entra_id_test_user`. Evidence 22 (shell) and 23 (MFA sign-in log).                                                                    |
| 2026-12-23 | **Server login test VM deleted** (section 15.3; `vm_login_test = false`) by 20:12 UTC: the VM, its disk, network, and roles are gone, and `terraform plan` shows no changes. Still deployed: stage 1 (user, group, MFA policy, Google app, workforce pool and provider, project role) and the Entra AI audit agent. None of it is billed by the hour. The AWS assignment is not deployed.                                                                                                    |
| 2026-12-23 | **Main deployment torn down again** (sections 9 and 9.1) at about 20:27 UTC: state empty; user, group, MFA policy, Google app, AI agent, and project role gone. Workforce pool and provider kept (`ACTIVE`). Nothing from this project that grants access or costs money is deployed.                                                                                                                                                                                                        |

Update this table after every apply or destroy.

---

## **1. Preflight (read-only)**

Nothing in this section changes any cloud.

### **1.0 Load the values (once per Git Bash window)**

If `terraform/terraform.tfvars` does not exist yet, create it first ([**section 2**](#2-configure)).

```bash
cd ~/Documents/TheoWAF/class7.5/GCP/Terraform/azure-labs/cross-cloud-iam-entra-id-user-deployment

tfvar() { sed -nE "s/^$1 *= *\"([^\"]*)\".*/\1/p" terraform/terraform.tfvars; }
TENANT_ID=$(tfvar tenant_id)
AWS_ACCOUNT_ID=$(tfvar aws_account_id)
GCP_ORG_ID=$(tfvar gcp_organization_id)

# Prints only the lengths, so no ID appears on screen or in a screenshot
echo "tenant ${#TENANT_ID}, AWS account ${#AWS_ACCOUNT_ID}, organization ${#GCP_ORG_ID}"
# expect: tenant 36, AWS account 12, organization not 0
```

### **1.1 Tools**

```bash
terraform version      # 1.10 or later
az version --query '"azure-cli"' -o tsv
gcloud version | head -1
aws --version
```

### **1.2 Microsoft Entra ID**

```bash
az login --tenant "$TENANT_ID"     # Azure CLI 2.61+ opens a Windows sign-in window, not the browser; see section 10.2
[ "$(az account show --query tenantId -o tsv)" = "$TENANT_ID" ] && echo "Azure tenant: OK"

# The user's domain must be verified
az rest --method get --url "https://graph.microsoft.com/v1.0/domains?\$select=id,isVerified" \
  --query "value[?id=='tiqs.net'].isVerified" -o tsv          # expect: true

# The user must not exist yet
az ad user list --upn entra-id-test-user@tiqs.net --query "length(@)" -o tsv   # expect: 0

# Conditional Access needs Entra ID P1 or P2
az rest --method get --url "https://graph.microsoft.com/v1.0/subscribedSkus" \
  --query "value[].[skuPartNumber,capabilityStatus]" -o tsv   # expect AAD_PREMIUM_P2 Enabled (or P1)

# The AWS gallery app from cross-cloud-iam-azure-to-aws-lab must exist
az ad sp list --display-name "AWS IAM Identity Center (successor to AWS Single Sign-On)" \
  --query "[].{name:displayName, assignmentRequired:appRoleAssignmentRequired}" -o table
```

### **1.3 Google Cloud**

Workforce pools belong to the organization, so Terraform must run as the organization admin.

```bash
gcloud auth login                                # choose the organization admin account in the browser
gcloud auth application-default login            # choose the same account again (this login is Terraform's)
GCP_ORG_ADMIN=$(gcloud config get-value account 2>/dev/null)

# The organization that owns the project
[ "$(gcloud projects describe class-6-5-tiqs --format='value(parent.id)')" = "$GCP_ORG_ID" ] && echo "Project organization: OK"

# The admin needs Workforce Identity Pool Admin on the organization
gcloud organizations get-iam-policy "$GCP_ORG_ID" \
  --flatten="bindings[].members" --filter="bindings.members:user:$GCP_ORG_ADMIN" \
  --format="value(bindings.role)" | grep -E "workforcePoolAdmin|roles/owner"   # expect a line

# Terraform's login must be the same account (prints the domain only)
curl -s "https://oauth2.googleapis.com/tokeninfo?access_token=$(gcloud auth application-default print-access-token)" \
  | grep -o '"email": *"[^"]*"' | sed 's/.*@//; s/"//'   # expect the organization's domain, not gmail.com

# APIs used by the workforce pool
gcloud services list --project class-6-5-tiqs --enabled \
  --filter="config.name:(iam.googleapis.com OR sts.googleapis.com OR iamcredentials.googleapis.com)" \
  --format="value(config.name)"                # expect all three
```

### **1.4 AWS**

```bash
[ "$(aws sts get-caller-identity --query Account --output text)" = "$AWS_ACCOUNT_ID" ] && echo "AWS account: OK"
INSTANCE_ARN=$(aws sso-admin list-instances --query "Instances[0].InstanceArn" --output text)
for ps in $(aws sso-admin list-permission-sets --instance-arn "$INSTANCE_ARN" --query "PermissionSets[]" --output text); do
  aws sso-admin describe-permission-set --instance-arn "$INSTANCE_ARN" --permission-set-arn "$ps" \
    --query "PermissionSet.Name" --output text
done                                                           # expect BalericaBank-Operator in the list
```

If the default credentials are not the lab account's admin, set `aws_profile` in `terraform.tfvars`.

### **1.5 Terraform**

```bash
cd terraform
terraform init
terraform fmt -check
terraform validate
terraform plan        # expect: Plan: 21 to add, 0 to change, 0 to destroy
```

---

## **2. Configure**

```bash
cd terraform
cp terraform.tfvars.example terraform.tfvars
```

Fill in `tenant_id`, `aws_account_id`, and `gcp_organization_id`. Leave the switches as they are:

| **Setting**        | **Value now** | **Changes in**                        |
|--------------------|---------------|---------------------------------------|
| `aws_group_synced` | `false`       | Section 5 (set to `true`)             |
| `user_in_group`    | `true`        | Section 7 (set to `false`, then back) |

Confirm Git ignores the file:

```bash
git check-ignore -v terraform/terraform.tfvars    # must print a .gitignore rule
```

---

## **3. Stage 1: user, MFA, Google Cloud, AWS app assignment**

```bash
cd terraform
terraform plan        # review: 21 to add (9 of them are the AI audit agent, section 14)
terraform apply
```

**Creates:** the generated password, the Entra user and group, the Google Cloud Entra app with its service principal and group assignment, the Conditional Access policy, the group's assignment to the AWS app, the workforce pool and provider, and the project role.

### **3.1 Verify Entra**

```bash
GROUP_ID=$(terraform output -raw group_object_id)

az ad user show --id entra-id-test-user@tiqs.net \
  --query "{upn:userPrincipalName, enabled:accountEnabled}" -o table

az ad group member list --group "$GROUP_ID" --query "[].userPrincipalName" -o tsv
# expect: entra-id-test-user@tiqs.net

az rest --method get --url "https://graph.microsoft.com/v1.0/groups/$GROUP_ID/appRoleAssignments" \
  --query "value[].resourceDisplayName" -o tsv
# expect both apps: AWS IAM Identity Center (successor to AWS Single Sign-On) and Google Cloud Workforce Identity Federation

az rest --method get --url "https://graph.microsoft.com/v1.0/identity/conditionalAccess/policies" \
  --query "value[?displayName=='Require MFA for cross-cloud users'].state" -o tsv
# expect: enabled
```

### **3.2 Verify Google Cloud**

```bash
gcloud iam workforce-pools describe entra-cross-cloud-pool --location=global \
  --format="value(name,state)"                                   # expect state ACTIVE

gcloud iam workforce-pools providers describe entra-oidc \
  --workforce-pool=entra-cross-cloud-pool --location=global \
  --format="value(state,oidc.issuerUri,oidc.webSsoConfig.responseType)"
# expect: ACTIVE  https://login.microsoftonline.com/<TENANT_ID>/v2.0  ID_TOKEN

gcloud projects get-iam-policy class-6-5-tiqs \
  --flatten="bindings[].members" --filter="bindings.members:workforcePools/entra-cross-cloud-pool" \
  --format="table(bindings.role,bindings.members)"
# expect: roles/editor  principalSet://iam.googleapis.com/locations/global/workforcePools/entra-cross-cloud-pool/group/<GROUP_ID>
```

---

## **4. SCIM sync to AWS**

Assigning the group to the AWS app put it in SCIM scope. The provisioning service copies the group and the user to AWS on its next cycle, which can take up to 40 minutes.

**To sync now (Entra admin center):**

1. **Enterprise applications** > **AWS IAM Identity Center (successor to AWS Single Sign-On)** > **Provisioning** > **Provision on demand**.
2. Search for and select the group **CrossCloud_EntraID_Users**, select the member, then **Provision**.
3. Expect **Success** for the group and the user.

**Confirm in AWS:**

```bash
STORE_ID=$(aws sso-admin list-instances --query "Instances[0].IdentityStoreId" --output text)

aws identitystore get-group-id --identity-store-id "$STORE_ID" \
  --alternate-identifier '{"UniqueAttribute":{"AttributePath":"DisplayName","AttributeValue":"CrossCloud_EntraID_Users"}}'

aws identitystore get-user-id --identity-store-id "$STORE_ID" \
  --alternate-identifier '{"UniqueAttribute":{"AttributePath":"userName","AttributeValue":"entra-id-test-user@tiqs.net"}}'
```

Both must return an ID before stage 2.

---

## **5. Stage 2: AWS permission set**

Set `aws_group_synced = true` in `terraform.tfvars`, then:

```bash
cd terraform
terraform plan        # expect: 1 to add (aws_ssoadmin_account_assignment.cross_cloud[0])
terraform apply
terraform output aws_access
```

**Verify:**

```bash
terraform state show 'aws_ssoadmin_account_assignment.cross_cloud[0]' | grep -E 'principal_type|target_type'
# expect: principal_type = "GROUP", target_type = "AWS_ACCOUNT"
```

---

## **6. First sign-in and access tests**

Use a **private browser window** for every test, so no other account's session is reused.

### **6.1 Password and MFA**

```bash
terraform output -raw initial_password     # read it once; do not copy it into any file
```

1. Open **<https://myapps.microsoft.com>** and sign in as `entra-id-test-user@tiqs.net` with the first password.
2. Entra asks for a new password. Set one that is not stored anywhere in the project.
3. Entra asks the user to register MFA (for example Microsoft Authenticator). Complete it.
4. My Apps shows two tiles: **AWS IAM Identity Center** and **Google Cloud Workforce Identity Federation**.

**Expected result:** sign-in succeeds only after the MFA prompt.

### **6.2 AWS**

1. In the same private window, open the AWS access portal: `terraform output -raw aws_access_portal_url`. AWS sends the user to Entra and back, without another password.

   Start from this URL, not the **AWS IAM Identity Center** tile in My Apps. The URL starts an SP-initiated sign-in: AWS asks Entra for an email-format Name ID and gets the UPN. The tile starts an IdP-initiated sign-in, which the shared AWS app answers with a persistent Name ID, and AWS shows "Something doesn't compute" (see [**section 10.2**](#102-known-problems)). Verified 2026-12-20: the URL works, the tile does not.
2. Expand the lab account and select **BalericaBank-Operator** > **Management console**.
3. In **EC2 > Instances** (us-east-1), the list loads. The permission set allows Describe everywhere and Start, Stop, and Reboot only on instances tagged `Project=BalericaBank` and `Environment=SEIR`.

Optional CLI test:

```bash
aws configure sso --profile entra-cross-cloud     # start URL: the AWS access portal URL; role: BalericaBank-Operator
aws sso login --profile entra-cross-cloud
aws ec2 describe-instances --profile entra-cross-cloud --region us-east-1 \
  --query "Reservations[].Instances[].InstanceId" --output text
aws sso logout --profile entra-cross-cloud
```

### **6.3 Google Cloud**

```bash
terraform output -raw gcp_console_sign_in_url
```

1. Open the URL in the same private window. Google redirects to Entra; the existing Entra session and MFA are reused.
2. The Google Cloud console opens as the federated user.
3. Select project **class-6-5-tiqs**. Pages such as **Compute Engine > VM instances** load, and the user can create and edit resources (`roles/editor`) but cannot change IAM.

**Expected result:** one Entra sign-in with MFA opens both clouds.

### **6.4 Sign-in logs**

**Entra admin center > Users > Entra ID Test User > Sign-in logs.** Each sign-in to the two apps shows **Conditional Access: Success** and **Authentication requirement: Multifactor authentication**.

---

## **7. Revocation test**

Terraform manages the group membership, so revoke through Terraform. A change made in the portal would be undone by the next apply.

1. Set `user_in_group = false` in `terraform.tfvars`.
2. Apply:

   ```bash
   cd terraform
   terraform plan        # expect: 1 to change (azuread_group.cross_cloud members)
   terraform apply
   ```

3. **AWS:** run **Provision on demand** for the group again, or wait for the next SCIM cycle. Then confirm the user is no longer a member:

   ```bash
   GROUP_AWS=$(aws identitystore get-group-id --identity-store-id "$STORE_ID" \
     --alternate-identifier '{"UniqueAttribute":{"AttributePath":"DisplayName","AttributeValue":"CrossCloud_EntraID_Users"}}' \
     --query GroupId --output text)
   aws identitystore list-group-memberships --identity-store-id "$STORE_ID" --group-id "$GROUP_AWS" \
     --query "length(GroupMemberships)"     # expect: 0
   ```

4. **Fresh-session test.** Close every browser window, open a new private window, and sign in again:
   - My Apps shows neither tile.
   - The Google sign-in URL fails: the user is no longer assigned to the Google app.
   - The AWS access portal shows no accounts.

5. **Restore:** set `user_in_group = true` and apply again.

**Sessions opened before revocation keep working until they expire:** up to one hour in AWS (`BalericaBank-Operator` session duration) and in Google Cloud (pool session duration 3600 seconds). Use fresh sessions for revocation evidence. For an urgent removal, also revoke the user's sessions in Entra (**Users > Entra ID Test User > Revoke sessions**).

---

## **8. Evidence and masking**

Capture screenshots of sections 3 to 7. Before saving or publishing any capture, cover:

| **Value**                                    | **Placeholder in text**                |
|----------------------------------------------|----------------------------------------|
| Entra tenant ID (also in sign-in URLs)       | `<TENANT_ID>`                          |
| AWS account ID, and role IDs starting `AROA` | `############`                         |
| Google Cloud organization ID                 | `<GCP_ORGANIZATION_ID>`                |
| Organization admin and Azure admin accounts  | `<GCP_ORG_ADMIN>`, `<AZURE_ADMIN_UPN>` |
| Personal emails, Windows username, PC name   | `<PERSONAL_EMAIL>`, `<user>`           |
| Profile photos and the bookmarks bar         | Solid box                              |

Never capture the password, MFA codes or QR codes, session tokens, or cookies. Lab names stay visible: the test user, the group, the pool and provider IDs, the app names, and `class-6-5-tiqs`.

---

## **9. Teardown**

```bash
cd terraform
terraform plan -destroy
terraform destroy
```

**What happens:**

- The account assignment, app assignments, Conditional Access policy, Google app, project role, provider, and pool are removed.
- The Entra user goes to **Deleted users** for 30 days and can be restored there.
- Google Cloud keeps the deleted workforce pool for 30 days, and the ID `entra-cross-cloud-pool` cannot be reused during that time. Section 9.2 brings it back; section 9.1 keeps it out of the teardown.
- Once the group leaves the AWS app, the next SCIM cycle deletes the group in AWS but only **disables** the user. The disabled user keeps its email, which blocks a rebuilt user with the same email (section 9.2, step 4).

**Check afterwards:**

```bash
az ad user list --upn entra-id-test-user@tiqs.net --query "length(@)" -o tsv          # expect: 0
gcloud iam workforce-pools describe entra-cross-cloud-pool --location=global --format="value(state)"   # expect: DELETED (ACTIVE if you used 9.1)
gcloud projects get-iam-policy class-6-5-tiqs --flatten="bindings[].members" \
  --filter="bindings.members:workforcePools/entra-cross-cloud-pool" --format="value(bindings.role)"   # expect: nothing
```

Except the optional VM in section 15, none of these resources is billed by the hour, so leaving the project deployed has no running cost. Remove it when testing is finished so that the test user and its access do not linger.

### **9.1 Keep the workforce pool through a teardown (optional, before `terraform destroy`)**

Terraform forgets the pool and provider, so `terraform destroy` leaves them in place. They cost nothing and grant nothing on their own: the project role is destroyed, and the provider trusts only the Google app, which is deleted too. The next rebuild imports them (section 9.2) with no undelete and no 30-day limit.

```bash
cd "$(git rev-parse --show-toplevel)/terraform"
terraform state rm google_iam_workforce_pool_provider.entra google_iam_workforce_pool.entra
terraform plan -destroy        # expect: no google_iam_workforce_pool or provider in the list
terraform destroy
```

To remove them later as well: `gcloud iam workforce-pools delete entra-cross-cloud-pool --location=global` (Google keeps it for 30 days).

### **9.2 Rebuild after a teardown**

**Step 1. Check the pool.**

```bash
cd "$(git rev-parse --show-toplevel)/terraform"
gcloud iam workforce-pools describe entra-cross-cloud-pool --location=global --format="value(state,expireTime)"
```

| **Result**                       | **Meaning**                                                | **Do**         |
|----------------------------------|------------------------------------------------------------|----------------|
| `DELETED  <date>`                | Destroyed less than 30 days ago; restorable until `<date>` | Steps 2 and 3  |
| `ACTIVE`                         | Kept by section 9.1, or already restored                   | Step 3         |
| `NOT_FOUND` or a not found error | Purged after 30 days; the ID is free again                 | Skip to step 4 |

**Step 2. Restore a deleted pool and provider.**

```bash
gcloud iam workforce-pools undelete entra-cross-cloud-pool --location=global
gcloud iam workforce-pools providers describe entra-oidc --workforce-pool=entra-cross-cloud-pool --location=global --format="value(state)"
# if that prints DELETED:
gcloud iam workforce-pools providers undelete entra-oidc --workforce-pool=entra-cross-cloud-pool --location=global
```

**Step 3. Let the next apply adopt them.** This writes a temporary file of `import` blocks; step 5 deletes it.

```bash
cd "$(git rev-parse --show-toplevel)/terraform"
cat > import-workforce.tf <<'EOF'
# Temporary: adopt the existing workforce pool and provider. Delete after the apply.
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

**Step 4. Clear disabled AWS users that would block the new user.** SCIM disabled the old user at teardown and renamed it to `<32 hex characters>entra-id-test-user@tiqs.net`, but it still holds the email. List first, then delete:

```bash
STORE_ID=$(aws sso-admin list-instances --query "Instances[0].IdentityStoreId" --output text)
for name in entra-id-test-user; do    # add the added users' names if you rebuild them too
  aws identitystore list-users --identity-store-id "$STORE_ID" \
    --query "Users[?ends_with(UserName, '${name}@tiqs.net') && UserName != '${name}@tiqs.net'].UserName" --output text
done
# expect: one line per old user, or nothing

for name in entra-id-test-user; do
  id=$(aws identitystore list-users --identity-store-id "$STORE_ID" \
    --query "Users[?ends_with(UserName, '${name}@tiqs.net') && UserName != '${name}@tiqs.net'].UserId | [0]" --output text)
  [ -n "$id" ] && [ "$id" != "None" ] && aws identitystore delete-user --identity-store-id "$STORE_ID" --user-id "$id" && echo "deleted old $name"
done
```

**Step 5. Stage 1.** In `terraform.tfvars`, set `aws_group_synced = false` and `user_in_group = true`.

```bash
cd "$(git rev-parse --show-toplevel)/terraform"
terraform apply
# expect with steps 2-3: 2 to import, 19 to add, 1 to change (the provider points at the new Google app)
# expect after a purge:  21 to add
rm -f import-workforce.tf
terraform plan                 # expect: No changes
```

The new Google app gets admin consent for `openid`, `profile`, and `email` from Terraform (`5-entra-gcp-app.tf`), so users do not see "Need admin approval".

**Step 6. SCIM and stage 2.** Section 4 (Provision on demand for the group with the test user selected, then check the user exists in AWS), then section 5 (`aws_group_synced = true`, apply: 1 to add).

**Step 7. First sign-in.** The user is new: give them the new first password (`terraform output -raw initial_password`); they set a password and register MFA again (section 6).

---

## **10. Troubleshooting**

### **10.1 Layers**

Work through the layers in order: **Entra sign-in and MFA** > **app assignment** > **token claims** > **cloud trust (SAML or workforce provider)** > **cloud permissions**. Fix the first layer that fails.

### **10.2 Known problems**

| **Symptom**                                                                              | **Layer**           | **Cause**                                                                                                                                                                                                                                                                                                                             | **Fix**                                                                                                                                                                                                                                                                                                                     |
|------------------------------------------------------------------------------------------|---------------------|---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|-----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| **`aws_ssoadmin_account_assignment`: group not found**                                   | SCIM                | The group is not in AWS yet                                                                                                                                                                                                                                                                                                           | Section 4: Provision on demand, then apply again                                                                                                                                                                                                                                                                            |
| **Google: "not authorized" or 403 after sign-in**                                        | Token claims or IAM | No `groups` claim in the token, or the role is not bound                                                                                                                                                                                                                                                                              | Check the group is assigned to the Google app; use **Debug IdP token** on the provider in the console                                                                                                                                                                                                                       |
| **Google: AADSTS50105 "not assigned to a role for the application"**                     | App assignment      | The user is not in the group (or revoked)                                                                                                                                                                                                                                                                                             | Check `user_in_group = true` and the group's members                                                                                                                                                                                                                                                                        |
| **Google: AADSTS50011 redirect URI mismatch**                                            | Entra app           | Pool or provider ID changed after the app was created                                                                                                                                                                                                                                                                                 | Apply again so the app's redirect URI matches                                                                                                                                                                                                                                                                               |
| **Workforce pool: permission denied**                                                    | Google IAM          | Application Default Credentials are not the organization admin                                                                                                                                                                                                                                                                        | `gcloud auth application-default login` as `<GCP_ORG_ADMIN>`                                                                                                                                                                                                                                                                |
| **Workforce pool: ID already exists**                                                    | Google              | A deleted pool keeps its ID for 30 days                                                                                                                                                                                                                                                                                               | Undelete the pool and provider (`gcloud iam workforce-pools undelete` and `providers undelete`), then import them with `import` blocks and apply; or set a new `workforce_pool_id`                                                                                                                                          |
| **Plan: "allowed_account_ids" error**                                                    | AWS credentials     | The AWS login is for another account                                                                                                                                                                                                                                                                                                  | Set `aws_profile` or sign in to the lab account                                                                                                                                                                                                                                                                             |
| **Sign-in blocked by another policy**                                                    | Conditional Access  | A tenant-wide policy applies                                                                                                                                                                                                                                                                                                          | Sign-in logs > the failed sign-in > **Conditional Access** tab                                                                                                                                                                                                                                                              |
| **SCIM: user `Failure`, "The attribute name is required"**                               | SCIM provisioning   | AWS IAM Identity Center needs a first and last name, and the user had neither                                                                                                                                                                                                                                                         | Terraform sets `user_given_name` and `user_surname`; apply, then provision the user on demand again                                                                                                                                                                                                                         |
| **AWS: "Something doesn't compute. We couldn't verify your sign-in credentials."**       | SAML (AWS app)      | CloudTrail `signin.amazonaws.com` `ExternalIdPDirectoryLogin`: "Response contains invalid name id policy format". Sign-in started from the My Apps tile (IdP-initiated); the decoded SAML response had a `persistent` Name ID and Entra's default claims, not the app's custom claims (Graph returns 404 for the app's claims policy) | Start from the AWS access portal URL (`terraform output -raw aws_access_portal_url`) instead. To fix the tile too (changes the AWS lab's shared app): re-save the **Unique User Identifier (Name ID)** claim with format **Email address**, or set **Sign on URL** in **Basic SAML Configuration** to the access portal URL |
| **Google sign-in: "Need admin approval" for Google Cloud Workforce Identity Federation** | Google app consent  | The app had no admin consent, and the tenant's user consent setting does not let users consent to it                                                                                                                                                                                                                                  | Terraform now grants admin consent for `openid`, `profile`, and `email` (`5-entra-gcp-app.tf`); apply, then sign in again in a new private window                                                                                                                                                                           |
| **SCIM: user `Failure`, Conflict "Duplicate unique attribute value for emails.value"**   | SCIM provisioning   | A disabled AWS user from before a teardown still holds the email                                                                                                                                                                                                                                                                      | Section 9.2 step 4: delete the old user in AWS, then Provision on demand again                                                                                                                                                                                                                                              |
| **`az login`: no browser opens**                                                         | Azure CLI sign-in   | Azure CLI 2.61+ uses a Windows sign-in window, which can open behind other windows                                                                                                                                                                                                                                                    | Alt + Tab to find it; or `az login --tenant "$TENANT_ID" --use-device-code`; or `az config set core.enable_broker_on_windows=false` to use the browser                                                                                                                                                                      |
| **`bash: <NAME>: No such file or directory`**                                            | Shell               | A placeholder in angle brackets was run as a command; bash reads `<` as "read from a file"                                                                                                                                                                                                                                            | Run section 1.0, then copy the block unchanged                                                                                                                                                                                                                                                                              |
| **`gcloud auth login`: "You attempted to log in as account [...]"**                      | Google sign-in      | Something other than an account (for example an ID) was given after `login`                                                                                                                                                                                                                                                           | Run `gcloud auth login` with nothing after it, and choose the account in the browser                                                                                                                                                                                                                                        |

### **10.3 Commands**

```bash
terraform state list                                   # what Terraform manages
terraform output                                        # sign-in URLs and status (the password stays hidden)
az ad user show --id entra-id-test-user@tiqs.net --query accountEnabled
gcloud iam workforce-pools providers describe entra-oidc --workforce-pool=entra-cross-cloud-pool --location=global
aws sso-admin list-instances
```

---

## **11. Add five users**

Five more users get the same access as the first one: AWS with `BalericaBank-Operator` and Google Cloud with the project role, both behind MFA. The code is in `terraform/10-additional-users.tf`. Access still comes from the group, so neither cloud changes: SCIM copies the users to AWS, and Google Cloud reads the group from the sign-in token.

### **11.1 Before you apply**

- **Usernames** are `first.last` (for example `jane.doe`): letters and hyphens, one dot. An empty value (press Enter) means no user, so you can add fewer than five. Terraform adds `@tiqs.net` and takes the first and last names from the username, because AWS SCIM needs both.
- **Licensing:** Conditional Access needs an Entra ID P1 or P2 license for each user it covers. The tenant has one P2 license, already used. MFA is still enforced without the extra licenses, but Microsoft's terms require them.
- **Run it in Git Bash**, signed in as in section 1.0. After apply, Terraform runs `bash` and `az rest` to start the SCIM sync. In PowerShell, `bash` can open WSL instead, which has no Azure CLI login.

### **11.2 Apply**

```bash
cd terraform
terraform apply
```

Terraform asks for five values, one at a time:

```text
var.new_user_1
  Added user 1: username as first.last (for example jane.doe). ...
  Enter a value: jane.doe
```

- **Expect:** `Plan: 11 to add, 2 to change, 0 to destroy`. That is 5 passwords, 5 users, and the SCIM sync to add; the group members and the MFA policy to change.
- **The member lists show the first user's ID with a `-` and then `(known after apply)`.** That is normal: the new list can't be known until the users exist, and it still contains the first user.
- **At the end, expect:** `SCIM: provision on demand requested for the group and 5 added users.`

**Every later `plan`, `apply`, and `destroy` asks for the five names again.** Type the same names: a different name replaces that user, with a new password. To stop the prompts, put the five names in `terraform.tfvars` (`new_user_1 = "jane.doe"`, and so on).

### **11.3 Verify**

**Entra:**

```bash
terraform output new_user_upns
az ad group member list --group CrossCloud_EntraID_Users --query "length(@)"     # expect: 6
```

**SCIM:** in the Entra admin center, go to **Enterprise applications** > **AWS IAM Identity Center (successor to AWS Single Sign-On)** > **Provisioning logs**. Expect **Success** for the group and the five users. If a user shows **Failure**, see section 10.2.

**AWS:**

```bash
STORE_ID=$(aws sso-admin list-instances --query "Instances[0].IdentityStoreId" --output text)
for upn in $(terraform output -json new_user_upns | jq -r '.[]'); do
  printf '%s: ' "$upn"
  aws identitystore get-user-id --identity-store-id "$STORE_ID" \
    --alternate-identifier "{\"UniqueAttribute\":{\"AttributePath\":\"userName\",\"AttributeValue\":\"$upn\"}}" \
    --query UserId --output text >/dev/null && echo in AWS
done
GROUP_AWS=$(aws identitystore get-group-id --identity-store-id "$STORE_ID" \
  --alternate-identifier '{"UniqueAttribute":{"AttributePath":"DisplayName","AttributeValue":"CrossCloud_EntraID_Users"}}' \
  --query GroupId --output text)
aws identitystore list-group-memberships --identity-store-id "$STORE_ID" --group-id "$GROUP_AWS" \
  --query "length(GroupMemberships)"     # expect: 6
```

If the count is lower, the group request may have finished before the users existed in AWS. Run **Provision on demand** for the group in the portal (up to five members at a time), or wait for the next SCIM cycle (up to 40 minutes).

### **11.4 First sign-in**

Give each user their sign-in name and first password, privately and one at a time:

```bash
terraform output -json new_user_initial_passwords | jq -r '."jane.doe"'
```

Each user follows section 6: sign in at **<https://myapps.microsoft.com>** in a private window, set a new password, and register MFA. Then AWS through the `aws_access_portal_url` output, and Google Cloud through the `gcp_console_sign_in_url` output.

### **11.5 Revoke an added user**

Add their username to `revoked_new_users` in `terraform.tfvars` and apply:

```hcl
revoked_new_users = ["jane.doe"]
```

Terraform removes them from the group, so Entra blocks Google Cloud at once. AWS disables them on the next SCIM cycle; run **Provision on demand** for that user to do it now. The user stays in Entra. Remove the name from the list and apply again to restore access.

### **11.6 Remove the added users (keep the rest)**

Use this to go back to the single licensed user. Add these lines to `terraform.tfvars`, which also stops the prompts:

```hcl
new_user_1 = ""
new_user_2 = ""
new_user_3 = ""
new_user_4 = ""
new_user_5 = ""
```

```bash
terraform plan     # expect: 0 to add, 2 to change, 11 to destroy; the first user stays in the group and the MFA policy
terraform apply
```

- **Entra:** the users go to **Deleted users** for 30 days, then Entra deletes them permanently. They no longer count toward the Conditional Access policy.
- **AWS:** SCIM can't provision on demand for users deleted in Entra, so their AWS users stay until the next SCIM cycle (up to 40 minutes), which disables them. They can't sign in in the meantime, because the Entra sign-in no longer exists. Don't delete them in AWS by hand: SCIM manages them.
- **To add users again:** delete the five lines and apply; Terraform asks for the names.

### **11.7 Teardown**

`terraform destroy` (section 9) asks for the five names unless they are set in `terraform.tfvars`, and deletes any added users along with everything else.

---

## **12. Gate checks**

`python/gate_checker.py` checks each part of the project and reports **PASS**, **FAIL**, **ERROR**, or **MANUAL** for every check. It only reads: it changes nothing, runs `terraform plan` with `-lock=false`, never reads the password outputs, and masks the tenant, account, and organization IDs in its output and report. It needs Python 3.9 or later and no extra packages. Sign in first (section 1.0).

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

### **12.1 Run it**

```bash
python python/gate_checker.py                      # all gates (about 3 minutes; terraform plan is most of it)
python python/gate_checker.py --gates 3-5          # some gates
python python/gate_checker.py --skip-plan          # everything except terraform plan
python python/gate_checker.py --expect-revoked     # during the revocation test (section 7)
python python/gate_checker.py --gates 11 --removed-users john.smith,kevin.williams
python python/gate_checker.py --color always       # if the terminal shows no colors
```

When the gates finish, the checker writes two reports to `reports/`. Git ignores both, and the next run overwrites them:

| **File**           | **Contents**                                                                     |
|--------------------|----------------------------------------------------------------------------------|
| `gate_report.json` | Every check with its status and detail, per-gate counts, and totals, for scripts |
| `gate_report.txt`  | The run as printed: header, every check by gate, and the FINAL SCOREBOARD        |

IDs are masked in both, but the files still describe the lab, so review them before sharing. `--report <path>.json` changes the location; the `.txt` goes next to it with the same name. The exit code is 0 when there is no FAIL or ERROR, and 2 otherwise.

The formatted PDF of the 2026-12-23 run (13 of 13 gates, 77 checks) is kept in Git: [**gate report**](../reports/gate_report.pdf). It was made from that run's JSON and text, not by the checker, and has them attached.

### **12.2 Reading the results**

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
- **MANUAL:** the checker can't decide from reading alone, for example no sign-in in the last 7 days (gate 10) or users deleted in Entra that SCIM has not removed from AWS yet (gate 09). Do the step it names and rerun.

**When to run which gates:**

| **After**                     | **Gates**                          |
|-------------------------------|------------------------------------|
| Preflight (section 1)         | 01                                 |
| Stage 1 (section 3)           | 01–07, 12, 13                      |
| SCIM sync and stage 2 (4–5)   | 08, 09                             |
| First sign-in (section 6)     | 10                                 |
| Revocation (section 7)        | 04, 09, 10 with `--expect-revoked` |
| Adding or removing users (11) | 04, 05, 09, 11                     |
| Before a commit               | 12                                 |
| OpenVAS changes (section 13)  | 12                                 |

### **12.3 Offline tests**

```bash
python -m unittest discover -s python/tests -v     # 52 tests of the checker's logic; no cloud calls
```

### **12.4 First run (2026-12-20)**

73 PASS, 0 FAIL, 0 ERROR, 1 MANUAL. The MANUAL: the five removed users are still listed in the AWS group under renamed usernames until Entra deletes them permanently.

---

## **13. OpenVAS on Google Cloud**

Greenbone Community Edition (OpenVAS) as an on-demand vulnerability scanner, from the class's `openvas-ecs-Multi` project without its AWS parts or GitHub pipeline. How it works, the file list, and cost: [**openvas/README.md**](../openvas/README.md).

It is a separate Terraform root (`openvas/terraform`) with its own state, `gs://class-7-5-assignments/cross-cloud-iam-entra-id-user-deployment-openvas`. Applying or destroying it cannot change sections 1–12. Only gate 12 looks at it: it scans the files.

**Rules:**

- **Dedicated project.** The MCP server and scheduler can create VMs in it (only VMs named `openvas-scan-*`). Never use `class-6-5-tiqs` or the paused GCP lab's project.
- **Authorized targets only.** The lab target is the test VM at `10.60.0.10`. The MCP server refuses anything outside `allowed_target_cidrs` (defaults to `scan_targets`).
- **Reports stay out of Git and the chat.** They describe real vulnerabilities. `scanctl fetch` saves them to the Desktop.
- **Evidence:** `scanctl` records your Windows username in the scan's `requested-by` label and the report's `REQUESTED_BY`. Mask it, along with the project number and bearer tokens.

### **13.1 Before you start**

Sign in as the organization admin (`<GCP_ORG_ADMIN>`), the same account as section 1.3. Both logins must be that account: it creates the project and links billing.

```bash
gcloud auth login                           # choose the account in the browser
gcloud auth application-default login       # Terraform uses these credentials
docker info --format '{{.ServerVersion}}'   # expect: a version number (Docker Desktop is running)
command -v jq openssl                       # expect: two paths (scanctl needs both)
```

**Create the dedicated project** next to `class-6-5-tiqs` (same parent, same billing account). The IDs stay in variables and are not printed.

```bash
read -r PARENT_TYPE PARENT_ID <<<"$(gcloud projects describe class-6-5-tiqs --format='value(parent.type,parent.id)')"
BILLING=$(gcloud billing projects describe class-6-5-tiqs --format='value(billingAccountName)')
echo "$BILLING"                                    # expect: billingAccounts/... the same account as Billing > Account management for class-6-5-tiqs
OV_PROJECT="openvas-lab-$(openssl rand -hex 3)"   # project IDs are global, so add a random part
echo "$OV_PROJECT"                                 # expect: openvas-lab-xxxxxx

gcloud projects create "$OV_PROJECT" --name="OpenVAS lab" --"$PARENT_TYPE"="$PARENT_ID"
gcloud billing projects link "$OV_PROJECT" --billing-account="${BILLING#billingAccounts/}" --format="value(billingEnabled)"   # expect: True
gcloud services enable serviceusage.googleapis.com cloudresourcemanager.googleapis.com --project "$OV_PROJECT"
```

Terraform charges its API calls to this project (`billing_project` in `versions.tf`), which is why Service Usage is enabled here first. To use an existing empty project instead, skip the three create lines and set `OV_PROJECT` to its ID.

**Or restore the project you deleted.** A deleted project can be restored for 30 days. This brings back the one in `terraform.tfvars`, so skip the create lines above and the settings below:

```bash
cd "$(git rev-parse --show-toplevel)/openvas/terraform"
OV_PROJECT=$(sed -n 's/^project_id *= *"\(.*\)"/\1/p' terraform.tfvars)
gcloud projects undelete "$OV_PROJECT"
BILLING=$(gcloud billing projects describe class-6-5-tiqs --format='value(billingAccountName)')
gcloud billing projects link "$OV_PROJECT" --billing-account="${BILLING#billingAccounts/}" --format="value(billingEnabled)"   # expect: True
gcloud services enable serviceusage.googleapis.com cloudresourcemanager.googleapis.com --project "$OV_PROJECT"
```

**Settings:**

```bash
cd "$(git rev-parse --show-toplevel)/openvas/terraform"
cp terraform.tfvars.example terraform.tfvars
sed -i "s/^project_id *= *\".*\"/project_id = \"$OV_PROJECT\"/" terraform.tfvars
grep '^project_id' terraform.tfvars                # expect: project_id = "openvas-lab-xxxxxx"
```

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
terraform plan        # expect: no google_cloud_run_v2_service (images_pushed = false)
terraform apply
```

Verify:

```bash
cd "$(git rev-parse --show-toplevel)/openvas/terraform"
OV_PROJECT=$(sed -n 's/^project_id *= *"\(.*\)"/\1/p' terraform.tfvars)
terraform output image_base
terraform output test_target_ip       # expect: "10.60.0.10"
gcloud compute instances list --project "$OV_PROJECT" \
  --format="table(name,status,networkInterfaces[0].networkIP,networkInterfaces[0].accessConfigs[0].natIP)"
# expect: openvas-test-target  RUNNING  10.60.0.10  (no external IP)
gcloud compute firewall-rules list --project "$OV_PROJECT" --format="table(name,sourceServiceAccounts.list(),targetServiceAccounts.list())"
# expect: openvas-scan-to-test-target, from the openvas-scan-vm account to the openvas-test-target account
```

### **13.3 Build the images and stage 2: MCP server**

```bash
cd "$(git rev-parse --show-toplevel)/openvas/terraform"
../build-images.sh
# expect: Wrote .../images.auto.tfvars (tag YYYYMMDD-HHMMSS). Set images_pushed = true and run terraform apply.

sed -i 's/^images_pushed *= *false/images_pushed = true/' terraform.tfvars
terraform plan        # expect: google_cloud_run_v2_service.mcp[0] will be created
terraform apply

gcloud run services list --project "$OV_PROJECT" --format="value(metadata.name,status.conditions[0].status)"   # expect: openvas-mcp  True
```

`True` means the service's startup probe got `200` from `/healthz` inside the container. Don't test `/healthz` with `curl` from outside: Cloud Run reserves some paths that end in `z`, so Google's front end answers `404` before the request reaches the app.

### **13.4 First scan of the test target**

```bash
cd "$(git rev-parse --show-toplevel)/openvas/terraform"
OV_PROJECT=$(sed -n 's/^project_id *= *"\(.*\)"/\1/p' terraform.tfvars)
../scanctl run 10.60.0.10/32
# expect: started openvas-scan-YYYYMMDD-HHMMSS-xxxx: expect ~5 min boot, then 1-3 h of feed loading before scanning.

SCAN_ID=$(gcloud compute instances list --project "$OV_PROJECT" --filter="labels.openvas-scan=true" \
  --sort-by=~creationTimestamp --limit=1 --format="value(name)")
../scanctl status "$SCAN_ID"     # phase, progress, last log lines (from the runner's heartbeat)
../scanctl serial "$SCAN_ID"     # boot output: Docker install, image pulls
../scanctl logs "$SCAN_ID"       # runner logs from Cloud Logging
```

When the runner finishes, the VM deletes itself. `../scanctl status` then lists no scan VMs.

To stop early: `../scanctl stop "$SCAN_ID"` uploads a partial report within a minute. `--force` deletes the VM with no report.

### **13.5 Reports**

```bash
cd "$(git rev-parse --show-toplevel)/openvas/terraform"
../scanctl reports                         # run IDs, newest first, for example 20261221T153000Z
RUN_ID=$(../scanctl reports | head -1)
../scanctl fetch "$RUN_ID"                 # to ~/Desktop/OpenVAS-Reports/<RUN_ID>/: report.xml, .csv, .txt, summary.json
```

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
../scanctl mcp-agents                          # expect: claude-code-operator  operator, claude-code-viewer  viewer
../scanctl mcp-connect claude-code-viewer      # expect: added openvas-claude-code-viewer to Claude Code
../scanctl mcp-connect claude-code-operator
```

Claude Code keeps the token in `~/.claude.json`. Don't share that file or the output of `claude mcp get`, which can show the header.

**Permission tests.** Start a new Claude Code session and ask for each step. Add "use only the MCP tools, no shell commands"; otherwise Claude Code may fall back to `scanctl`, which uses your own Google sign-in and tests nothing. The server runs one scan at a time.

| **Ask Claude Code**                                  | **Expect**                                                                  |
|------------------------------------------------------|-----------------------------------------------------------------------------|
| "Call whoami on both OpenVAS servers"                | `viewer` without `scans:write`; `operator` with it                          |
| "With the viewer, start a scan of 10.60.0.10/32"     | Refused: `is not allowed to do this (scans:write)`                          |
| "With the operator, start a scan of 203.0.113.10/32" | Refused: `outside the allowed scan ranges`                                  |
| "With the operator, start a scan of 10.60.0.10/32"   | A scan ID; the VM starts, which also proves the custom roles are sufficient |

To end the last test without the 1–3 hour feed load, ask the operator to stop that scan with `force`. That deletes the VM with no report, and it also tests the delete permission.

**Permissions as deployed (read-only).** Mask the project ID before you save the output:

```bash
OV_PROJECT=$(sed -n 's/^project_id *= *"\(.*\)"/\1/p' terraform.tfvars)
gcloud projects get-iam-policy "$OV_PROJECT" --flatten="bindings[].members" \
  --filter="bindings.members:openvas-mcp@" --format="table(bindings.role,bindings.condition.expression)"
# expect two rows: openvas_scan_launch_context, and openvas_scan_launcher with the openvas-scan- condition
```

**Revoke or rotate.** To revoke an agent, delete its line from `mcp_agents` and apply; the server stops accepting its token within about a minute. For a new token, replace it and connect again:

```bash
terraform apply -replace='random_password.mcp_agent["claude-code-viewer"]'
../scanctl mcp-connect claude-code-viewer
```

### **13.7 Teardown**

```bash
cd "$(git rev-parse --show-toplevel)/openvas/terraform"
BUCKET=$(terraform output -raw bucket)
gcloud storage rm --recursive --all-versions "gs://$BUCKET/**"   # the bucket has force_destroy = false
terraform destroy
```

`terraform destroy` removes the VPC, NAT, test target, service accounts, bucket, registry (with its images), secret, Cloud Run service, and scheduler job. The APIs stay enabled. To remove everything, delete the dedicated project in the console afterwards.

Reset the local settings so a redeploy starts at stage 1 (the image tags point at the destroyed registry), and remove the local copies of the images:

```bash
rm -f images.auto.tfvars
sed -i 's/^images_pushed *= *true/images_pushed = false/' terraform.tfvars
docker images --format '{{.Repository}}:{{.Tag}}' | grep '/openvas/\(mcp\|runner\):' | xargs -r docker rmi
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
| **`scanctl status`: "no heartbeat yet" for more than 15 minutes**                                                                                | The VM is still installing Docker or pulling images, or the startup failed                                                                                                                                                               | `../scanctl serial "$SCAN_ID"`; for a deeper look set `enable_iap_ssh = true` and `keep_vm_on_failure = true`                                                                                                                                                                                                |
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
| **`terraform destroy` stops at the bucket**                                                                                                      | The bucket still holds objects or old versions                                                                                                                                                                                           | Run the `gcloud storage rm --all-versions` line in section 13.7, then destroy again                                                                                                                                                                                                                          |
| **`terraform` (any command): `invalid_grant` "reauth related error (invalid_rapt)"**                                                             | The organization makes Google sign-ins expire; Terraform's Application Default Credentials timed out. Nothing ran                                                                                                                        | `gcloud auth application-default login` (Terraform) and `gcloud auth login` (gcloud, `scanctl`), then run the command again                                                                                                                                                                                  |
| **`terraform destroy`: "Error acquiring the state lock", `Error 412 ... conditionNotMet`**                                                       | An earlier run ended (expired sign-in, Ctrl+C) without releasing its lock                                                                                                                                                                | Check that no other `terraform.exe` is running (`tasklist \| grep -i terraform`; VS Code's `ms-terraform-lsp.exe` takes no locks), then `terraform force-unlock` with the lock ID from the error; `terraform plan -destroy` shows what is left                                                               |

### **13.9 Offline tests**

Neither needs credentials or makes cloud calls. Run both after any change in `openvas/`.

```bash
cd "$(git rev-parse --show-toplevel)/openvas/terraform"
terraform init -backend=false     # once; leaves the state bucket alone
terraform test                    # expect: Success! 10 passed, 0 failed (mock Google provider; your terraform.tfvars does not change the results)

cd ../mcp_server
python -m venv .venv && .venv/Scripts/python -m pip install -r requirements.txt -r requirements-dev.txt
.venv/Scripts/python -m ruff check . && .venv/Scripts/python -m pytest -q   # expect: 27 passed
```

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

## **14. AI audit agent in Entra**

`terraform/11-ai-agent.tf` creates an identity for an AI agent that audits this lab: the app registration and service principal `CrossCloud AI Audit Agent`. It can read the lab's Entra objects and change nothing. Stage 1 (section 3) or a rebuild (section 9.2) creates it; it needs no steps of its own.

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

### **14.1 Test the permissions**

This signs in as the agent in a temporary Azure CLI profile, so your own `az` login stays as it is. The secret is not printed.

```bash
cd "$(git rev-parse --show-toplevel)/terraform"
TENANT_ID=$(sed -n 's/^tenant_id *= *"\(.*\)"/\1/p' terraform.tfvars)
export AZURE_CONFIG_DIR=$(mktemp -d)
az login --service-principal --username "$(terraform output -raw ai_agent_client_id)" \
  --password "$(terraform output -raw ai_agent_client_secret)" --tenant "$TENANT_ID" --allow-no-subscriptions --output none

GRAPH=https://graph.microsoft.com/v1.0
az rest --method get --url "$GRAPH/users/entra-id-test-user@tiqs.net" --query "{upn:userPrincipalName}" -o tsv
# expect: entra-id-test-user@tiqs.net
az rest --method get --url "$GRAPH/identity/conditionalAccess/policies" --query "value[?displayName=='Require MFA for cross-cloud users'].state" -o tsv
# expect: enabled
az rest --method patch --url "$GRAPH/users/entra-id-test-user@tiqs.net" --body '{"jobTitle":"changed by the AI agent"}'
# expect: Forbidden, Authorization_RequestDenied "Insufficient privileges to complete the operation."

rm -rf "$AZURE_CONFIG_DIR"; unset AZURE_CONFIG_DIR
```

New permissions can take a few minutes to work. If a read is refused right after the apply, wait, then run the block again from `export`.

### **14.2 Stop the agent**

Set `ai_agent_enabled = false` in `terraform.tfvars` and apply. Entra then refuses new sign-ins by the agent; a token it already has works until it expires, about an hour. Set it back to `true` and apply to restore it.

```bash
python python/gate_checker.py --gates 13      # from the repo root; follows ai_agent_enabled
```

---

## **15. Server login test**

`terraform/12-vm-login-test.tf` creates a small Ubuntu VM on Google Cloud that the Entra group can open a shell on, with the same Entra sign-in and MFA as the console. It is off by default (`vm_login_test = false`). First login: 2026-12-23, 20:03 UTC.

- **Access:** SSH arrives only through Identity-Aware Proxy; the VM has no external IP. The group gets `roles/compute.osLogin` (a normal shell, no sudo) and `roles/iap.tunnelResourceAccessor` on this VM only.
- **Username:** the provider maps `google.posix_username` to the part of the sign-in name before the `@`, and the Linux user came out as `entra_id_test_user`, with underscores instead of hyphens. OS Login usernames must not contain a period, so the added users (`first.last`) may be refused.
- **Preview:** Google lists OS Login for workforce users as a Preview feature.
- **Cost:** an `e2-micro` VM with a 10 GB disk, billed while it exists. Turn it off after the test.

### **15.1 Create the VM**

Stage 1 (section 3), or a rebuild (section 9.2), must be in place. Add this line to `terraform.tfvars`:

```hcl
vm_login_test = true
```

```bash
cd "$(git rev-parse --show-toplevel)/terraform"
terraform plan        # added to a running deployment, expect: 9 to add, 1 to change (the workforce provider)
terraform apply
terraform output -raw vm_login_test_url
```

If the first apply says an API is not enabled yet, wait a minute and apply again.

### **15.2 Log in as the new user**

1. Open the `vm_login_test_url` address in a private window and sign in as `entra-id-test-user@tiqs.net` with MFA. The first sign-in also sets a password (section 6).
2. On the VM's page, choose **SSH**. A user who was already signed in must sign out and in again to get the Linux username.
3. In the shell, run:

```bash
whoami; hostname; date -u
# expect: entra_id_test_user, entra-login-test.us-central1-a.c.<PROJECT_ID>.internal, the time
```

Take a screenshot of the shell and mask it (section 8). New roles can take a few minutes to work; if SSH is refused right after the apply, wait and try again.

If the sign-in link answers with a Google 403 page, check that its `continueUrl` uses `console.cloud.google` (federated users), not `console.cloud.google.com`.

### **15.3 Delete the VM**

Set `vm_login_test = false` in `terraform.tfvars` and apply. This deletes the VM, its network, and its roles, and removes the username mapping. The three Google Cloud APIs stay enabled, because other work in the project may use them.
