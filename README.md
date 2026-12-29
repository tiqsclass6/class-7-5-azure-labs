# **Cross-Cloud IAM: One Entra ID User for AWS and Google Cloud**

**What is this lab supposed to do?** Use Terraform alone to create one user in Microsoft Entra ID, require MFA for that user, and let them sign in to both AWS and Google Cloud with that single Entra login. All access to both clouds comes from one Entra group, so one change grants it and one change removes it everywhere.

![Microsoft Entra ID](https://img.shields.io/badge/Microsoft%20Entra%20ID-SSO%20%2B%20MFA-0078D4?style=for-the-badge)
![AWS](https://img.shields.io/badge/AWS-IAM%20Identity%20Center-232F3E?style=for-the-badge&logo=amazonaws&logoColor=white)
![Google Cloud](https://img.shields.io/badge/Google%20Cloud-Workforce%20Identity%20Federation-4285F4?style=for-the-badge&logo=googlecloud&logoColor=white)
![Terraform](https://img.shields.io/badge/Terraform-1.10%2B-7B42BC?style=for-the-badge&logo=terraform&logoColor=white)
![Status](https://img.shields.io/badge/STATUS-VERIFIED%20%26%20TORN%20DOWN-blue?style=for-the-badge)

Operating procedure, with every command and its expected output: [**docs/RUNBOOK.md**](docs/RUNBOOK.md). Plain-language overview for recruiters and business readers: [**RECRUITER.md**](RECRUITER.md). Next step, an OpenVAS vulnerability scanner on Google Cloud: [**openvas/README.md**](openvas/README.md).

**Other labs in this repository:** each lab has its own branch. [**`lab-1`**](https://github.com/tiqsclass6/class-7-5-azure-labs/tree/lab-1), [**`sso-labs`**](https://github.com/tiqsclass6/class-7-5-azure-labs/tree/sso-labs), [**`cross-cloud-iam-azure-to-gcp-lab`**](https://github.com/tiqsclass6/class-7-5-azure-labs/tree/cross-cloud-iam-azure-to-gcp-lab), [**`cross-cloud-iam-azure-to-aws-lab`**](https://github.com/tiqsclass6/class-7-5-azure-labs/tree/cross-cloud-iam-azure-to-aws-lab).

![Network Diagram](docs/images/cross-cloud-iam-flow.svg)

---

## **Table of Contents**

1. [**Lab Overview**](#1-lab-overview)
2. [**Lab Requirements**](#2-lab-requirements)
3. [**Project Folder Structure**](#3-project-folder-structure)
4. [**Steps Used to Complete This Lab**](#4-steps-used-to-complete-this-lab)
5. [**Artifacts**](#5-artifacts)
6. [**Teardown**](#6-teardown)
7. [**Lessons Learned**](#7-lessons-learned)
8. [**References**](#8-references)
9. [**Troubleshooting**](#9-troubleshooting)
10. [**Author and Contributors**](#10-author-and-contributors)

---

## **1. Lab Overview**

![Network Architecture](docs/images/network-architecture.svg)

The earlier labs connected Entra ID to each cloud separately: [**`cross-cloud-iam-azure-to-aws-lab`**](https://github.com/tiqsclass6/class-7-5-azure-labs/tree/cross-cloud-iam-azure-to-aws-lab) to AWS IAM Identity Center, and [**`cross-cloud-iam-azure-to-gcp-lab`**](https://github.com/tiqsclass6/class-7-5-azure-labs/tree/cross-cloud-iam-azure-to-gcp-lab) to a Google Cloud server through Azure Arc. This project gives one Entra user access to both clouds at once, protected by MFA, and builds all of it with Terraform.

```text
                         entra-id-test-user@tiqs.net  (password + MFA)
                                        │
                           Microsoft Entra ID (one sign-in)
                                        │
                       group CrossCloud_EntraID_Users
                    ┌───────────────────┴────────────────────┐
                    ▼                                        ▼
   Entra app "AWS IAM Identity Center"         Entra app "Google Cloud Workforce
   (existing; SAML sign-in, SCIM sync)          Identity Federation" (OIDC, ID token)
                    │                                        │
                    ▼                                        ▼
   AWS IAM Identity Center                     Google Cloud workforce pool
   permission set BalericaBank-Operator        entra-cross-cloud-pool / entra-oidc
   on the lab AWS account                      roles/editor on class-6-5-tiqs
```

| **Piece**                       | **Created or reused** | **Purpose**                                                           |
|---------------------------------|-----------------------|-----------------------------------------------------------------------|
| **Entra user**                  | Created               | One identity for both clouds, with a generated first password         |
| **Five added users**            | Created               | Same access as the first user; `terraform apply` asks for their names |
| **Conditional Access policy**   | Created               | Requires MFA for the project's users on every sign-in                 |
| **Entra group**                 | Created               | Carries all access; the user is its only member                       |
| **AWS Entra app**               | Reused                | Built in the AWS lab; SAML for sign-in and SCIM for provisioning      |
| **`BalericaBank-Operator`**     | Reused                | Permission set from the AWS lab; assigned to the new group in stage 2 |
| **Google Entra app**            | Created               | The OIDC app that Google Cloud trusts; no client secret               |
| **Workforce pool and provider** | Created               | Google Cloud trusts Entra; the user needs no Google account           |
| **Project role**                | Created               | `roles/editor` (read and write) on `class-6-5-tiqs` for the group     |

How access is decided:

```text
IN GROUP  + MFA              =  AWS access portal and Google Cloud console open
IN GROUP  + NO MFA           =  sign-in stops at Entra
NOT IN GROUP (user_in_group = false)  =  neither app is offered; fresh sign-ins fail
```

The earlier labs are not changed. This project reads the AWS app and permission set without modifying them, and does not touch the GCP lab's Arc server or the AWS lab's Gate 12 groups.

---

## **2. Lab Requirements**

| **Template item**           | **Used?** | **Details**                                                                     |
|-----------------------------|-----------|---------------------------------------------------------------------------------|
| **Terraform**               | Yes       | 1.10 or later (built with 1.17.3); AzureAD 3.x, AWS 6.x, Google 8.x, Random 3.x |
| **AWS Console**             | Yes       | AWS access portal and EC2 console for the sign-in test                          |
| **AWS CLI**                 | Yes       | Preflight, SCIM checks, and the optional CLI sign-in test                       |
| **Git**                     | Yes       | Branch `cross-cloud-iam-entra-id-user-deployment` holds only this project       |
| **GCP Console**             | Yes       | Federated sign-in test on `class-6-5-tiqs`                                      |
| **Google SDK (gcloud CLI)** | Yes       | Application Default Credentials for Terraform, and verification                 |

### **Additional requirements for this lab**

| **Requirement**                                                                                             | **Purpose**                                                               |
|-------------------------------------------------------------------------------------------------------------|---------------------------------------------------------------------------|
| **Azure CLI**, signed in to the tenant                                                                      | Terraform's Entra login, and verification                                 |
| **Microsoft Entra ID P1 or P2**                                                                             | Conditional Access for MFA. Microsoft licenses it per user who is covered |
| **Entra role:** Global Administrator, or Privileged Role, Application, and Conditional Access Administrator | Create the user, apps, assignments, and policy                            |
| **Verified domain** `tiqs.net`                                                                              | The user's sign-in name                                                   |
| **AWS credentials** with IAM Identity Center admin rights                                                   | Stage 2 account assignment                                                |
| **Google Cloud organization admin** with `roles/iam.workforcePoolAdmin`                                     | Create the workforce pool                                                 |
| **The AWS lab's identity connection**                                                                       | The Entra gallery app with SAML and SCIM, and `BalericaBank-Operator`     |
| **GCS bucket** `class-7-5-assignments`                                                                      | Private, versioned Terraform state                                        |

---

## **3. Project Folder Structure**

```text
cross-cloud-iam-entra-id-user-deployment/
├── docs/
│   ├── RUNBOOK.md                   Preflight, deploy, test, revoke, evidence, teardown, troubleshooting
│   └── images/
│       ├── network-architecture.svg Full network architecture: zones, endpoints, 10 numbered connections, controls
│       ├── cross-cloud-iam-flow.svg Animated network diagram: one sign-in to AWS and Google Cloud, then revocation
│       └── openvas-scan-flow.svg    Animated OpenVAS workflow: request, pull, feeds, scan, report, self-delete
├── evidence/                        Masked proof of the build, sign-ins, and revocation (section 5)
│   ├── 01-stage1-verification.txt
│   ├── 02-scim-and-stage2.txt
│   ├── 03-signin-results.txt
│   ├── 04-revocation-and-restore.txt
│   ├── 05-entra-my-apps-test-user.png
│   ├── 06-aws-provision-on-demand-group.png
│   ├── 07-aws-provisioning-log-name-required.png
│   ├── 08-aws-saml-nameid-claim.png
│   ├── 09-aws-signin-error-my-apps-tile.png
│   ├── 10-aws-access-portal-operator.png
│   ├── 11-gcp-console-class-6-5-tiqs.png
│   ├── 12-entra-signin-log-mfa.png
│   ├── 13-revoked-gcp-aadsts50105.png
│   ├── 14-revoked-aws-signin-error.png
│   ├── 15-entra-mfa-conditional-access-policy.png
│   ├── 16-entra-group-members.png
│   ├── 17-entra-google-app-assignments.png
│   ├── 18-revoked-entra-my-apps-no-tiles.png
│   ├── 19-ai-agent-permission-tests.txt
│   ├── 20-ai-agent-service-account-iam.txt
│   ├── 21-entra-ai-agent-permission-tests.txt
│   ├── 22-gcp-vm-login-test-user.png
│   ├── 23-entra-signin-log-vm-login-mfa.png
│   ├── 24-gcp-vm-login-rebuilt-user.png
│   ├── 25-entra-my-apps-both-tiles.png
│   ├── 26-aws-access-portal-test-user.png
│   ├── 26b-aws-ec2-console-test-user.png
│   ├── 27-gcp-console-test-user.png
│   ├── 28-gcp-vm-ssh-shell-test-user.png
│   ├── 29-aws-access-portal-added-user.png
│   ├── 30-gcp-console-added-user.png
│   ├── 31-revoked-added-user-jane-doe-pt1.png
│   ├── 31-revoked-added-user-jane-doe-pt2.png
│   ├── 31-revoked-added-user-jane-doe-pt3.png
│   ├── 32-revoked-my-apps-no-tiles.png
│   ├── 33-revoked-gcp-signin-refused.png
│   └── 34-revoked-aws-signin-refused.png
├── openvas/                         Next step: OpenVAS scanner on Google Cloud (own state; see openvas/README.md)
│   ├── mcp_server/                  Remote MCP server that Claude Code users connect to
│   │   ├── openvas_mcp/
│   │   │   ├── backends/
│   │   │   │   ├── __init__.py
│   │   │   │   ├── aws.py           Upstream AWS backend (unused: CLOUD=gcp)
│   │   │   │   ├── base.py          Backend interface
│   │   │   │   └── gcp.py           Compute Engine VMs, Cloud Storage reports, signed links
│   │   │   ├── __init__.py
│   │   │   ├── auth.py              Per-user bearer tokens (only SHA-256 hashes are stored)
│   │   │   ├── config.py            Settings from environment variables
│   │   │   ├── policy.py            Target allowlist and address cap
│   │   │   ├── reports.py           Report parsing and finding filters
│   │   │   └── server.py            MCP tools and HTTP app
│   │   ├── tests/
│   │   │   ├── __init__.py
│   │   │   ├── test_gcp_backend.py
│   │   │   ├── test_policy_auth.py
│   │   │   └── test_server_http.py
│   │   ├── Dockerfile
│   │   ├── pyproject.toml
│   │   ├── requirements-dev.txt
│   │   └── requirements.txt
│   ├── runner/                      Runs on the scan VM: drives gvmd, uploads reports
│   │   ├── Dockerfile
│   │   ├── requirements.txt
│   │   ├── scan.py
│   │   └── storage.py
│   ├── terraform/
│   │   ├── files/
│   │   │   ├── compose.yaml.tftpl   Greenbone container stack for the scan VM
│   │   │   ├── defaults.env.tftpl   Default scan settings
│   │   │   └── startup.sh           Scan VM startup: Docker, scan, upload, self-delete
│   │   ├── .terraform/              Provider downloads (local only; Git ignores it)
│   │   ├── .terraform.lock.hcl      Provider versions in use
│   │   ├── agents.tf                AI agents for the MCP server: roles and tokens
│   │   ├── apis.tf                  APIs and the Artifact Registry repository
│   │   ├── backend.tf               State in gs://class-7-5-assignments/cross-cloud-iam-entra-id-user-deployment-openvas
│   │   ├── iam.tf                   Service accounts for the scan VM, MCP server, and scheduler
│   │   ├── mcp.tf                   Cloud Run MCP server (stage 2), optional load balancer
│   │   ├── network.tf               VPC, scanner subnet, Cloud NAT, optional IAP SSH
│   │   ├── outputs.tf               MCP URL, bucket, image path, scanner identity
│   │   ├── scan_vm.tf               Template for the self-deleting scan VM
│   │   ├── schedule.tf              Monthly scan job (paused by default)
│   │   ├── storage.tf               Scans bucket, scan settings, token-hash secret
│   │   ├── terraform.tfvars.example Example settings with placeholders
│   │   ├── tests/
│   │   │   └── plan.tftest.hcl      Offline plan tests with a mock Google provider (terraform test)
│   │   ├── test_target.tf           Optional lab scan target (Ubuntu + nginx, internal IP only)
│   │   ├── variables.tf             Project, network, scan, VM, schedule, MCP, and test target settings
│   │   └── versions.tf              Terraform and provider versions
│   ├── build-images.sh              Builds and pushes the runner and MCP images
│   ├── README.md                    How the scanner works, deploy, use, cost, teardown
│   └── scanctl                      Admin CLI: scans, status, logs, reports, connecting Claude Code
├── python/
│   ├── gate_checker.py              Read-only gate checks 01–13 (PASS, FAIL, ERROR, MANUAL); standard library only
│   ├── offline_tests.py             Runs all offline tests and prints one scoreboard; standard library only
│   └── tests/
│       ├── test_gate_checker.py     Offline tests of the checker's logic (no cloud calls)
│       └── test_offline_tests.py    Offline tests of the scoreboard runner
├── reports/                         Gate reports; the checker's JSON and text are local only (Git ignores them)
│   └── gate_report.pdf              Formatted report of the 13 of 13 run
├── terraform/
│   ├── 0-authentication.tf          Terraform and provider versions; Entra, AWS, and Google sign-in
│   ├── 1-backend.tf                 State in gs://class-7-5-assignments/cross-cloud-iam-entra-id-user-deployment
│   ├── 2-variables.tf               Accounts, user, group, AWS and Google settings, stage and revocation switches
│   ├── 3-locals.tf                  Google sign-in addresses and the group principal
│   ├── 4-entra-user.tf              Generated password, Entra user, and group
│   ├── 5-entra-gcp-app.tf           Entra app that Google Cloud trusts, its admin consent for sign-in, and its group assignment
│   ├── 6-entra-mfa.tf               Conditional Access policy requiring MFA
│   ├── 7-aws-access.tf              AWS app assignment (stage 1) and permission set assignment (stage 2)
│   ├── 8-gcp-workforce.tf           Workforce pool, Entra provider, and project role
│   ├── 9-outputs.tf                 Sign-in addresses, first passwords (sensitive), next steps
│   ├── 10-additional-users.tf       Five added users (apply asks for their names) and the SCIM sync to AWS
│   ├── 11-ai-agent.tf               Read-only AI audit agent: Entra app, Graph permissions, expiring secret
│   ├── 12-vm-login-test.tf          Optional server login test: Google Cloud VM the group can open a shell on (off by default)
│   ├── .terraform/                  Provider downloads from terraform init (local only; Git ignores it)
│   ├── .terraform.lock.hcl          Provider versions in use
│   ├── terraform.tfvars             Real settings (local only; Git ignores it)
│   └── terraform.tfvars.example     Example settings with placeholders
├── .gitattributes                   LF line endings for Terraform, shell, template, and scanctl files
├── .gitignore                       Settings, state, plans, and credentials stay out of Git
├── RECRUITER.md                     Plain-language guide: use case, executive, technical, and recruiter sections
└── README.md                        This document
```

`terraform/terraform.tfvars` holds the real tenant, account, and organization IDs. Git ignores it and `terraform/.terraform/`, and both stay on the lab computer. Terraform state is not in the folder: it lives in the private bucket named in `1-backend.tf`.

---

## **4. Steps Used to Complete This Lab**

Short form. Full commands and expected output are in [**docs/RUNBOOK.md**](docs/RUNBOOK.md).

### **4.1 Configure**

```bash
cd terraform
[ -f terraform.tfvars ] || cp terraform.tfvars.example terraform.tfvars    # new file: replace the placeholders
```

**After an earlier teardown,** reset the switches ([**Runbook section 1**](docs/RUNBOOK.md#1-configure)), then restore or import the workforce pool and delete the old AWS user ([**Runbook section 3**](docs/RUNBOOK.md#3-prepare-a-rebuild-skip-on-a-first-deployment)) before stage 1.

### **4.2 Preflight (read-only)**

Sign in to all three clouds and confirm the prerequisites: verified domain, P2 license, the AWS app, the organization admin's workforce pool role, and the enabled Google APIs. [**Runbook section 2**](docs/RUNBOOK.md#2-preflight-read-only).

```bash
# Load the values first: Runbook section 2.0
az login --tenant "$TENANT_ID"
gcloud auth login                         # the organization admin account
gcloud auth application-default login     # the same account, for Terraform
aws sts get-caller-identity
```

### **4.3 Stage 1: user, MFA, Google Cloud, and the AWS app assignment**

```bash
terraform init
terraform plan      # expect: 21 to add; on a rebuild with the pool imported: 2 to import, 19 to add, 1 to change
terraform apply
```

Terraform creates the user with a generated password, the group, the MFA policy, the Google app, the workforce pool and provider, the project role, and the group's assignment to the AWS app. [**Runbook section 4**](docs/RUNBOOK.md#4-stage-1-user-mfa-google-cloud-aws-app-assignment).

### **4.4 SCIM sync and stage 2: AWS permission set**

SCIM copies the group and user to AWS within about 40 minutes, or at once with **Provision on demand** in Entra. Then set `aws_group_synced = true` and apply again (1 to add). [**Runbook section 5**](docs/RUNBOOK.md#5-aws-access-scim-sync-and-stage-2).

### **4.5 First sign-in**

```bash
terraform output -raw initial_password     # read once, privately
terraform output -raw gcp_console_sign_in_url
```

In a private window, the user signs in at **<https://myapps.microsoft.com>**, sets a new password, and registers MFA. The AWS access portal URL (`terraform output -raw aws_access_portal_url`) opens the account with `BalericaBank-Operator`; the My Apps tile does not work for AWS yet ([**Runbook section 6.2**](docs/RUNBOOK.md#62-aws)); the Google sign-in URL opens the Google Cloud console on `class-6-5-tiqs`. [**Runbook section 6**](docs/RUNBOOK.md#6-first-sign-in-and-access-tests).

### **4.6 Revocation test**

Set `user_in_group = false` and apply. After SCIM syncs, a fresh sign-in reaches neither cloud. Set it back to `true` to restore. [**Runbook section 11**](docs/RUNBOOK.md#11-revocation-test).

### **4.7 Add four users**

```bash
terraform apply     # set new_user_1 to new_user_4 in terraform.tfvars first (first.last); expect: 9 to add, 2 to change
```

Terraform creates the four users with generated first passwords, adds them to the group and the MFA policy, and asks Entra to copy them to AWS at once (provision on demand). Neither cloud needs a change, because access comes from the group. Revoke one with `revoked_new_users`. [**Runbook section 10**](docs/RUNBOOK.md#10-add-four-users-optional).

Verified on 2026-12-29 with four users, and on 2026-12-20 with five (the code has room for a fifth): all were created in Entra and in AWS. On 2026-12-29 one of them, `jane.doe`, also signed in to both clouds and was refused by both after revocation (section 5.2.8).

### **4.8 Remove the added users**

The tenant has one Entra ID P2 license, and Conditional Access needs one per covered user. To go back to the single user, set the five `new_user_` names to `""` in `terraform.tfvars`, which also stops the prompts:

```bash
terraform plan      # expect: 0 to add, 2 to change, 9 to destroy
terraform apply
```

Done on 2026-12-29 (and on 2026-12-20 for five users: 11 destroyed). The MFA policy covers one user again, and the first user's access did not change. [**Runbook section 10.6**](docs/RUNBOOK.md#106-remove-the-added-users-keep-the-rest).

### **4.9 Gate checks**

```bash
python python/gate_checker.py               # all 13 gates; or --gates 3-5, --skip-plan, --expect-revoked
python python/offline_tests.py              # all offline tests, one scoreboard (setup: Runbook 13.9)
```

Read-only checks for every part of the project: tools and sign-in, Terraform drift, the Entra user, group, and MFA policy, the Google app and workforce federation, SCIM and AWS IAM Identity Center, MFA sign-ins, added users, and repository hygiene. It ends with a FINAL SCOREBOARD (counts per gate and a RESULT line), like the AWS lab's checker. Each run writes `reports/gate_report.json` and `.txt`, with IDs masked. The formatted PDF of the 2026-12-29 run (13 of 13 gates) is in Git: [**gate report**](reports/gate_report.pdf). First run on 2026-12-20: 73 PASS, 0 FAIL, 1 MANUAL. [**Runbook section 7**](docs/RUNBOOK.md#7-gate-checks).

### **4.10 Next step: OpenVAS on Google Cloud**

![OpenVAS scan flow](docs/images/openvas-scan-flow.svg)

```bash
# first: create the dedicated project and link billing (Runbook 13.1)
cd openvas/terraform
cp terraform.tfvars.example terraform.tfvars   # set project_id to that project
terraform init && terraform apply              # stage 1: network, identities, bucket, registry, test target
../build-images.sh                             # build and push the runner and MCP server images
# set images_pushed = true in terraform.tfvars
terraform apply                                # stage 2: Cloud Run MCP server
../scanctl run 10.60.0.10/32                   # scan the lab's test target
```

Greenbone Community Edition (OpenVAS) from the class's `openvas-ecs-Multi` project, Google Cloud only. Each scan runs on a fresh Compute Engine VM that deletes itself when done; reports go to a Cloud Storage bucket; Claude Code users start scans and read results through an MCP server on Cloud Run. It is a separate Terraform root with its own state, so it cannot change the Entra, AWS, or Workforce Identity resources. Changes from the class version: deployed from the lab computer (no GitHub pipeline), a dedicated VPC, a two-stage apply (`images_pushed`), lab-safe limits (no scheduled scans, 6-hour scan cap), and an optional test target VM reachable only from the scanner. Code added 2026-12-21; deployed 2026-12-22, first full scan finished the same day. [**openvas/README.md**](openvas/README.md) and [**Runbook section 13**](docs/RUNBOOK.md#13-openvas-on-google-cloud).

### **4.11 AI agent service accounts (BAM 2 and BAM 3)**

Permissions for the identities that AI agents use, all created by Terraform:

| **Identity**                                              | **For**                                  | **May**                                                                                  | **May not**                                                                | **Code**                      |
|-----------------------------------------------------------|------------------------------------------|------------------------------------------------------------------------------------------|----------------------------------------------------------------------------|-------------------------------|
| **`CrossCloud AI Audit Agent`** (Entra service principal) | An agent that audits this lab            | Read users, group members, apps, policies (for the MFA policy), and sign-ins             | Change anything in Entra; sign in to Azure resources, AWS, or Google Cloud | `terraform/11-ai-agent.tf`    |
| **`claude-code-viewer`** (MCP agent)                      | Claude Code reading scan results         | Read scan status and reports                                                             | Start or stop scans; hold a Google Cloud credential                        | `openvas/terraform/agents.tf` |
| **`claude-code-operator`** (MCP agent)                    | Claude Code running scans                | Also start and stop scans                                                                | Scan outside the allowed targets; hold a Google Cloud credential           | `openvas/terraform/agents.tf` |
| **`openvas-mcp`** (Google Cloud service account)          | The MCP server that acts for both agents | Create and delete VMs named `openvas-scan-*`; read the scans bucket; write scan requests | Touch other VMs; change scan settings or reports                           | `openvas/terraform/iam.tf`    |

- **Revoke:** `ai_agent_enabled = false`, or remove an agent from `mcp_agents`, then apply.
- **Checks:** gate 13 compares the Entra agent with the code; four Terraform tests cover the Google Cloud side.
- **Status:** the MCP agents and `openvas-mcp` were deployed and tested on 2026-12-22 (evidence 19 and 20). The Entra agent was deployed and tested on 2026-12-23 UTC: it reads the user and the MFA policy, and Graph refuses its change to the user (evidence 21).

Every permission and its reason, with live permission tests: [**Runbook section 13.6**](docs/RUNBOOK.md#136-ai-agents-mcp) and [**section 8**](docs/RUNBOOK.md#8-ai-audit-agent-in-entra).

---

## **5. Artifacts**

Evidence from the deployments between 2026-12-20 and 2026-12-29 (UTC). Every file is masked: no tenant, account, or organization IDs, object or request IDs, admin accounts, personal details, public IP addresses, or locations. The test user, group, app, and permission set names stay visible.

### **5.1 Results**

| **Test**                                         | **Result**                                                                                                                                                                                                                                                                                                                                                                    | **Evidence**                                                 |
|--------------------------------------------------|-------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|--------------------------------------------------------------|
| **Terraform stage 1 and stage 2**                | User, group, MFA policy, Google app, workforce pool, project role, and AWS assignment created                                                                                                                                                                                                                                                                                 | 01, 02                                                       |
| **SCIM to AWS**                                  | Group and user provisioned after the user was given a first and last name                                                                                                                                                                                                                                                                                                     | 02, 06, 07                                                   |
| **MFA**                                          | Every successful sign-in shows multifactor authentication and Conditional Access success                                                                                                                                                                                                                                                                                      | 03, 12, 15                                                   |
| **AWS sign-in**                                  | Access portal opens the account with `BalericaBank-Operator`; the EC2 console loads                                                                                                                                                                                                                                                                                           | 03, 10, 26, 26b                                              |
| **Google Cloud sign-in**                         | Console opens `class-6-5-tiqs` as the federated user                                                                                                                                                                                                                                                                                                                          | 03, 11, 27                                                   |
| **Server login on Google Cloud**                 | The test user opened a shell on the VM through Entra (2026-12-23, 2026-12-27, 2026-12-29)                                                                                                                                                                                                                                                                                     | 22, 23, 24, 28                                               |
| **Revocation (`user_in_group = false`)**         | Entra refuses new sign-ins to both clouds (AADSTS50105); My Apps shows neither tile. On 2026-12-20 the refusal for AWS came from AWS itself                                                                                                                                                                                                                                   | 04, 13, 14, 18, 32, 33, 34                                   |
| **Restore (`user_in_group = true`)**             | Membership back in Entra and AWS; `terraform plan` shows no changes                                                                                                                                                                                                                                                                                                           | 04, 16                                                       |
| **Five added users (`terraform apply` prompts)** | Created, synced to AWS, then removed to stay within the P2 license (2026-12-20)                                                                                                                                                                                                                                                                                               | [**Runbook status**](docs/RUNBOOK.md#current-status)         |
| **Four added users (2026-12-29)**                | Created and synced to AWS; `jane.doe` signed in to both clouds, was refused by both after revocation; all four then removed. The other three did not sign in                                                                                                                                                                                                                  | 29, 30, 31                                                   |
| **Gate checks (`python/gate_checker.py`)**       | 77 PASS, 0 FAIL, 0 ERROR, 0 MANUAL: 13 of 13 gates passed on the full deployment (2026-12-29, 05:17 UTC; section 5.4)                                                                                                                                                                                                                                                         | [**Section 5.4**](#54-final-assessment)                      |
| **OpenVAS code (`openvas/`)**                    | `terraform validate` and 10 offline Terraform tests pass; MCP server lint and 27 tests pass; gate 12 passes. Deployed 2026-12-22 in a dedicated project (stages 1 and 2, MCP service ready); first full scan finished after four fixes (CRLF, NAT ports, gvmd `/32`, pull retries). Full run repeated on 2026-12-29: scan, AI agent permission tests, and teardown all passed | [**Runbook 13**](docs/RUNBOOK.md#13-openvas-on-google-cloud) |
| **AI agent permissions (`openvas/`)**            | Viewer refused a scan; operator refused outside the allowed range, then started and stopped a scan; the audit log shows only `openvas-mcp` created and deleted the VM                                                                                                                                                                                                         | 19, 20                                                       |
| **Entra AI audit agent permissions**             | Reads the user and the MFA policy; its change to the user was refused (`Authorization_RequestDenied`). The first run found one wrong permission, fixed in Terraform; gate 13 passes 8 of 8                                                                                                                                                                                    | 21                                                           |
| **Known issue: AWS tile in My Apps**             | IdP-initiated sign-in rejected; the access portal URL works                                                                                                                                                                                                                                                                                                                   | 03, 08, 09                                                   |

### **5.2 Screenshots**

#### **5.2.1 Entra ID: the user, the group, and MFA**

**Figure 1.** My Apps for the test user, with the AWS and Google Cloud tiles

![entra my apps test user](evidence/05-entra-my-apps-test-user.png)

**Figure 2.** `CrossCloud_EntraID_Users` with the test user as its only member

![entra group members](evidence/16-entra-group-members.png)

**Figure 3.** The Conditional Access policy that requires MFA, on, for this user only

![entra mfa conditional access policy](evidence/15-entra-mfa-conditional-access-policy.png)

**Figure 4.** Assignments on the Google Cloud app

![entra google app assignments](evidence/17-entra-google-app-assignments.png)

#### **5.2.2 SCIM sync to AWS**

**Figure 5.** Provision on demand for the group: all steps succeeded

![aws provision on demand group](evidence/06-aws-provision-on-demand-group.png)

**Figure 6.** First attempt: the user failed because AWS requires a first and last name

![aws provisioning log name required](evidence/07-aws-provisioning-log-name-required.png)

#### **5.2.3 AWS sign-in**

**Figure 7.** AWS access portal as the federated user, with `BalericaBank-Operator`

![aws access portal operator](evidence/10-aws-access-portal-operator.png)

**Figure 8.** The AWS app's Name ID claim: `user.userprincipalname`, Email address format

![aws saml nameid claim](evidence/08-aws-saml-nameid-claim.png)

**Figure 9.** Known issue: the My Apps AWS tile fails with "Something doesn't compute"

![aws signin error my apps tile](evidence/09-aws-signin-error-my-apps-tile.png)

#### **5.2.4 Google Cloud sign-in**

**Figure 10.** Google Cloud console on `class-6-5-tiqs` as the federated user

![gcp console class 6 5 tiqs](evidence/11-gcp-console-class-6-5-tiqs.png)

#### **5.2.5 MFA on every sign-in**

**Figure 11.** Entra sign-in log: multifactor authentication on every successful sign-in

![entra signin log mfa](evidence/12-entra-signin-log-mfa.png)

#### **5.2.6 Revocation**

**Figure 12.** After revocation: Entra blocks the Google sign-in (AADSTS50105)

![revoked gcp aadsts50105](evidence/13-revoked-gcp-aadsts50105.png)

**Figure 13.** After revocation: AWS refuses the sign-in

![revoked aws signin error](evidence/14-revoked-aws-signin-error.png)

**Figure 14.** After revocation (rebuild on 2026-12-22): My Apps shows neither the AWS nor the Google Cloud tile

![revoked entra my apps no tiles](evidence/18-revoked-entra-my-apps-no-tiles.png)

#### **5.2.7 Server login on Google Cloud**

**Figure 15.** The test user in a shell on the `entra-login-test` VM, opened through the federated Google Cloud console ([**Runbook 9**](docs/RUNBOOK.md#9-server-login-test-optional))

![gcp vm login test user](evidence/22-gcp-vm-login-test-user.png)

**Figure 16.** Entra sign-in log for that login: multifactor authentication, success, 20:02:36 UTC (the portal shows local time, UTC-8)

![entra signin log vm login mfa](evidence/23-entra-signin-log-vm-login-mfa.png)

**Figure 17.** After a rebuild (2026-12-27, 04:26 UTC): the new test user logs in to the VM with a new Linux username. The end of the username is masked, because it is part of the Entra object ID.

![gcp vm login rebuilt user](evidence/24-gcp-vm-login-rebuilt-user.png)

#### **5.2.8 Full run on 2026-12-29**

The complete runbook with four added users. The portal clocks show local time (UTC-8).

**Figure 18.** My Apps for the rebuilt test user, with the AWS and Google Cloud tiles

![25 entra my apps both tiles](evidence/25-entra-my-apps-both-tiles.png)

**Figure 19.** AWS access portal as the test user, with `BalericaBank-Operator`

![26 aws access portal test user](evidence/26-aws-access-portal-test-user.png)

**Figure 20.** AWS EC2 console as `BalericaBank-Operator`. "Access denied" is expected: the role has no CloudWatch or AWS Health permissions

![26b aws ec2 console test user](evidence/26b-aws-ec2-console-test-user.png)

**Figure 21.** Google Cloud console on `class-6-5-tiqs` as the federated test user

![27 gcp console test user](evidence/27-gcp-console-test-user.png)

**Figure 22.** The test user in a shell on the `entra-login-test` VM (05:28 UTC)

![28 gcp vm ssh shell test user](evidence/28-gcp-vm-ssh-shell-test-user.png)

**Figure 23.** AWS access portal as the added user `jane.doe`

![29 aws access portal added user](evidence/29-aws-access-portal-added-user.png)

**Figure 24.** Google Cloud console as the added user `jane.doe`

![30 gcp console added user](evidence/30-gcp-console-added-user.png)

**Figure 25.** `jane.doe` after revocation: My Apps shows neither tile

![31 revoked added user jane doe pt1](evidence/31-revoked-added-user-jane-doe-pt1.png)

**Figure 26.** `jane.doe` after revocation: Entra refuses the AWS sign-in (AADSTS50105, 06:12 UTC)

![31 revoked added user jane doe pt2](evidence/31-revoked-added-user-jane-doe-pt2.png)

**Figure 27.** `jane.doe` after revocation: Entra refuses the Google Cloud sign-in (AADSTS50105, 06:13 UTC)

![31 revoked added user jane doe pt3](evidence/31-revoked-added-user-jane-doe-pt3.png)

**Figure 28.** The test user after revocation: My Apps shows neither tile

![32 revoked my apps no tiles](evidence/32-revoked-my-apps-no-tiles.png)

**Figure 29.** The test user after revocation: Entra refuses the Google Cloud sign-in (AADSTS50105, 06:28 UTC)

![33 revoked gcp signin refused](evidence/33-revoked-gcp-signin-refused.png)

**Figure 30.** The test user after revocation: Entra refuses the AWS sign-in (AADSTS50105, 06:27 UTC)

![34 revoked aws signin refused](evidence/34-revoked-aws-signin-refused.png)

### **5.3 All evidence files**

| **File**                                                                                            | **Shows**                                                                                                                                  |
|-----------------------------------------------------------------------------------------------------|--------------------------------------------------------------------------------------------------------------------------------------------|
| [`01-stage1-verification.txt`](evidence/01-stage1-verification.txt)                                 | Terraform state, the user, group member, app assignments, MFA policy, workforce pool and provider, project role                            |
| [`02-scim-and-stage2.txt`](evidence/02-scim-and-stage2.txt)                                         | AWS user and group, membership, SCIM log, and the `BalericaBank-Operator` assignment                                                       |
| [`03-signin-results.txt`](evidence/03-signin-results.txt)                                           | Entra sign-in log and AWS CloudTrail sign-in events                                                                                        |
| [`04-revocation-and-restore.txt`](evidence/04-revocation-and-restore.txt)                           | Member removed and re-added, blocked sign-in, state after restore, Terraform outputs                                                       |
| [`05-entra-my-apps-test-user.png`](evidence/05-entra-my-apps-test-user.png)                         | My Apps for the test user, with the AWS and Google Cloud tiles                                                                             |
| [`06-aws-provision-on-demand-group.png`](evidence/06-aws-provision-on-demand-group.png)             | Provision on demand for the group: all steps succeeded                                                                                     |
| [`07-aws-provisioning-log-name-required.png`](evidence/07-aws-provisioning-log-name-required.png)   | First SCIM attempt: the user failed because AWS requires a first and last name                                                             |
| [`08-aws-saml-nameid-claim.png`](evidence/08-aws-saml-nameid-claim.png)                             | The AWS app's Name ID claim: `user.userprincipalname`, Email address format                                                                |
| [`09-aws-signin-error-my-apps-tile.png`](evidence/09-aws-signin-error-my-apps-tile.png)             | The My Apps AWS tile: "Something doesn't compute" (known issue)                                                                            |
| [`10-aws-access-portal-operator.png`](evidence/10-aws-access-portal-operator.png)                   | AWS access portal with `BalericaBank-Operator`                                                                                             |
| [`11-gcp-console-class-6-5-tiqs.png`](evidence/11-gcp-console-class-6-5-tiqs.png)                   | Google Cloud console on `class-6-5-tiqs`                                                                                                   |
| [`12-entra-signin-log-mfa.png`](evidence/12-entra-signin-log-mfa.png)                               | Entra sign-in log: multifactor authentication on every sign-in                                                                             |
| [`13-revoked-gcp-aadsts50105.png`](evidence/13-revoked-gcp-aadsts50105.png)                         | After revocation: Entra blocks the Google sign-in                                                                                          |
| [`14-revoked-aws-signin-error.png`](evidence/14-revoked-aws-signin-error.png)                       | After revocation: AWS sign-in refused                                                                                                      |
| [`15-entra-mfa-conditional-access-policy.png`](evidence/15-entra-mfa-conditional-access-policy.png) | The Conditional Access policy, on, for this user only                                                                                      |
| [`16-entra-group-members.png`](evidence/16-entra-group-members.png)                                 | `CrossCloud_EntraID_Users` with the test user as its only member                                                                           |
| [`17-entra-google-app-assignments.png`](evidence/17-entra-google-app-assignments.png)               | Assignments on the Google app                                                                                                              |
| [`18-revoked-entra-my-apps-no-tiles.png`](evidence/18-revoked-entra-my-apps-no-tiles.png)           | After revocation (2026-12-22 rebuild): My Apps without the AWS and Google Cloud tiles                                                      |
| [`19-ai-agent-permission-tests.txt`](evidence/19-ai-agent-permission-tests.txt)                     | The four AI agent tests: MCP server log and Google Cloud audit log                                                                         |
| [`20-ai-agent-service-account-iam.txt`](evidence/20-ai-agent-service-account-iam.txt)               | Roles, conditions, and permissions of the `openvas-mcp` service account                                                                    |
| [`21-entra-ai-agent-permission-tests.txt`](evidence/21-entra-ai-agent-permission-tests.txt)         | The Entra audit agent's tests before and after the permission fix, and gate 13                                                             |
| [`22-gcp-vm-login-test-user.png`](evidence/22-gcp-vm-login-test-user.png)                           | The test user logged into the `entra-login-test` VM: `whoami`, `hostname`, `date -u` (2026-12-23, 20:03 UTC)                               |
| [`23-entra-signin-log-vm-login-mfa.png`](evidence/23-entra-signin-log-vm-login-mfa.png)             | Entra sign-in log for the VM login: multifactor authentication, success (20:02:36 UTC)                                                     |
| [`24-gcp-vm-login-rebuilt-user.png`](evidence/24-gcp-vm-login-rebuilt-user.png)                     | The rebuilt test user logged into the VM with its new Linux username (2026-12-27, 04:26 UTC); ID masked                                    |
| [`25-entra-my-apps-both-tiles.png`](evidence/25-entra-my-apps-both-tiles.png)                       | My Apps for the rebuilt test user, with the AWS and Google Cloud tiles (2026-12-29)                                                        |
| [`26-aws-access-portal-test-user.png`](evidence/26-aws-access-portal-test-user.png)                 | AWS access portal as the test user, with `BalericaBank-Operator` (2026-12-29)                                                              |
| [`26b-aws-ec2-console-test-user.png`](evidence/26b-aws-ec2-console-test-user.png)                   | AWS EC2 console as `BalericaBank-Operator`. "Access denied" is expected: the role has no CloudWatch or AWS Health permissions (2026-12-29) |
| [`27-gcp-console-test-user.png`](evidence/27-gcp-console-test-user.png)                             | Google Cloud console on `class-6-5-tiqs` as the federated test user (2026-12-29)                                                           |
| [`28-gcp-vm-ssh-shell-test-user.png`](evidence/28-gcp-vm-ssh-shell-test-user.png)                   | The test user in a shell on the `entra-login-test` VM (05:28 UTC on 2026-12-29)                                                            |
| [`29-aws-access-portal-added-user.png`](evidence/29-aws-access-portal-added-user.png)               | AWS access portal as the added user `jane.doe` (2026-12-29)                                                                                |
| [`30-gcp-console-added-user.png`](evidence/30-gcp-console-added-user.png)                           | Google Cloud console as the added user `jane.doe` (2026-12-29)                                                                             |
| [`31-revoked-added-user-jane-doe-pt1.png`](evidence/31-revoked-added-user-jane-doe-pt1.png)         | `jane.doe` after revocation: My Apps shows neither tile (2026-12-29)                                                                       |
| [`31-revoked-added-user-jane-doe-pt2.png`](evidence/31-revoked-added-user-jane-doe-pt2.png)         | `jane.doe` after revocation: Entra refuses the AWS sign-in (AADSTS50105, 06:12 UTC on 2026-12-29)                                          |
| [`31-revoked-added-user-jane-doe-pt3.png`](evidence/31-revoked-added-user-jane-doe-pt3.png)         | `jane.doe` after revocation: Entra refuses the Google Cloud sign-in (AADSTS50105, 06:13 UTC on 2026-12-29)                                 |
| [`32-revoked-my-apps-no-tiles.png`](evidence/32-revoked-my-apps-no-tiles.png)                       | The test user after revocation: My Apps shows neither tile (2026-12-29)                                                                    |
| [`33-revoked-gcp-signin-refused.png`](evidence/33-revoked-gcp-signin-refused.png)                   | The test user after revocation: Entra refuses the Google Cloud sign-in (AADSTS50105, 06:28 UTC on 2026-12-29)                              |
| [`34-revoked-aws-signin-refused.png`](evidence/34-revoked-aws-signin-refused.png)                   | The test user after revocation: Entra refuses the AWS sign-in (AADSTS50105, 06:27 UTC on 2026-12-29)                                       |

### **5.4 Final assessment**

**Everything is complete:** the homework, all three BAM challenges, and all 13 gates. The gate results are from the full deployment at 05:17 UTC on 2026-12-29; every check is in the [**gate report (PDF)**](reports/gate_report.pdf). Most gates pass only while the project is deployed; [**section 6**](#6-teardown) has the current state.

#### **5.4.1 Homework and BAM challenges**

| **Item**  | **Requirement**                           | **Result** | **Complete** | **Proof**                                                                                                                                                                                                                                      |
|-----------|-------------------------------------------|------------|--------------|------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| **HW 1**  | New user, not Chewbacca                   | Success    | Yes          | `entra-id-test-user`; evidence [**01**](evidence/01-stage1-verification.txt), [**05**](evidence/05-entra-my-apps-test-user.png)                                                                                                                |
| **HW 2**  | Enforce MFA                               | Success    | Yes          | Evidence [**12**](evidence/12-entra-signin-log-mfa.png), [**15**](evidence/15-entra-mfa-conditional-access-policy.png), [**23**](evidence/23-entra-signin-log-vm-login-mfa.png)                                                                |
| **HW 3**  | Log in to a server in another cloud       | Success    | Yes          | Google Cloud VM; evidence [**22**](evidence/22-gcp-vm-login-test-user.png), [**23**](evidence/23-entra-signin-log-vm-login-mfa.png), [**24**](evidence/24-gcp-vm-login-rebuilt-user.png), [**28**](evidence/28-gcp-vm-ssh-shell-test-user.png) |
| **BAM 1** | Create the user with Terraform            | Success    | Yes          | [**`terraform/4-entra-user.tf`**](terraform/4-entra-user.tf); evidence [**01**](evidence/01-stage1-verification.txt)                                                                                                                           |
| **BAM 2** | Permissions for AI agent service accounts | Success    | Yes          | Allowed and refused actions tested; evidence [**19**](evidence/19-ai-agent-permission-tests.txt), [**20**](evidence/20-ai-agent-service-account-iam.txt), [**21**](evidence/21-entra-ai-agent-permission-tests.txt)                            |
| **BAM 3** | Do BAM 2 in Terraform                     | Success    | Yes          | [**`terraform/11-ai-agent.tf`**](terraform/11-ai-agent.tf), [**`openvas/terraform/agents.tf`**](openvas/terraform/agents.tf), [**`openvas/terraform/iam.tf`**](openvas/terraform/iam.tf)                                                       |

#### **5.4.2 Gates**

| **Gate**  | **What it checks**                | **Result**   | **Checks passed** | **Complete** | **Evidence**                                                                                                                                                                                                  |
|-----------|-----------------------------------|--------------|-------------------|--------------|---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| **01**    | Tools and sign-in                 | PASS         | 10/10             | Yes          | [**Gate report**](reports/gate_report.pdf)                                                                                                                                                                    |
| **02**    | Terraform code and state          | PASS         | 3/3               | Yes          | [**01**](evidence/01-stage1-verification.txt), [**04**](evidence/04-revocation-and-restore.txt)                                                                                                               |
| **03**    | Entra user                        | PASS         | 4/4               | Yes          | [**01**](evidence/01-stage1-verification.txt), [**05**](evidence/05-entra-my-apps-test-user.png), [**25**](evidence/25-entra-my-apps-both-tiles.png)                                                          |
| **04**    | Entra group and membership        | PASS         | 4/4               | Yes          | [**01**](evidence/01-stage1-verification.txt), [**16**](evidence/16-entra-group-members.png)                                                                                                                  |
| **05**    | MFA policy and licensing          | PASS         | 7/7               | Yes          | [**01**](evidence/01-stage1-verification.txt), [**15**](evidence/15-entra-mfa-conditional-access-policy.png)                                                                                                  |
| **06**    | Google Cloud app in Entra         | PASS         | 10/10             | Yes          | [**01**](evidence/01-stage1-verification.txt), [**17**](evidence/17-entra-google-app-assignments.png)                                                                                                         |
| **07**    | Google Cloud workforce federation | PASS         | 10/10             | Yes          | [**01**](evidence/01-stage1-verification.txt), [**11**](evidence/11-gcp-console-class-6-5-tiqs.png), [**27**](evidence/27-gcp-console-test-user.png)                                                          |
| **08**    | AWS app assignment and SCIM       | PASS         | 5/5               | Yes          | [**02**](evidence/02-scim-and-stage2.txt), [**06**](evidence/06-aws-provision-on-demand-group.png)                                                                                                            |
| **09**    | AWS IAM Identity Center           | PASS         | 7/7               | Yes          | [**02**](evidence/02-scim-and-stage2.txt), [**10**](evidence/10-aws-access-portal-operator.png), [**26**](evidence/26-aws-access-portal-test-user.png), [**26b**](evidence/26b-aws-ec2-console-test-user.png) |
| **10**    | Sign-ins with MFA                 | PASS         | 2/2               | Yes          | [**03**](evidence/03-signin-results.txt), [**12**](evidence/12-entra-signin-log-mfa.png), [**23**](evidence/23-entra-signin-log-vm-login-mfa.png)                                                             |
| **11**    | Added users                       | PASS         | 2/2               | Yes          | [**Gate report**](reports/gate_report.pdf), [**29**](evidence/29-aws-access-portal-added-user.png), [**30**](evidence/30-gcp-console-added-user.png)                                                          |
| **12**    | Repository hygiene                | PASS         | 5/5               | Yes          | [**Gate report**](reports/gate_report.pdf)                                                                                                                                                                    |
| **13**    | AI agent identity                 | PASS         | 8/8               | Yes          | [**21**](evidence/21-entra-ai-agent-permission-tests.txt)                                                                                                                                                     |
| **Total** |                                   | **13 of 13** | **77/77**         | **Yes**      | [**Gate report**](reports/gate_report.pdf)                                                                                                                                                                    |

---

## **6. Teardown**

```bash
cd terraform
terraform destroy
```

- The Entra user goes to **Deleted users** for 30 days and can be restored there.
- Google Cloud keeps a deleted workforce pool for 30 days, and its ID cannot be reused during that time. To keep the pool through a teardown, or to restore and import it when rebuilding, see [**Runbook 12.2**](docs/RUNBOOK.md#122-tear-down-and-keep-the-workforce-pool) and [**section 3**](docs/RUNBOOK.md#3-prepare-a-rebuild-skip-on-a-first-deployment); section 3 also clears the disabled AWS user that would block the rebuilt one.
- Once the group leaves the AWS app, the next SCIM cycle disables the user in AWS.

Checks afterwards are in [**Runbook section 12**](docs/RUNBOOK.md#12-teardown).

**OpenVAS** (`openvas/`): check that no scan VM is left, empty the scans bucket, then `cd openvas/terraform && terraform destroy`. The commands are in [**Runbook section 13.7**](docs/RUNBOOK.md#137-teardown). It has its own state, so destroying it leaves everything above in place.

**Current state (2026-12-29, 15:30 UTC): everything is torn down.** The main deployment is torn down and its Terraform state is empty (about 06:58 UTC). The workforce pool and provider were deleted ([**Runbook 12.3**](docs/RUNBOOK.md#123-tear-down-everything)); Google keeps them for 30 days, so the next rebuild restores them first ([**Runbook 3**](docs/RUNBOOK.md#3-prepare-a-rebuild-skip-on-a-first-deployment)). OpenVAS is torn down too ([**Runbook 13.7**](docs/RUNBOOK.md#137-teardown)): 52 destroyed, state empty. Its empty project is kept for a redeploy.

**Last main deployment (2026-12-29, about 04:45 to 06:58 UTC):** AWS and Google Cloud sign-ins with MFA worked, all 13 gates passed (77 checks), the AI agent test passed, and the test user opened a shell on the server login test VM. Four users were added; one of them signed in to both clouds, and all four were removed again. After revocation, Entra refused new sign-ins to both clouds, for the added user (06:12 UTC) and for the test user (06:27 UTC). The teardown finished in one run: 22 destroyed.

**Last OpenVAS deployment (2026-12-29, about 07:05 to 15:30 UTC):** the scan of the lab's test target finished with 2 Low and 17 Log results and no High or Medium, and its VM deleted itself. All AI agent permission tests passed: the viewer could not start a scan, and the operator could scan only the allowed target and stop its own scan.

The runbook has the [**current status**](docs/RUNBOOK.md#current-status) at the top and every earlier deployment and teardown in its [**version history**](docs/RUNBOOK.md#16-version-history).

---

## **7. Lessons Learned**

### **7.1 What is relatable to the user or customer**

- **One group is one switch for both clouds.** Joining the group grants AWS and Google Cloud access; leaving it removes both. Offboarding happens in one place.
- **MFA is enforced by policy, not left to the user.** The Conditional Access policy requires it on every sign-in, and Entra makes the user register a method before anything opens.
- **Google Cloud does not need a second account.** Workforce Identity Federation trusts Entra directly, so there is no Google user to create, sync, or forget to delete.
- **Reuse beats rebuild.** The AWS connection from the earlier lab was reused as read-only data, so the new project adds access without risking the old one.

### **7.2 Struggles during the build**

| **Struggle**                                                                                                                                               | **Resolution**                                                                                                                                                                                                   |
|------------------------------------------------------------------------------------------------------------------------------------------------------------|------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| **The AWS account assignment needs a group that only SCIM can create**                                                                                     | Two stages: the `aws_group_synced` switch adds the assignment after the sync                                                                                                                                     |
| **A generated password ends up in Terraform state**                                                                                                        | State lives in a private, versioned bucket; the user must change the password at first sign-in, and Terraform ignores it afterwards                                                                              |
| **A portal change to group membership would be undone by the next apply**                                                                                  | The `user_in_group` switch makes revocation a Terraform change too                                                                                                                                               |
| **The personal Gmail account cannot see the Google Cloud organization**                                                                                    | Terraform runs with the organization admin's Application Default Credentials                                                                                                                                     |
| **The read-only AWS MCP identity is denied IAM Identity Center**                                                                                           | By design; Terraform reads Identity Center with the normal AWS admin credentials                                                                                                                                 |
| **An OIDC code flow would need a client secret in Entra and Google**                                                                                       | The ID-token flow needs no secret, so nothing secret is stored for the Google app                                                                                                                                |
| **SCIM failed to create the user in AWS: "The attribute name is required"**                                                                                | Terraform now sets a first and last name (`user_given_name`, `user_surname`) and `mail`                                                                                                                          |
| **Provision on demand takes one group with at most five members, and the azuread provider's resource cannot list members**                                 | A `terraform_data` step calls the Graph `provisionOnDemand` API with `az rest` for the group and its five added users                                                                                            |
| **Five more users would need five more P2 licenses for Conditional Access**                                                                                | The users were removed after the test; an empty username now means no user                                                                                                                                       |
| **A rebuild after `terraform destroy` failed: the workforce pool ID was still reserved, and `terraform import` stopped on "Invalid count argument"**       | Undeleted the pool and provider and adopted them with `import` blocks; the SCIM step's `count` now uses usernames (known at plan time) instead of object IDs                                                     |
| **The My Apps AWS tile failed: "Something doesn't compute"**                                                                                               | CloudTrail showed "invalid name id policy format"; the decoded SAML response had a persistent Name ID. Sign-in starts from the AWS access portal URL instead                                                     |
| **OpenVAS: the class's multi-cloud AWS folder still runs Greenbone's 15 containers as one ECS task (limit 10)**                                            | Use only the Google Cloud version, which runs the same stack with Docker Compose on a Compute Engine VM                                                                                                          |
| **OpenVAS: the deploy pipeline needs a `main` branch and a broad deploy identity, but this repo is public with one branch per lab**                        | Deploy from the lab computer: `apis.tf` replaces the bootstrap and `build-images.sh` replaces the image step                                                                                                     |
| **OpenVAS: the first scan VM's startup script failed with exit status 127 (files copied from Windows had CRLF line endings)**                              | Converted `openvas/` to LF; `terraform test` now fails if the startup script or `config/` templates contain `\r`                                                                                                 |
| **OpenVAS: the second scan VM deleted itself after 30 seconds; `docker compose up` failed with `dial tcp ...:443: i/o timeout` from Greenbone's registry** | Cloud NAT logs showed hundreds of `DROPPED` connections: the default 64 ports per VM ran out during parallel image pulls. Turned on dynamic port allocation (1,024 to 8,192 ports per VM); a plan test checks it |
| **OpenVAS: the third scan loaded all feeds (199,103 tests), then gvmd refused the target: `400 Error in host specification` for `10.60.0.10/32`**          | gvmd accepts IPv4 CIDR blocks only up to /30. The runner now sends single-address CIDRs as plain IPs (and a /31 as two addresses) before creating the target                                                     |
| **AI agent: Graph refused to let it read the MFA policy, although `Policy.Read.ConditionalAccess` was granted and gate 13 passed**                         | Microsoft's page for that call lists only `Policy.Read.All`; Terraform now grants that instead. Gate 13 compares permissions with the code, so only a live test (runbook 8.1) shows that they are enough         |
| **OpenVAS: the fourth scan VM deleted itself during image pulls: `failed to copy: read tcp ... read: connection timed out` (no NAT drops)**                | A download from Greenbone's registry stalled. `startup.sh` now runs `docker compose pull` up to 5 times (waits of 30 to 120 s; layers already downloaded are kept) before `docker compose up`                    |
| **OpenVAS: a firewall rule cannot combine a source service account with target tags**                                                                      | The test target gets its own service account with no roles, and the rule targets that account                                                                                                                    |

### **7.3 Saving money and teardown challenges**

- **Nothing in the Terraform state is billed.** Entra users, groups, apps, and assignments come with the tenant; AWS IAM Identity Center is free; Google Cloud does not charge for Workforce Identity Federation; role grants and the generated password cost nothing. The state file is a few kilobytes in the shared bucket.
- **Licensing is the real cost.** Conditional Access needs an Entra ID P1 or P2 license for each covered user. The tenant has one paid P2 license, so the five added users were removed after the test instead of buying five more.
- **The access itself can cost money.** `roles/editor` lets the user create billable Google Cloud resources, and `BalericaBank-Operator` can start the AWS lab's tagged instance. Setting `user_in_group = false` turns off both without deleting anything.
- **OpenVAS costs only while it runs.** The Cloud Run MCP server is about $0 when idle; each scan VM (e2-standard-4) runs for a few hours and deletes itself; Cloud NAT is about $1 a day while it exists; the e2-micro test target is in the free tier in us-central1. Scheduled scans are off and scans stop after 6 hours, so nothing runs up cost unattended.
- **Teardown challenge:** a deleted workforce pool reserves its ID for 30 days, so a quick rebuild must first restore and import the pool ([**Runbook section 3**](docs/RUNBOOK.md#3-prepare-a-rebuild-skip-on-a-first-deployment)).
- **Teardown challenge:** users deleted in Entra cannot be provisioned on demand, so their AWS users stay until the next SCIM cycle disables them.

---

## **8. References**

### **Microsoft Entra ID**

- [**Conditional Access: require MFA for all users**](https://learn.microsoft.com/en-us/entra/identity/conditional-access/policy-all-users-mfa-strength)
- [**What is automated app user provisioning (SCIM)?**](https://learn.microsoft.com/en-us/entra/identity/app-provisioning/user-provisioning)
- [**On-demand provisioning**](https://learn.microsoft.com/en-us/entra/identity/app-provisioning/provision-on-demand)
- [**Configure group claims for applications**](https://learn.microsoft.com/en-us/entra/identity/hybrid/connect/how-to-connect-fed-group-claims)
- [**Microsoft Graph: synchronizationJob provisionOnDemand**](https://learn.microsoft.com/en-us/graph/api/synchronization-synchronizationjob-provisionondemand)
- [**What is Conditional Access? (license requirements)**](https://learn.microsoft.com/en-us/entra/identity/conditional-access/overview)

### **AWS**

- [**AWS IAM Identity Center: SCIM provisioning**](https://docs.aws.amazon.com/singlesignon/latest/userguide/provision-automatically.html)
- [**AWS IAM Identity Center: Microsoft Entra ID as the identity source**](https://docs.aws.amazon.com/singlesignon/latest/userguide/idp-microsoft-entra.html)

### **Google Cloud**

- [**Configure Workforce Identity Federation with Microsoft Entra ID**](https://docs.cloud.google.com/iam/docs/workforce-sign-in-microsoft-entra-id)
- [**Best practices for Workforce Identity Federation**](https://docs.cloud.google.com/iam/docs/best-practices-workforce-identity-federation)
- [**Troubleshoot Workforce Identity Federation**](https://docs.cloud.google.com/iam/docs/troubleshooting-workforce-identity-federation)

### **OpenVAS**

- [**Greenbone Community Containers**](https://greenbone.github.io/docs/latest/22.4/container/)
- [**Cloud Run documentation**](https://cloud.google.com/run/docs)
- [**Limit a VM's run time (`max_run_duration`)**](https://cloud.google.com/compute/docs/instances/limit-vm-runtime)
- [**VPC firewall rules**](https://cloud.google.com/firewall/docs/firewalls)

### **Terraform**

- [**AzureAD provider**](https://registry.terraform.io/providers/hashicorp/azuread/latest/docs)
- [**AWS provider**](https://registry.terraform.io/providers/hashicorp/aws/latest/docs)
- [**Google provider**](https://registry.terraform.io/providers/hashicorp/google/latest/docs)
- [**Random provider**](https://registry.terraform.io/providers/hashicorp/random/latest/docs)
- [**The terraform_data resource**](https://developer.hashicorp.com/terraform/language/resources/terraform-data)
- [**GCS backend**](https://developer.hashicorp.com/terraform/language/backend/gcs)

### **Repositories**

- [**This repository: `class-7-5-azure-labs`**](https://github.com/tiqsclass6/class-7-5-azure-labs)
- [**`cross-cloud-iam-azure-to-aws-lab`**: the AWS connection this project reuses](https://github.com/tiqsclass6/class-7-5-azure-labs/tree/cross-cloud-iam-azure-to-aws-lab)
- [**`cross-cloud-iam-azure-to-gcp-lab`**: the earlier Entra to Google Cloud lab](https://github.com/tiqsclass6/class-7-5-azure-labs/tree/cross-cloud-iam-azure-to-gcp-lab)

---

## **9. Troubleshooting**

### **9.1 Symptoms and fixes**

| **Symptom**                                                                  | **Likely cause**                                                                                              | **Fix**                                                                                             |
|------------------------------------------------------------------------------|---------------------------------------------------------------------------------------------------------------|-----------------------------------------------------------------------------------------------------|
| **Stage 2 fails: group not found in the identity store**                     | SCIM has not copied the group to AWS yet                                                                      | **Provision on demand**, or wait for the next cycle                                                 |
| **Google console: 403 or "not authorized" after sign-in**                    | No `groups` claim in the token, or the role is not bound                                                      | Check the group is assigned to the Google app; use **Debug IdP token** on the provider              |
| **Google sign-in: AADSTS50105**                                              | The user is not in the group                                                                                  | Check `user_in_group = true`                                                                        |
| **Workforce pool creation: permission denied**                               | Application Default Credentials belong to the wrong account                                                   | `gcloud auth application-default login` as the organization admin                                   |
| **Plan: `allowed_account_ids` error**                                        | The AWS login is for another account                                                                          | Set `aws_profile`, or sign in to the lab account                                                    |
| **The user is blocked at sign-in**                                           | Another Conditional Access policy applies                                                                     | Entra **Sign-in logs** > the failed sign-in > **Conditional Access** tab                            |
| **SCIM: user `Failure`, "The attribute name is required"**                   | The user has no first or last name                                                                            | Set `user_given_name` and `user_surname`, apply, then provision on demand                           |
| **Apply: the SCIM step fails with `az: command not found` or a WSL message** | `bash` resolved to WSL, not Git Bash                                                                          | Run `terraform apply` in Git Bash                                                                   |
| **AWS: "Something doesn't compute" from the My Apps tile**                   | IdP-initiated sign-in gets a persistent Name ID                                                               | Start from `terraform output -raw aws_access_portal_url`                                            |
| **OpenVAS plan: "images_pushed = true needs runner_image_tag..."**           | The images were not built yet                                                                                 | Run `openvas/build-images.sh` first                                                                 |
| **OpenVAS: no scan heartbeat after 30 minutes**                              | The scan VM is still installing Docker or pulling images, or its startup script failed (see `scanctl serial`) | `openvas/scanctl serial <SCAN_ID>`; more in [**Runbook 13.8**](docs/RUNBOOK.md#138-troubleshooting) |

### **9.2 Commands used to troubleshoot**

Read-only. Each one checks one layer: Entra sign-in, SCIM, AWS, Google Cloud, or Terraform.

```bash
# Entra: sign-ins for the user, with the error code and the Conditional Access result
az rest --method get \
  --url "https://graph.microsoft.com/v1.0/auditLogs/signIns?\$filter=userPrincipalName eq 'entra-id-test-user@tiqs.net'&\$top=10" \
  --query "value[].{time:createdDateTime,app:appDisplayName,error:status.errorCode,ca:conditionalAccessStatus}" -o table

# SCIM: the AWS app's provisioning log
SP=$(az ad sp list --display-name "AWS IAM Identity Center (successor to AWS Single Sign-On)" --query "[0].id" -o tsv)
az rest --method get \
  --url "https://graph.microsoft.com/v1.0/auditLogs/provisioning?\$filter=servicePrincipal/id eq '$SP'&\$top=20" \
  --query "value[].{time:activityDateTime,who:sourceIdentity.displayName,action:provisioningAction,status:provisioningStatusInfo.status}" -o table

# AWS: is the user there, and how many members does the group have?
STORE_ID=$(aws sso-admin list-instances --query "Instances[0].IdentityStoreId" --output text)
aws identitystore list-users --identity-store-id "$STORE_ID" \
  --filters AttributePath=UserName,AttributeValue=entra-id-test-user@tiqs.net --query "Users[0].[UserName,Name.GivenName,Name.FamilyName]"
GROUP_AWS=$(aws identitystore get-group-id --identity-store-id "$STORE_ID" \
  --alternate-identifier '{"UniqueAttribute":{"AttributePath":"DisplayName","AttributeValue":"CrossCloud_EntraID_Users"}}' --query GroupId --output text)
aws identitystore list-group-memberships --identity-store-id "$STORE_ID" --group-id "$GROUP_AWS" --query "length(GroupMemberships)"

# AWS: console sign-ins (CloudTrail)
aws cloudtrail lookup-events --lookup-attributes AttributeKey=EventName,AttributeValue=ConsoleLogin \
  --max-results 10 --query "Events[].[EventTime,Username]" --output text

# Google Cloud: provider state and the project role for the workforce pool
gcloud iam workforce-pools providers describe entra-oidc --workforce-pool=entra-cross-cloud-pool --location=global --format="value(state)"
gcloud projects get-iam-policy class-6-5-tiqs --flatten="bindings[].members" \
  --filter="bindings.members:workforcePools" --format="table(bindings.role)"

# Terraform: does the deployment match the code?
cd terraform && terraform state list && terraform plan
```

The decoded SAML response (browser developer tools, the `SAMLResponse` form field) showed why the My Apps tile failed: a persistent Name ID instead of the email address. More cases: [**Runbook section 15**](docs/RUNBOOK.md#15-troubleshooting).

---

## **10. Author and Contributors**

| **Role**            | **Name**                                                    |
|---------------------|-------------------------------------------------------------|
| **Author**          | T.I.Q.S.                                                    |
| **Group Leader**    | John Sweeney                                                |
| **Group Name**      | JerMutants - Brotherhood of the Wolfpack                    |
| **Cloud Platforms** | Azure, AWS, Google Cloud                                    |
| **Project**         | Cross-Cloud IAM: One Entra ID User for AWS and Google Cloud |
| **Version**         | 1.13                                                        |
| **Last Updated**    | December 29, 2026                                           |

### **Version history**

| **Version** | **Date**   | **Changes**                                                                                                                                                                                                                                                                                                                                                                                              |
|-------------|------------|----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| **0.1**     | 2026-12-19 | Terraform for the user, MFA, Google workforce federation, and AWS access; validated and planned                                                                                                                                                                                                                                                                                                          |
| **0.2**     | 2026-12-19 | Runbook added; revocation switch `user_in_group`; README follows the lab template                                                                                                                                                                                                                                                                                                                        |
| **1.0**     | 2026-12-20 | Deployed and verified: both sign-ins with MFA, revocation, and restore; Artifacts section; user names and `mail` for SCIM                                                                                                                                                                                                                                                                                |
| **1.1**     | 2026-12-20 | Five added users (apply prompts) built, verified, and removed; README completed against the lab template: all files, all screenshots, troubleshooting commands, cost review                                                                                                                                                                                                                              |
| **1.2**     | 2026-12-20 | Gate checker (`python/gate_checker.py`, 12 gates, read-only) and offline tests                                                                                                                                                                                                                                                                                                                           |
| **1.3**     | 2026-12-20 | Gate checker scoreboard and JSON, text, and PDF reports; RECRUITER.md                                                                                                                                                                                                                                                                                                                                    |
| **1.4**     | 2026-12-21 | OpenVAS on Google Cloud (`openvas/`): Google Cloud parts of the class project, local deploy, lab-safe defaults, optional test target; runbook section 13                                                                                                                                                                                                                                                 |
| **1.5**     | 2026-12-21 | Code review fixes: gate 10 passes a revocation only on AADSTS50105; OpenVAS `scanctl mcp-user` stops on a failed read; unique scan IDs and create-only scan requests; scan VM bucket access split by prefix; load balancer waits for stage 2; offline Terraform plan tests                                                                                                                               |
| **1.6**     | 2026-12-22 | Rebuild after a destroy: workforce pool undeleted and imported; SCIM step `count` fixed for import; OpenVAS runbook creates its project and bills API calls to it                                                                                                                                                                                                                                        |
| **1.7**     | 2026-12-22 | Google app admin consent (fixes "Need admin approval"); gate 06 checks the tenant-wide consent grant (unit-tested); OpenVAS deployed, first full scan, torn down                                                                                                                                                                                                                                         |
| **1.8**     | 2026-12-22 | Animated SVG diagrams in the style of the earlier labs: full network architecture (`network-architecture.svg`), cross-cloud sign-in flow (`cross-cloud-iam-flow.svg`), and OpenVAS scan workflow (`openvas-scan-flow.svg`), all in `docs/images/`                                                                                                                                                        |
| **1.9**     | 2026-12-22 | AI agent service accounts (BAM 2 and 3): read-only Entra audit agent; MCP agents and tokens in Terraform; custom roles limited to scan VMs replace `roles/compute.instanceAdmin.v1`; the MCP server writes only scan requests; gate 13. Not deployed yet                                                                                                                                                 |
| **1.10**    | 2026-12-22 | AI agents deployed and tested on Google Cloud (evidence 19 and 20); MCP server fixes: Compute Engine calls, with tests against the real client library, and a longer startup limit                                                                                                                                                                                                                       |
| **1.11**    | 2026-12-23 | Entra AI audit agent deployed and tested live (evidence 21): `Policy.Read.All` replaces `Policy.Read.ConditionalAccess`, which Graph refused; second full OpenVAS scan finished, then torn down; gate 10 counts only the current user's sign-ins, not those of a deleted user with the same name; color-coded gate checker output                                                                        |
| **1.12**    | 2026-12-23 | Optional server login test (`vm_login_test`, off by default): a Google Cloud VM the Entra group can open a shell on through Identity-Aware Proxy and OS Login; runbook section 9. First login worked (evidence 22 and 23); VM deleted afterwards; final assessment (section 5.4); gate report PDF in Git                                                                                                 |
| **1.13**    | 2026-12-29 | Full end-to-end run of the runbook with four added users: 13 of 13 gates, sign-ins, server login, and revocation refused in both clouds (evidence 25 to 34); gate report PDF replaced with this run; the teardown 404 on the AI agent's secret is fixed; runbook corrected from the run; OpenVAS scan, AI agent tests, and teardown completed; runbook split into a current status and a version history |
