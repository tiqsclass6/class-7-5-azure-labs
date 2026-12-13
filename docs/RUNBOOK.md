# **Balerica Bank Runbook**

Operational procedure for building, verifying, revoking, tearing down, and rebuilding the Balerica Bank lab. For the design and results, see [**README.md**](../README.md). Each gate's full detail is in `gates/gateNN.md`.

**Where to run commands:** every command and file path here is relative to the project root, the folder that holds the `Makefile`, not to `docs/`.

**Scope:** `make deploy` and `make cleanup` automate the infrastructure and the three Entra groups. `make role` updates only the EC2 workload role. Identity Center setup, the Entra app, SAML, SCIM, and the group memberships remain manual, as the gate documents describe.

**Before you start:** `make deploy` ran end to end on 2026-12-04 against an account with no lab network: network, NAT, EC2 role, directory (about 35 minutes), both instances, domain join, and tags. `make teardown` then ran end to end the same day and removed all of it; a read-only check afterwards found nothing left. Both ran again that evening (2026-12-05 UTC), to capture Gate 12 evidence on a running lab, with the same result: the directory went Active after 33 status checks, the domain join succeeded on the first attempt, and the teardown left nothing behind. A third `make deploy` on 2026-12-12 also ran end to end: the directory went Active after 30 status checks (about 31 minutes), the domain join succeeded on the first attempt, and `make check` returned 105 PASS, 0 FAIL, 0 ERROR, 10 MANUAL. `make teardown` removed it the same day and left nothing behind. `make cleanup` (billing only) uses the same steps but has not been run on its own. Watch each run and check the console afterwards.

**Current status (2026-12-12):** the lab has been **torn down**, and nothing from it is billing. The third rebuild was verified and then removed with `make teardown`: the instances, Managed AD directory, NAT gateway, network, and the workload IAM role and instance profile. The Identity Center instance, the Entra app, SAML, SCIM, and the three Entra groups remain. `balerica-network.env` holds only `AWS_REGION` and `VPC_CIDR`. The test user is in `AWS_Balerica_Operators`, so after a rebuild `make check` runs without membership changes. The evidence is complete for Gates 01–12, and every image and text record was reviewed and masked by 2026-12-13 (section 8.1). To rebuild, follow section 2.1, or use Terraform ([**terraform/README.md**](../terraform/README.md)), but not both at once.

---

## **Contents**

1. [**Preflight**](#1-preflight)
2. [**Build the infrastructure (make deploy)**](#2-build-the-infrastructure-make-deploy)
   - [**2.1 Rebuild after a teardown**](#21-rebuild-after-a-teardown)
3. [**Identity Center and Entra (manual, Gates 03–06)**](#3-identity-center-and-entra-manual-gates-0306)
4. [**Entra groups and memberships (Gate 07)**](#4-entra-groups-and-memberships-gate-07)
5. [**Permission set and assignment (Gate 09, manual)**](#5-permission-set-and-assignment-gate-09-manual)
6. [**Positive and negative tests (Gates 10 and 11)**](#6-positive-and-negative-tests-gates-10-and-11)
7. [**Revocation (Gate 12)**](#7-revocation-gate-12)
8. [**Verification with the checkers**](#8-verification-with-the-checkers)
   - [**8.1 Evidence (capture before teardown)**](#81-evidence-capture-before-teardown)
9. [**Teardown**](#9-teardown)
   - [**9.1 Billing teardown (make cleanup)**](#91-billing-teardown-make-cleanup)
   - [**9.2 Billing teardown by hand (CLI)**](#92-billing-teardown-by-hand-cli)
   - [**9.3 Full network and IAM teardown (CLI)**](#93-full-network-and-iam-teardown-cli)
   - [**9.4 Items to clear afterwards**](#94-items-to-clear-afterwards)
10. [**Troubleshooting**](#10-troubleshooting)
    - [**10.1 Layers**](#101-layers)
    - [**10.2 Commands used during the lab**](#102-commands-used-during-the-lab)
    - [**10.3 Known problems and their fixes**](#103-known-problems-and-their-fixes)
    - [**10.4 Recovery during deploy**](#104-recovery-during-deploy)

---

## **1. Preflight**

Run these checks before any change.

```bash
# AWS: the profile must be an SSO profile for the lab account
aws sts get-caller-identity --profile <profile>

# Azure: must be logged in to the lab tenant
az account show --query '{tenant:tenantId, user:user.name}' -o table

# Required environment for the scripts (account and tenant must match)
export EXPECTED_ACCOUNT_ID=<12-digit-account-id>
export EXPECTED_TENANT_ID=<entra-tenant-id>
export AWS_REGION=us-east-1
```

Checklist:

- [ ] `EXPECTED_ACCOUNT_ID` and `EXPECTED_TENANT_ID` are set.
- [ ] `balerica-network.env` records only the IDs you expect. After a full teardown it holds only `AWS_REGION` and `VPC_CIDR`. Any other recorded ID is reused by `make deploy` without a check in AWS.
- [ ] The Secrets Manager secret `balerica/directory-admin-password` exists (or set `DIRECTORY_SECRET_ID`).
- [ ] No unexpected instances, directories, or NAT gateways exist in the account.
- [ ] No VPC named `balerica-vpc` exists unless you intend to reuse it with its state file.
- [ ] Your AWS CLI supports `--availability-mode regional` for NAT gateways.
- [ ] Your SSO profile can reach the Identity Center portal.

---

## **2. Build the infrastructure (make deploy)**

```bash
make deploy
```

`make deploy` runs `scripts/deploy.sh`. The steps run in order. Each step is skipped if its resource already exists:

| **Step**             | **What it does**                                                                                                                   | **Gate**         |
|----------------------|------------------------------------------------------------------------------------------------------------------------------------|------------------|
| **Preflight**        | Checks the account, the tenant, the ALLOWED_CIDR value, and the CLI tools                                                          | —                |
| **Network**          | Creates the VPC, IGW, route tables, nine subnets, security group, and regional NAT. Writes IDs to `balerica-network.env`.          | 01 prerequisite  |
| **IAM**              | Runs `make role` (`scripts/iam_role.sh`): role `BalericaLegacyBankEC2Role` and its instance profile, looked up by name             | 02               |
| **Managed AD**       | Creates `corp.balericabank.com` (Standard edition) in the private subnets, then waits until `Active` (up to 90 minutes)            | 01               |
| **Entra groups**     | Creates `AWS_Balerica_ReadOnly`, `AWS_Balerica_Operators`, `AWS_Balerica_Admins`                                                   | 07 (groups only) |
| **BALBANK-APP01**    | Launches Windows Server 2025, t3.medium, private subnet, no public IP, canonical tags                                              | 02, 08           |
| **Domain join**      | Checks domain membership read-only. If not joined, runs `AWS-JoinDirectoryServiceDomain` over SSM.                                 | 02               |
| **Control instance** | Launches `NOT-BALERICA-TEST01` (t3.micro, Amazon Linux 2023) tagged `Project=OtherProject`, then stops it                          | 08               |
| **Tags**             | Applies `Project=BalericaBank`, `Environment=SEIR`, `Application=BalericaLegacyBank` to the VPC, security group, and three subnets | 08               |

**How `make deploy` decides what to reuse:**

- **Network (VPC, internet gateway, route tables, subnets, security group):** each resource is resolved on its own. A recorded ID is used only if AWS still has a resource with that Name tag and ID. With no recorded ID, a resource found by its Name tag (for example `balerica-vpc`) is adopted and recorded. Otherwise it is created. A run that stops partway therefore resumes at the missing resource.
- **Recorded ID that AWS no longer has:** the script stops and names the key. This happens after a teardown if the state file was not cleared. Clear the network keys as in section 9.3, then re-run.
- **NAT:** a recorded `NAT_ID` that is `available` is reused, and one that is `pending` is waited for. A recorded NAT that is deleted or failed is replaced. With none recorded, a live `balerica-nat-regional` in the lab VPC is adopted before a new one is created, so an interrupted run does not leave a second NAT billing.
- **IAM:** the role and the instance profile are looked up by name, and created if absent.
- **Managed AD:** a recorded `DIRECTORY_ID` is reused. With none recorded, an existing `corp.balericabank.com` directory is adopted. Only if there is none is a new directory created.
- **Directory password:** it goes into a private temporary file outside the repo, which is removed on every exit, including Ctrl-C.

Optional: open management access from one address only.

```bash
export ALLOWED_CIDR=<PUBLIC_IP>/32
make deploy
```

`0.0.0.0/0` is refused.

**After the run:** if Gate 02 requires a restart after the domain join, restart `BALBANK-APP01` and re-verify with the Gate 02 steps.

**If the run stops:** the script prints the line number. Read `balerica-network.env` and the AWS console, fix the cause, then run `make deploy` again. It resumes without recreating existing resources. To rebuild only the workload role, run `make role`.

### **2.1 Rebuild after a teardown**

Use this after `make teardown` or section 9.3, when the state file holds only `AWS_REGION` and `VPC_CIDR`.

1. Confirm the state file and AWS agree:

   ```bash
   cat balerica-network.env          # expect only AWS_REGION and VPC_CIDR
   aws ec2 describe-vpcs --filters "Name=tag:Name,Values=balerica-vpc" --query 'Vpcs[].VpcId' --output text   # expect nothing
   ```

2. Run `make deploy` with the preflight variables set (section 1). It creates the network, the IAM role and instance profile, the Managed AD directory, the groups, `BALBANK-APP01`, and the control instance.
3. Expect new IDs. The VPC, subnets, security group, instances, and the directory all get new IDs. Record them from `balerica-network.env` and the summary the script prints.
4. Complete the manual steps in sections 3 through 6. Use the new instance IDs in the dry-run commands.
5. Re-run the Gate 02 domain checks after the first join. The Managed AD directory takes time to become `Active`, and the join fails until it is.

The Identity Center instance, the Entra app, SAML, SCIM, and the Entra groups are not rebuilt. Their IDs are unchanged.

---

## **3. Identity Center and Entra (manual, Gates 03–06)**

Follow the gate documents. Summary:

| **Gate** | **Action**                                                                                                                                         | **Verify**                                                                 |
|----------|----------------------------------------------------------------------------------------------------------------------------------------------------|----------------------------------------------------------------------------|
| **03**   | Enable IAM Identity Center as an **organization** instance in `us-east-1`. Keep the identity source as Identity Center directory until Gate 05.    | `aws sso-admin list-instances` returns one instance                        |
| **04**   | Entra: create the gallery app "AWS IAM Identity Center". Select SAML. Do not finish federation yet.                                                | App exists; `az rest` on `servicePrincipals` returns one service principal |
| **05**   | Complete SAML: AWS sign-in URL, Entra identifier and reply URL, certificate, and claims. Change the identity source to External identity provider. | Fresh private window: Entra sign-in reaches the AWS access portal          |
| **06**   | Enable SCIM provisioning in Entra. Scope it to assigned users and groups. Enter the SCIM endpoint and token by hand.                               | Provisioning logs show `success` entries                                   |

**Secrets:** the SCIM token and the Identity Center admin credentials are never written to a file, script, or screenshot.

---

## **4. Entra groups and memberships (Gate 07)**

`make deploy` created the three groups. Add the lab test user by hand:

```bash
# Find the test user's object ID
TEST_USER_ID=$(az ad user show --id <test-user-upn> --query id -o tsv)

# Add to the operators group (the group ID comes from az ad group show)
OPS_ID=$(az ad group show --group AWS_Balerica_Operators --query id -o tsv)
az ad group member add --group "$OPS_ID" --member-id "$TEST_USER_ID"

# Verify
az ad group member check --group "$OPS_ID" --member-id "$TEST_USER_ID"   # expect: true
```

Make sure the Entra app has the groups assigned to it. This is part of Gate 07.

---

## **5. Permission set and assignment (Gate 09, manual)**

Follow `gates/gate09.md`. Summary:

1. Create the permission set `BalericaBank-Operator` with a 1-hour session.
2. Attach the inline policy from `policies/balerica_operator_policy.json`. Replace `<AWS_ACCOUNT_ID>` in its EC2 instance ARN with your 12-digit account ID first; the file keeps a placeholder so the published copy holds no account ID. Do **not** attach `AdministratorAccess`.
3. Assign `AWS_Balerica_Operators` to the account with this permission set.
4. Provision the permission set to the account and confirm the role `AWSReservedSSO_BalericaBank-Operator_*` exists.

```bash
INSTANCE_ARN=$(aws sso-admin list-instances \
  --query 'Instances[0].InstanceArn' \
  --output text)

aws sso-admin describe-permission-set \
  --instance-arn "$INSTANCE_ARN" \
  --permission-set-arn <arn>

aws sso-admin get-inline-policy-for-permission-set \
  --instance-arn "$INSTANCE_ARN" \
  --permission-set-arn <arn>
```

Expected: the inline policy matches `policies/balerica_operator_policy.json`, and `PermissionSet.SessionDuration` is `PT1H`.

Gate 09 is complete when all **24** items in the "Gate 09 Success Criteria" checklist at the end of `gates/gate09.md` pass. Record them in `evidence/gate09/gate09-verification.json` (24 of 24 on record). Three of them are explanations a person confirms. The checker's 21 Gate 09 `PASS` results (section 8) are automated checks that partly overlap the checklist, so the two counts differ by design.

---

## **6. Positive and negative tests (Gates 10 and 11)**

Run these in a **fresh** browser window and a **fresh** SSO login. Use the Operator profile.

```bash
aws configure sso          # first time only; start URL = your access portal
aws sso login --profile balerica-operator

aws sts get-caller-identity \
  --profile balerica-operator   # expect assumed-role/AWSReservedSSO_BalericaBank-Operator_*
```

### **6.1 Discovery (both instances visible)**

```bash
aws ec2 describe-instances --profile balerica-operator --region us-east-1 \
 \
    --query 'Reservations[].Instances[].[InstanceId,State.Name,Tags[?Key==`Name`]|[0].Value]' \
    --output table
```

### **6.2 Positive dry-runs on BALBANK-APP01 (expect `DryRunOperation`)**

```bash
B=<balbank-app01-instance-id>
aws ec2 stop-instances \
  --profile balerica-operator \
  --region us-east-1 \
  --instance-ids $B \
  --dry-run

aws ec2 start-instances \
  --profile balerica-operator \
  --region us-east-1 \
  --instance-ids $B \
  --dry-run

aws ec2 reboot-instances \
  --profile balerica-operator \
  --region us-east-1 \
  --instance-ids $B \
  --dry-run
```

### **6.3 Negative dry-runs on NOT-BALERICA-TEST01 (expect `UnauthorizedOperation`)**

```bash
C=<control-instance-id>
aws ec2 start-instances \
  --profile balerica-operator \
  --region us-east-1 \
  --instance-ids $C \
  --dry-run

aws ec2 stop-instances \
  --profile balerica-operator \
  --region us-east-1 \
  --instance-ids $C \
  --dry-run

aws ec2 reboot-instances \
  --profile balerica-operator \
  --region us-east-1 \
  --instance-ids $C \
  --dry-run

aws ec2 terminate-instances \
  --profile balerica-operator \
  --region us-east-1 \
  --instance-ids $C \
  --dry-run

aws ec2 create-tags \
  --profile balerica-operator \
  --region us-east-1 \
  --resources $C \
  --tags Key=Project,Value=BalericaBank \
  --dry-run

aws ec2 delete-tags \
  --profile balerica-operator \
  --region us-east-1 \
  --resources $C \
  --tags Key=Project \
  --dry-run
```

### **6.4 Real actions (optional, Gate 10 only, with approval)**

Gate 10 may stop and start `BALBANK-APP01` for evidence. Do this only with explicit approval for that instance. Never run a real action against `NOT-BALERICA-TEST01`.

After any real action, check the state and the tags:

```bash
aws ec2 describe-instances \
  --profile default \
  --region us-east-1 \
  --instance-ids $B \
  --query 'Reservations[].Instances[].State.Name' \
  --output text

aws ec2 describe-tags \
  --profile default \
  --region us-east-1 \
  --filters Name=resource-id,Values=$B \
  --output text
```

---

## **7. Revocation (Gate 12)**

Revocation starts in Entra, never in AWS.

```bash
# 1. Remove the test user from the operators group in Entra
az ad group member remove --group "$OPS_ID" --member-id "$TEST_USER_ID"
az ad group member check  --group "$OPS_ID" --member-id "$TEST_USER_ID"   # expect: false

# 2. Wait for SCIM. Watch the AWS group until the member is gone.
aws identitystore list-group-memberships \
    --identity-store-id <identity-store-id> \
    --group-id <aws-operators-group-id> \
    --query 'GroupMemberships[].MemberId.UserId' \
    --output text

# 3. End the old local session
aws sso logout --profile balerica-operator
```

**If AWS shows the user as Disabled but still in the group:** the Operators group was the user's only assignment to the app, so removing them put them out of SCIM scope. Entra then disables the user and does not send the membership change. Run **Provision on demand on the group** `AWS_Balerica_Operators`, not on the user, then check the AWS group again. This happened on 2026-12-04. On the second rebuild (2026-12-05 UTC) SCIM removed the membership by itself, so check the AWS group before running Provision on demand.

**Log out before the check.** If you ran `aws sso login` before removing the user, the cached Operator session keeps working for up to the permission set's 1-hour session duration, and `make check-revoked` reports Gate 10 as `FAIL`. That is normal session behavior, not a revocation gap. Run step 3, then try the fresh login below.

Then prove the removal with **fresh sessions only**. Section 8.1 lists the screenshots to take and the order to take them in:

- **Browser:** open a new private window at the access portal and sign in as the removed user. If the user has no other assignment to the app, Entra blocks the sign-in with `AADSTS50105`. If they still have one, expect "You don't have any AWS accounts". Screenshot it, masking identifiers.
- **CLI:** `aws sso login --profile balerica-operator`. If Entra blocks the user, the login does not complete. Otherwise run `aws sts get-caller-identity --profile balerica-operator` and expect `ForbiddenException: No access`. Screenshot either result.

Do **not** delete the AWS group membership by hand. Do **not** delete the permission set, the account assignment, or the operators group. Gate 12 checks that they still exist.

---

## **8. Verification with the checkers**

Both checkers are read-only and standard-library only. They find the Entra app by `--entra-app-name`. Add `--entra-app-id <application-id>` only if more than one app matches. Run them only while the lab is built. After a teardown, they report `FAIL` or `ERROR` for resources that no longer exist.

Reports are written under `reports/`.

```bash
# Gates 01–05
make check-foundations USER_UPN=<test-user-upn>

# Gates 01–12, before revocation
make check USER_UPN=<test-user-upn> OPERATOR_PROFILE=balerica-operator

# Gates 01–12, after revocation (Gate 12 sign-off)
make check-revoked USER_UPN=<test-user-upn> OPERATOR_PROFILE=balerica-operator
```

Results:

- `PASS` means the check passed.
- `FAIL` or `ERROR` means the check failed or could not run. Fix it before sign-off.
- `MANUAL` means a person must verify it. Do not treat it as a pass.
- Exit code `0` means no FAIL or ERROR. Exit code `2` means at least one FAIL or ERROR.

The Make targets pass `--report` so the JSON lands in `reports/`. That folder is excluded from git. The reports contain account and identity details, so do not publish them.

Expected after `make check-revoked`: a fresh login that Identity Center refuses (`ForbiddenException` or `UnauthorizedException`) is `MANUAL` on Gates 10 and 11. Gate 12 stays `MANUAL` for the fresh-session proof. With `--expect-revoked`, an expired or missing SSO token is also `MANUAL` on Gates 10 and 11, because a revoked user cannot complete a fresh login. A missing token is not proof on its own, so keep the screenshot of the refused sign-in. Without `--expect-revoked`, a missing token is `ERROR`: run `aws sso login --profile balerica-operator` and re-run.

If the Operator profile still obtains credentials, Gate 10 reports `FAIL`. A cached session is not revocation evidence. Run `aws sso logout --profile balerica-operator`, sign in again, and re-run.

`make check-revoked` passes `--skip-remote-windows`, so the Gate 02 domain checks are `MANUAL`. For Gate 12 screenshots 11 and 12 (workload and domain health after revocation), run the checker directly without that flag. It still only reads, using SSM for read-only PowerShell:

```bash
python python/Final_All_Gates_Checker.py \
  --user-upn <test-user-upn> \
  --operator-profile balerica-operator \
  --expect-revoked \
  --report reports/balerica_all_gates_report.json
```

What the checkers now verify beyond existence:

- **Gate 03:** the organization instance is the one owned by the Organizations management account. The ARN cannot distinguish it, because account instances use the same `arn:aws:sso:::instance/ssoins-…` form.
- **Gate 09:** every policy on the permission set is evaluated together: the inline policy, AWS managed policies, and customer managed policies. Start, Stop, and Reboot pass only if every grant is resource-scoped with exact `StringEquals` tag conditions. A policy that cannot be read turns those results into `MANUAL`.
- **Gates 10 and 11:** Gate 10 dry-runs Start, Stop, and Reboot on `BALBANK-APP01`. Gate 11 dry-runs Start, Stop, Reboot, Terminate, CreateTags, and DeleteTags on `NOT-BALERICA-TEST01`. All calls use `--dry-run`, so nothing changes.
- **Duplicates:** if two instances share a Name tag, the checker reports the IDs instead of picking one.

Offline unit tests for this logic need no cloud access:

```bash
make test
```

The most recent recorded results are in the README, section 5.1.

### **8.1 Evidence (capture before teardown)**

Evidence goes in `evidence/gateNN/`. The full list of files is in the README, section 5.3.

**Naming.** `gateNN-screenshot-<N><letter>-<short-description>.<ext>`, where `N` is the "Screenshot N" number in the gate document. Use a letter for a second view of the same item (`-10a`, `-10b`). Files from the original build have no prefix. Captures from a rebuilt lab use `gateNN-rebuild-…` for the first rebuild and `gateNN-rebuild2-…` for the second. Save checker output as `.txt`.

**Masking.** Mask before you save into `evidence/`, then look at the image again:

- The AWS account ID: the account badge in the console's top-right corner, instance ARNs, and CLI output. In text files, replace it with `############`.
- The Entra tenant ID: certificate and federation metadata pages, and text output. The checker transcripts print it on the Gate 04 authentication line. In text files, replace it with `<tenant-id>`. In XML files, such as the SAML metadata export, use `TENANT-ID-REDACTED` instead: angle brackets break the XML. Check that JSON and XML files still parse after masking.
- The Azure admin sign-in name, which the checker prints on the Gate 04 authentication line. In text files, replace it with `<AZURE_ADMIN_UPN>`, or `AZURE-ADMIN-REDACTED` in XML.
- The AWS account name and email on the **AWS accounts** page.
- Personal email addresses, for example the notification email on the Entra provisioning settings. In text files, replace them with `<PERSONAL_EMAIL>`.
- Role IDs that start with `AROA`, which `aws sts get-caller-identity` prints as `UserId`. The account ID can be decoded from them.
- The tenant ID in less obvious places: the address bar of a Microsoft sign-in page, and the Job ID in a provisioning log, where it has no dashes.
- The Windows username and PC name in terminal prompts and file paths. In text files, replace the username with `<user>`.
- The browser bookmarks bar and profile picture, including the photo in the top-right corner of the Entra admin center.
- Never capture the SCIM token. The checkers never print it.

Lab identities stay visible: the test user UPNs, group names, and the Identity Store ID.

**Masking text records already in `evidence/`.** Run these in a **Git Bash** window. PowerShell has no `grep`, `sed -i`, or `while read`, so the commands fail there without changing anything. Back up first, because `sed -i` edits in place. The `-b` keeps Windows line endings as they are:

```bash
cp -r evidence ../balerica-evidence-backup
grep -rlIiE '<account-id>|<tenant-id-guid>|<admin-sign-in-name>' evidence | while IFS= read -r f; do
  case "$f" in
    *.xml) sed -b -i -e 's/<account-id>/############/g' -e 's/<tenant-id-guid>/TENANT-ID-REDACTED/Ig' -e 's/<admin-sign-in-name>/AZURE-ADMIN-REDACTED/Ig' "$f" ;;
    *)     sed -b -i -e 's/<account-id>/############/g' -e 's/<tenant-id-guid>/<tenant-id>/Ig' -e 's/<admin-sign-in-name>/<AZURE_ADMIN_UPN>/Ig' "$f" ;;
  esac
done
```

Then check the result:

```bash
grep -rlIiE '<account-id>|<tenant-id-guid>|<admin-sign-in-name>' evidence   # expect no output
for f in $(find evidence -name '*.json'); do
  python -c "import json,sys; json.load(open(sys.argv[1], encoding='utf-8'))" "$f" || echo "BROKEN: $f"
done
find evidence -name '*.xml' -exec python -c "import sys,xml.etree.ElementTree as E; E.parse(sys.argv[1])" {} \; -print
```

Delete `../balerica-evidence-backup` once the checks pass. It holds the unmasked originals. Do not mask `reports/`: it is generated output and is never published.

**Recorded state (2026-12-05):** every text record in `evidence/` was masked this way: the JSON verification records, the Gate 12 checker transcripts, and the Gate 05 SAML metadata export. Neither ID remains, and all JSON files and the XML parse. The first attempt ran through the `!` prefix in PowerShell and changed nothing. The second used `<tenant-id>` in the XML too and broke it, until `TENANT-ID-REDACTED` replaced it. The README records this state in section 5.3 ("Text records"), and its section 6.2 covers what went wrong. The backup folder was deleted the same day, after the checks passed, so `reports/` is now the only place the real IDs remain.

**Update (2026-12-12):** the Azure admin sign-in name was masked in the five text records that held it: the Gate 04 verification record, the Gate 12 verification record, and three Gate 12 checker transcripts.

**Update (2026-12-13):** a review of every image and text record before publishing found more to mask. A personal email was replaced in the Gate 06 verification record, and the Windows username in three Gate 12 checker transcripts. Twenty screenshots were masked again with solid boxes: one role ID, two with the tenant ID, two with part of the admin sign-in name, five terminal prompts, and the profile photo in thirteen (some images had more than one).

**The repository is public, so mask before you commit.** Anything pushed can be seen and copied at once, and removing it in a later commit leaves it in the history. Run the checks above before every push. GitHub secret scanning and push protection are on, but they look for keys and tokens, not names, emails, or account IDs.

**Keep the rules in step.** The masking rules are written in three places: this section, the README (section 3 design rules and section 5.3), and `CLAUDE.md` (Evidence). Change all three together. After you add or edit a text record in `evidence/`, run the checks above again, and update the README's "Text records" paragraph if the result changes.

**What needs the lab running.** Teardown removes the directory, the instances, and the network, so capture these first:

| **Gate**   | **Evidence that needs the running lab**                                                                                        |
|------------|--------------------------------------------------------------------------------------------------------------------------------|
| **01**     | Directory list, details, and networking status                                                                                 |
| **02**     | `BALBANK-APP01` in EC2, SSM Online, domain membership, secure channel, `nltest`                                                |
| **08**     | Tags on `BALBANK-APP01` and on `NOT-BALERICA-TEST01`, CLI tag checks                                                           |
| **10, 11** | Dry-run results and any real stop/start, with the Operator session                                                             |
| **12**     | #11 `BALBANK-APP01` tags after revocation, #12 domain health after revocation, checker transcripts before and after revocation |

Gates 03 to 07 and 09, and Gate 12 #3 to #10 (memberships, provisioning log, the Operators group, permission set and assignment still existing, and the refused fresh sign-ins), live in Entra and Identity Center. Teardown does not affect them.

**Gate 12 on a running lab, in order:**

1. `make check` passes with the user in `AWS_Balerica_Operators`. Save the output as `gate12-…-checker-before-revocation.txt`.
2. Remove the user in Entra and confirm the AWS group is empty (section 7).
3. `aws sso logout --profile balerica-operator`, then try a fresh browser sign-in and a fresh `aws sso login`. Screenshot both refusals. AWS's generic "Something went wrong" page does not say why the sign-in failed, so pair it with this terminal output:

   ```bash
   aws sts get-caller-identity --profile balerica-operator
   # expect: Error loading SSO Token: Token for balerica-operator does not exist
   ```

4. Run the checker with the Windows checks on (section 8) and save a masked transcript:

   ```bash
   python python/Final_All_Gates_Checker.py \
     --user-upn <test-user-upn> \
     --operator-profile balerica-operator \
     --expect-revoked \
     --report reports/balerica_all_gates_report.json > revoked.txt 2>&1
   sed -e 's/<account-id>/############/g' -e 's/<tenant-id-guid>/<tenant-id>/g' \
     revoked.txt > evidence/gate12/gate12-<build>-checker-after-revocation.txt
   grep -cE '<account-id>|<tenant-id-guid>' evidence/gate12/gate12-<build>-checker-after-revocation.txt   # expect 0
   ```

5. #11: EC2 → `BALBANK-APP01` → **Tags**, showing `Project`, `Environment`, and `Application` unchanged.
6. #12: Systems Manager → **Session Manager** → start a session on `BALBANK-APP01` and run only these read-only commands, then `exit`:

   ```powershell
   Get-CimInstance Win32_ComputerSystem | Select Name,Domain,PartOfDomain
   Test-ComputerSecureChannel -Verbose
   ```

   The Windows computer name is the AWS default (`EC2AMAZ-…`), not `BALBANK-APP01`. The session header names the instance.
7. Optional: add the user back to `AWS_Balerica_Operators` and run **Provision on demand** on the group, so the next rebuild passes `make check` straight away.
8. Then tear down (section 9).

---

## **9. Teardown**

Capture any evidence that needs the running lab first (section 8.1). There are two levels, both scripted. `make cleanup` (9.1) stops billing and keeps the network, IAM role, and connections. `make teardown` (9.1, full mode) also removes the network and the EC2 workload role. Sections 9.2 and 9.3 are the same steps by hand, for when the script cannot run. An earlier 2026-12-04 teardown was done by hand with 9.2 and 9.3. All three rebuilds were removed with `make teardown`, two later that day and one on 2026-12-12. A lab built with Terraform is removed with `terraform destroy` instead.

### **9.1 Billing teardown (make cleanup)**

Use this when you want to stop billing but keep the network, so you can rebuild quickly.

```bash
export EXPECTED_ACCOUNT_ID=<12-digit-account-id>
export EXPECTED_TENANT_ID=<entra-tenant-id>
make cleanup
```

The script lists what it will remove, then requires you to type `DELETE BILLING`. It removes only the resources in that list. It targets `BALBANK-APP01` and `NOT-BALERICA-TEST01` only inside the lab VPC, so an unrelated instance tagged `Project=OtherProject` (Gate 08 Option A) is never touched. It finds the Managed AD directory and the NAT gateway from the state file or, if they are not recorded, by the domain name and the lab VPC.

| **Removed (billing)**                                       | **Kept (connections, no meaningful cost)**                    |
|-------------------------------------------------------------|---------------------------------------------------------------|
| **`BALBANK-APP01` and `NOT-BALERICA-TEST01` (terminated)**  | VPC, subnets, route tables, IGW, security group               |
| **Those instances' EBS volumes left after termination**     | IAM role `BalericaLegacyBankEC2Role` and its instance profile |
| **The `corp.balericabank.com` Managed AD directory**        | Entra access groups                                           |
| **NAT gateways in the lab VPC and their unassociated EIPs** | IAM Identity Center, permission set, account assignment       |
| **Blackhole default routes left by the NAT**                | Entra app, SAML, SCIM provisioning                            |

After the run, `verify` lists anything still present. If it reports billing resources, inspect them in the console before you assume they are gone.

**Full teardown (`make teardown`).** This runs the same billing steps, then removes the network and the EC2 workload role. The confirmation phrase is `DELETE LAB`.

```bash
export EXPECTED_ACCOUNT_ID=<12-digit-account-id>
export EXPECTED_TENANT_ID=<entra-tenant-id>
make teardown
```

- **Also removed:** the lab VPC's security groups (not the default group), subnets, custom route tables, and internet gateway, then the VPC itself, the instance profile, and the role `BalericaLegacyBankEC2Role` (its policies are detached first).
- **State file:** afterwards it holds only `AWS_REGION` and `VPC_CIDR`, so `make deploy` rebuilds everything (section 2.1).
- **Safety stops before anything is deleted:** non-lab instances or VPC endpoints in the lab VPC stop the run, and so does any confirmation other than `DELETE LAB`.
- **Waiting:** network interfaces left by the NAT gateway and the directory can take a few minutes to release. The script waits up to 10 minutes for them and retries a dependency error for up to 10 minutes. It never deletes an interface it did not create.
- **Still kept:** Entra groups, IAM Identity Center, the permission set and assignment, the Entra app, SAML, and SCIM.
- **Recorded runs (2026-12-04, 2026-12-05, and 2026-12-12 UTC):** each took a few minutes. The directory was gone by the second status check, the network interfaces had already released, and no dependency retry was needed. It removed 2 instances, the directory, the NAT, 9 subnets, 4 route tables, 2 security groups (the lab group and the one Directory Service creates), the internet gateway, the VPC, the role, and the instance profile. The volumes were already deleted with their instances. The second run matched it: the directory was gone by the second check, the Elastic IPs had already been released with the NAT, two blackhole default routes were removed, and no dependency retry was needed. The third run also matched, with the directory gone after the second check and no dependency retry. CloudTrail shows that two of the listed items are removed by AWS, not by the script: the directory's security group (`<directory-id>_controllers`) goes with the directory, and the fourth route table goes with the NAT gateway. The script prints "Deleted" for both because it counts "not found" as success.

### **9.2 Billing teardown by hand (CLI)**

Use this when `make cleanup` cannot run, or when a resource is missing from the state file. It keeps the network and IAM role in place. Run these in order, using live IDs from the console or from the describe commands rather than from the state file.

```bash
export AWS_REGION=us-east-1
export AWS_PROFILE=<profile>
source ./balerica-network.env          # VPC_ID and route table IDs, if still recorded

# 1. Terminate the Balerica instances
aws ec2 terminate-instances --instance-ids <balbank-app01-id> <control-instance-id>
aws ec2 wait instance-terminated --instance-ids <balbank-app01-id> <control-instance-id>

# 2. Delete Balerica volumes left after termination
aws ec2 describe-volumes \
  --filters "Name=tag:Project,Values=BalericaBank,OtherProject" "Name=status,Values=available" \
  --query 'Volumes[].VolumeId' \
  --output text

aws ec2 delete-volume --volume-id <volume-id>          # skip if already gone

# 3. Delete the Managed AD directory (find the ID first; it may not be in the state file)
aws ds describe-directories \
  --query 'DirectoryDescriptions[].[DirectoryId,Name,Stage]' \
  --output table

aws ds delete-directory --directory-id <directory-id>
until ! aws ds describe-directories \
  --directory-ids <directory-id> >/dev/null 2>&1; do sleep 60; done

# 4. Find the live NAT gateway in the VPC (the state file may name one that is already deleted)
aws ec2 describe-nat-gateways \
  --filter "Name=vpc-id,Values=$VPC_ID" "Name=state,Values=available,pending" \
  --query 'NatGateways[].[NatGatewayId,State]' \
  --output table

aws ec2 delete-nat-gateway --nat-gateway-id <nat-gateway-id>
aws ec2 wait nat-gateway-deleted --nat-gateway-ids <nat-gateway-id>

# 5. Release the Elastic IP that the NAT used
aws ec2 release-address --allocation-id <eip-allocation-id>

# 6. Remove default routes left as blackholes by the NAT (AWS may already have removed them)
for RT in "$PRIVATE1_RT_ID" "$PRIVATE2_RT_ID"; do
  aws ec2 delete-route --route-table-id "$RT" --destination-cidr-block 0.0.0.0/0 || true
done
```

Then confirm that nothing billable remains. Each command should print nothing:

```bash
aws ec2 describe-instances \
  --filters "Name=tag:Project,Values=BalericaBank,OtherProject" "Name=instance-state-name,Values=pending,running,stopping,stopped" \
  --query 'Reservations[].Instances[].InstanceId' \
  --output text

aws ec2 describe-volumes \
  --filters "Name=tag:Project,Values=BalericaBank,OtherProject" \
  --query 'Volumes[].VolumeId' \
  --output text

aws ec2 describe-nat-gateways \
  --filter "Name=state,Values=pending,available,deleting,failed" \
  --query 'NatGateways[].NatGatewayId' \
  --output text

aws ds describe-directories --query 'DirectoryDescriptions[].DirectoryId' --output text

aws ec2 describe-addresses \
  --query 'Addresses[?AssociationId==null].PublicIp' \
  --output text
```

After step 4, remove the `NAT_ID=` and `DIRECTORY_ID=` lines from `balerica-network.env` if they are still there.

### **9.3 Full network and IAM teardown (CLI)**

`make teardown` does this for you. Use these commands only if the script cannot run. Run them after 9.2 to remove the VPC and everything in it, plus the workload IAM role. This is the sequence used on 2026-12-04. The Entra side and Identity Center are not affected.

Order matters: the IAM role and security group first, then subnets, then route tables, then the internet gateway, then the VPC. Replace each `<...>` with the ID from the console or from the describe commands.

```bash
export AWS_REGION=us-east-1
export AWS_PROFILE=<profile>

# 1. Instance profile and workload role
aws iam remove-role-from-instance-profile \
  --instance-profile-name BalericaLegacyBankEC2Role \
  --role-name BalericaLegacyBankEC2Role

aws iam delete-instance-profile --instance-profile-name BalericaLegacyBankEC2Role

aws iam detach-role-policy \
  --role-name BalericaLegacyBankEC2Role \
  --policy-arn arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore

aws iam detach-role-policy \
  --role-name BalericaLegacyBankEC2Role \
  --policy-arn arn:aws:iam::aws:policy/AmazonSSMDirectoryServiceAccess

aws iam delete-role --role-name BalericaLegacyBankEC2Role

# 2. Security group (not the default group)
aws ec2 delete-security-group --group-id <sg-id>

# 3. Subnets (deleting a subnet also removes its route-table association)
for S in <subnet-id> <subnet-id> <subnet-id> <subnet-id> <subnet-id> <subnet-id> <subnet-id> <subnet-id> <subnet-id>; do
  aws ec2 delete-subnet --subnet-id "$S"
done

# 4. Custom route tables (the VPC's main route table is deleted with the VPC)
for RT in <public-rt-id> <private1-rt-id> <private2-rt-id>; do
  aws ec2 delete-route-table --route-table-id "$RT"
done

# 5. Internet gateway
aws ec2 detach-internet-gateway --internet-gateway-id <igw-id> --vpc-id <vpc-id>
aws ec2 delete-internet-gateway --internet-gateway-id <igw-id>

# 6. VPC
aws ec2 delete-vpc --vpc-id <vpc-id>
```

If a step fails with "has dependencies," find what is still attached before retrying. Check for leftover network interfaces in the VPC first:

```bash
aws ec2 describe-network-interfaces \
  --filters "Name=vpc-id,Values=<vpc-id>" \
  --query 'NetworkInterfaces[].[NetworkInterfaceId,Description,Status]' \
  --output table
```

Then confirm the removal:

```bash
aws ec2 describe-vpcs \
  --vpc-ids <vpc-id> \
  --query 'Vpcs[].VpcId' \
  --output text 2>/dev/null   # expect nothing

aws iam get-role \
  --role-name BalericaLegacyBankEC2Role                                         # expect NoSuchEntity
```

Finally, clear the network keys from the state file so `make deploy` does not reuse them. Keep only the region and the CIDR:

```bash
grep -E '^(AWS_REGION|VPC_CIDR)=' balerica-network.env > balerica-network.env.tmp && mv balerica-network.env.tmp balerica-network.env
```

### **9.4 Items to clear afterwards**

- Remove the test user from `AWS_SCIM_Gate06` if that group is still assigned to the Entra app. It grants no AWS access, but it leaves a sign-in path.
- Decide whether to keep Identity Center and the Entra app for the next run. They cost nothing while idle.
- Entra soft-deletes users for 30 days. Restore them only if you need them.
- The Entra app's old App ID (`2076e533-…`) was soft-deleted on 2026-12-04. The current App ID is `f60bd432-…`. The checkers find the app by name, so this needs no change. Pass `--entra-app-id` only if more than one app matches.

---

## **10. Troubleshooting**

Work in this order: **observe, collect evidence, identify the layer, verify, repair.** Do not delete and start over. Check which layer the symptom belongs to before you change anything.

### **10.1 Layers**

| **Layer**                          | **Symptoms**                               | **Check first**                                          |
|------------------------------------|--------------------------------------------|----------------------------------------------------------|
| **Network**                        | Instance has no route out; SSM offline     | Route table for the private subnets; NAT state           |
| **Windows domain (AD)**            | `PartOfDomain False`; secure channel fails | Directory stage; DNS IPs; domain join command output     |
| **SAML (authentication)**          | Sign-in to the access portal fails         | Entra sign-in logs; SAML certificate; reply URL          |
| **SCIM (provisioning)**            | Group membership not reaching AWS          | Entra provisioning logs; the SCIM job state              |
| **Authorization (permission set)** | Operator sees the instance but cannot act  | Permission set inline policy; tag values on the instance |
| **Revocation**                     | Access still works                         | Whether the session is cached (use a fresh session)      |

### **10.2 Commands used during the lab**

```bash
# Who am I, and which account?
aws sts get-caller-identity --profile <profile>

# Is the instance reachable through SSM?
aws ssm describe-instance-information --filters Key=InstanceIds,Values=<id> \
  --query 'InstanceInformationList[0].PingStatus' --output text

# Domain health, read-only, over SSM
aws ssm send-command --instance-ids <id> --document-name AWS-RunPowerShellScript \
 \
    --parameters '{"commands":["Test-ComputerSecureChannel","nltest /sc_query:corp.balericabank.com"]}'

# Provisioning log entries for the operators group
az rest \
  --method get \
  --url "https://graph.microsoft.com/v1.0/auditLogs/provisioning?\$filter=activityDateTime ge 2026-12-04T00:00:00Z"

# Who changed a group (directory audit)
az rest \
  --method get \
  --url "https://graph.microsoft.com/v1.0/auditLogs/directoryAudits?\$top=100"

# What the operator can see, and what the tags are
aws ec2 describe-instances \
  --profile balerica-operator \
  --region us-east-1 \
  --query 'Reservations[].Instances[].[InstanceId,State.Name]' \
  --output table

aws ec2 describe-tags \
  --profile default \
  --region us-east-1 \
  --filters Name=resource-id,Values=<id> \
  --output table
```

### **10.3 Known problems and their fixes**

| **Problem**                                                                  | **Cause**                                                                                 | **Fix**                                                                                                                  |
|------------------------------------------------------------------------------|-------------------------------------------------------------------------------------------|--------------------------------------------------------------------------------------------------------------------------|
| **`aws sso login` writes no profile**                                        | Profile not created on first run                                                          | Re-run `aws configure sso --profile <name>` and confirm `~/.aws/config`                                                  |
| **Gate 04 checker fails with "No service principal"**                        | A stale `--entra-app-id`, or no app name starts with `--entra-app-name`                   | Omit `--entra-app-id` so the app is found by name, or pass the current App ID (`f60bd432-…` in this lab)                 |
| **Gate 05 checker fails on direct assignment**                               | The lab uses group assignment                                                             | The checker accepts a Balerica group assignment now                                                                      |
| **Operator role cannot run `ssm:DescribeInstanceInformation`**               | Operator permission set does not include SSM                                              | Use the admin profile for read-only SSM checks                                                                           |
| **Gate 05 checker FAIL "No direct or Balerica group-based assignment"**      | `USER_UPN` names a user in no Balerica group, often one already revoked                   | Use the user in `AWS_Balerica_Operators`; after Gate 12, use `make check-revoked`                                        |
| **After Gate 12, the AWS user is Disabled but still in the Operators group** | The user left SCIM scope, so Entra disabled them instead of sending the membership change | Run Provision on demand on the group `AWS_Balerica_Operators` (section 7)                                                |
| **`ForbiddenException: No access` after `aws sso login`**                    | Revoked, or not in an authorized group                                                    | Expected after Gate 12; otherwise check group membership                                                                 |
| **Unexpected `RebootInstances` in CloudTrail**                               | An earlier test run                                                                       | Check the event's user and time against the lab log                                                                      |
| **Terminal screenshot shows a partial account ID**                           | Redaction box too narrow                                                                  | Widen the box and re-check the image                                                                                     |
| **Masking command changed nothing, and no backup folder appeared**           | It ran in PowerShell, for example through the `!` prefix, where `grep` and `sed -i` fail  | Run it in a Git Bash window (section 8.1)                                                                                |
| **An XML evidence file stops parsing after masking**                         | The `<tenant-id>` placeholder's angle brackets are read as XML markup                     | Replace it with `TENANT-ID-REDACTED` in `.xml` files and parse again (section 8.1)                                       |
| **Gate 04 checker ERROR "enterprise applications match"**                    | More than one app name starts with `--entra-app-name`                                     | Pass `--entra-app-id` with the lab app's Application ID                                                                  |
| **`make deploy` stops: "records VPC_ID=… but AWS has nothing"**              | The state file holds network IDs for resources that were deleted                          | Clear the network keys from the state file, keeping `AWS_REGION` and `VPC_CIDR` (section 9.3), then re-run `make deploy` |
| **`make deploy` stops: "More than one … found"**                             | Two resources share a lab Name tag                                                        | Delete the duplicate, or set its ID in the state file, then re-run                                                       |
| **Checkers report FAIL or ERROR after teardown**                             | The checkers look for resources that were removed                                         | Expected. Run the checkers only while the lab is built                                                                   |
| **`InvalidRoute.NotFound` when deleting a default route**                    | Deleting the NAT removed the route, or the route was never created                        | Nothing to do. Confirm the route table has no `0.0.0.0/0` entry                                                          |

### **10.4 Recovery during deploy**

- A failed `make deploy` run leaves partial resources. Read `balerica-network.env` to see what was recorded.
- Rerun `make deploy`. It resumes at the first missing resource, reusing what it finds by state or by Name tag. `make role` rebuilds only the workload role.
- If the state file and AWS disagree, stop. Inspect the resource before deleting anything.

---

*Last updated 2026-12-12. The lab was rebuilt, verified, and torn down on this date. See "Current status" at the top, and section 2.1 to rebuild.*
