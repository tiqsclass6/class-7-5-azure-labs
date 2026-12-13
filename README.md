# **Balerica Bank: Cross-Cloud Workforce Identity and Tag-Based Authorization**

![AWS](https://img.shields.io/badge/AWS-IAM%20Identity%20Center-232F3E?style=for-the-badge&logo=amazonaws&logoColor=white)
![Microsoft Entra ID](https://img.shields.io/badge/Microsoft%20Entra%20ID-SAML%20%26%20SCIM-0078D4?style=for-the-badge&logo=microsoft&logoColor=white)
![Python](https://img.shields.io/badge/Python-stdlib%20only-3776AB?style=for-the-badge&logo=python&logoColor=white)
![Terraform](https://img.shields.io/badge/Terraform-1.10%2B-7B42BC?style=for-the-badge&logo=terraform&logoColor=white)
![Bash](https://img.shields.io/badge/Bash-scripts-4EAA25?style=for-the-badge&logo=gnubash&logoColor=white)
![SEIR-1](https://img.shields.io/badge/SEIR--1-Module%201-6E40C9?style=for-the-badge)
![Status](https://img.shields.io/badge/STATUS-GATES%2001--12%20COMPLETE-2EA44F?style=for-the-badge)

**What is this lab supposed to do?** Prove that a person's AWS access can be granted and revoked entirely from Microsoft Entra ID, with no change to the application server, its IAM role, or the AWS authorization policy. It also proves that authorization is decided per resource by tags, so the same user can operate one instance and be denied on another.

For a short, non-technical version, read the [**Executive Summary**](docs/EXECUTIVE_SUMMARY.md). Operational steps are in [**RUNBOOK.md**](docs/RUNBOOK.md), and a Terraform version of the lab is in [**terraform/**](terraform/README.md). This README explains the design, the evidence, and the results.

**Other labs in this repository:** each lab has its own branch. [**`lab-1`**](https://github.com/tiqsclass6/class-7-5-azure-labs/tree/lab-1), [**`sso-labs`**](https://github.com/tiqsclass6/class-7-5-azure-labs/tree/sso-labs), [**`cross-cloud-iam-azure-to-gcp-lab`**](https://github.com/tiqsclass6/class-7-5-azure-labs/tree/cross-cloud-iam-azure-to-gcp-lab).

![Network Diagram](docs/images/diagram.svg)

---

## **Table of Contents**

- [**1. Lab Overview**](#1-lab-overview)
- [**2. Lab Requirements**](#2-lab-requirements)
- [**3. Project Folder Structure**](#3-project-folder-structure)
- [**4. Steps Used to Complete This Lab**](#4-steps-used-to-complete-this-lab)
  - [**4.1 Sign in and set the variables**](#41-sign-in-and-set-the-variables)
  - [**4.2 Build the infrastructure (Gates 01, 02, 07, and 08)**](#42-build-the-infrastructure-gates-01-02-07-and-08)
  - [**4.3 Connect Entra ID to AWS (Gates 03 to 06, by hand)**](#43-connect-entra-id-to-aws-gates-03-to-06-by-hand)
  - [**4.4 Grant access (Gates 07 and 09)**](#44-grant-access-gates-07-and-09)
  - [**4.5 Test what is allowed and denied (Gates 10 and 11)**](#45-test-what-is-allowed-and-denied-gates-10-and-11)
  - [**4.6 Revoke access and prove it (Gate 12)**](#46-revoke-access-and-prove-it-gate-12)
  - [**4.7 Results by gate**](#47-results-by-gate)
- [**5. Artifacts and Screenshots**](#5-artifacts-and-screenshots)
  - [**5.1 Checker reports**](#51-checker-reports)
  - [**5.2 Key screenshots**](#52-key-screenshots)
    - [**Gate 01: Managed Microsoft AD**](#gate-01-managed-microsoft-ad)
    - [**Gate 02: domain join for BALBANK-APP01**](#gate-02-domain-join-for-balbank-app01)
    - [**Gate 03: IAM Identity Center organization instance**](#gate-03-iam-identity-center-organization-instance)
    - [**Gate 04: Entra gallery app for AWS IAM Identity Center**](#gate-04-entra-gallery-app-for-aws-iam-identity-center)
    - [**Gate 05: SAML federation**](#gate-05-saml-federation)
    - [**Gate 06: SCIM provisioning**](#gate-06-scim-provisioning)
    - [**Gate 07: groups and assignments**](#gate-07-groups-and-assignments)
    - [**Gate 08: resource tags and classification**](#gate-08-resource-tags-and-classification)
    - [**Gate 09: permission set and inline policy**](#gate-09-permission-set-and-inline-policy)
    - [**Gate 10: positive authorization test**](#gate-10-positive-authorization-test)
    - [**Gate 11: negative authorization test (control resource)**](#gate-11-negative-authorization-test-control-resource)
    - [**Gate 12: revocation proof in fresh sessions**](#gate-12-revocation-proof-in-fresh-sessions)
  - [**5.3 All evidence files**](#53-all-evidence-files)
- [**6. Teardown**](#6-teardown)
- [**7. Lessons Learned**](#7-lessons-learned)
  - [**7.1 What is relatable to the customer**](#71-what-is-relatable-to-the-customer)
  - [**7.2 Struggles during the lab**](#72-struggles-during-the-lab)
  - [**7.3 Saving money and teardown challenges**](#73-saving-money-and-teardown-challenges)
- [**8. References**](#8-references)
  - [**8.1 AWS documentation**](#81-aws-documentation)
  - [**8.2 Microsoft documentation**](#82-microsoft-documentation)
  - [**8.3 Terraform documentation**](#83-terraform-documentation)
  - [**8.4 Repositories and course material**](#84-repositories-and-course-material)
- [**9. Troubleshooting**](#9-troubleshooting)
  - [**9.1 Commands and checks that failed**](#91-commands-and-checks-that-failed)
  - [**9.2 Misconfigurations**](#92-misconfigurations)
  - [**9.3 Commands used to troubleshoot**](#93-commands-used-to-troubleshoot)
- [**10. Author and Contributors**](#10-author-and-contributors)

---

## **1. Lab Overview**

Balerica Bank runs a legacy Windows application, `BALBANK-APP01`, inside AWS. Its operators sign in through a corporate identity provider and should be able to start, stop, and reboot only the Balerica Bank instances.

The lab builds three separate identity planes and joins them with defined handoffs:

| **Plane**             | **Technology**                                     | **Role**                                     |
|-----------------------|----------------------------------------------------|----------------------------------------------|
| **Human identity**    | Microsoft Entra ID                                 | Authentication (SAML) and lifecycle (SCIM)   |
| **Workforce access**  | AWS IAM Identity Center                            | Permission sets and account assignments      |
| **Windows identity**  | AWS Managed Microsoft AD (`corp.balericabank.com`) | Kerberos and domain join for `BALBANK-APP01` |
| **Workload identity** | EC2 role `BalericaLegacyBankEC2Role`               | AWS API calls made by `BALBANK-APP01`        |

Access is decided like this:

```text
AUTHORIZED USER  +  AUTHORIZED RESOURCE   =  SUCCESS    (Gate 10)
AUTHORIZED USER  +  UNAUTHORIZED RESOURCE =  DENY       (Gate 11)
REMOVED FROM ENTRA GROUP                  =  NO ACCESS (Gate 12)
```

The gates build this in order:

```text
01 Managed AD       ──> 02 Domain join      ──> 03 Identity Center  ──> 04 Entra app        ──> 05 SAML             ──> 06 SCIM
                                                                                                                        │
                                                                                                                        ▼
12 Revocation       <── 11 Deny test        <── 10 Allow test       <── 09 Permission set   <── 08 Tags             <── 07 Groups
```

---

## **2. Lab Requirements**

| **Tool or service**                          | **Needed for**                | **Notes**                                                                                                    |
|----------------------------------------------|-------------------------------|--------------------------------------------------------------------------------------------------------------|
| **Terraform 1.10 or later**                  | Optional build                | AWS provider 6.x and AzureAD provider 3.x. Not applied yet; see [`terraform/README.md`](terraform/README.md) |
| **AWS account with Organizations access**    | Gates 01–12                   | Identity Center must be enabled as an **organization** instance                                              |
| **AWS Console**                              | Gates 01–03, 05, 06, 08–10    | Identity Center setup, SCIM, permission set, and screenshots                                                 |
| **Microsoft Entra ID tenant (admin rights)** | Gates 04–07, 10, 12           | Gallery app creation, groups, provisioning                                                                   |
| **Python 3 (standard library only)**         | Checkers                      | `python/Final_All_Gates_Checker.py` and `python/1-5GatesChecker.py`                                          |
| **AWS CLI v2**                               | Gates 02, 03, 08–12, checkers | Profiles use `aws sso login`                                                                                 |
| **Azure CLI**                                | Gates 04–07, 10, 12           | Graph access for groups and provisioning logs                                                                |
| **Git**                                      | Publishing the lab            | Branch `cross-cloud-iam-azure-to-aws-lab` holds only this lab                                                |
| **Bash (Git Bash on Windows is fine)**       | `scripts/`                    | `make` runs the scripts under bash                                                                           |
| **GNU make**                                 | Build, role, teardown, checks | `make help` lists every target                                                                               |
| **Web browser with a private window**        | Gates 05, 09, 10, 12          | Revocation tests must use fresh sessions                                                                     |
| **Secrets Manager secret**                   | Gate 01                       | `balerica/directory-admin-password` must exist before the build                                              |

---

## **3. Project Folder Structure**

Every file in the lab is listed. The files in `reports/` and `balerica-network.env` are generated on the lab computer and are not in the repository.

```text
balerica-bank/
├── docs/                                                                   Project documents
│   ├── EXECUTIVE_SUMMARY.md                                                One-page summary for non-technical readers
│   ├── RUNBOOK.md                                                          Step-by-step build, test, revocation, and teardown procedure
│   └── images/                                                             Images for the documents
│       ├── diagram.png                                                     Still version of the architecture diagram, for print and slides
│       └── diagram.svg                                                     Animated architecture diagram: access granted, then revoked
├── evidence/                                                               Per-gate screenshots, checker transcripts, and verification records
│   ├── gate01/                                                             Gate 01: Managed Microsoft AD
│   │   ├── gate01-directory-config.json                                    Directory settings recorded at build
│   │   ├── gate01-directory-enis.json                                      Network interfaces attached to the directory
│   │   ├── gate01-screenshot-1-directory-list-active.jpg                   Directory list showing Active
│   │   ├── gate01-screenshot-1b-directory-details.jpg                      Directory details
│   │   ├── gate01-screenshot-2-networking-status.jpg                       Directory networking status
│   │   └── gate01-screenshot-3-cli-output.png                              CLI output for the directory
│   ├── gate02/                                                             Gate 02: Domain join for BALBANK-APP01
│   │   ├── gate02-aws-verification.json                                    Gate 02 verification record
│   │   ├── gate02-dns-ldap-srv.png                                         DNS SRV records for LDAP
│   │   ├── gate02-kerberos-srv-port53.png                                  Kerberos SRV records and DNS port 53
│   │   ├── gate02-port53-dns1.png                                          Port 53 check to the first DNS server
│   │   ├── gate02-port53-dns2.png                                          Port 53 check to the second DNS server
│   │   ├── gate02-ports-88-389-445.png                                     Kerberos, LDAP, and SMB port checks
│   │   ├── gate02-screenshot-1-ec2-balbank-app01.jpg                       BALBANK-APP01 in the EC2 console
│   │   ├── gate02-screenshot-2-ssm-online.jpg                              SSM agent Online
│   │   ├── gate02-screenshot-5-nltest.png                                  nltest domain query
│   │   └── gate02-screenshot-session-domain-secure-channel.png             Secure channel check
│   ├── gate03/                                                             Gate 03: IAM Identity Center
│   │   ├── gate03-gate02-regression-domain-check.png                       Gate 02 domain check repeated for regression
│   │   ├── gate03-iam-identity-center-verification.json                    Gate 03 verification record
│   │   ├── gate03-screenshot-1-dashboard-enabled.jpg                       Identity Center dashboard enabled
│   │   ├── gate03-screenshot-2-organization-instance-settings.jpg          Organization instance settings
│   │   ├── gate03-screenshot-3-identity-source-portal-issuer.jpg           Identity source and portal issuer
│   │   └── gate03-screenshot-5-cli-output.png                              CLI output for the instance
│   ├── gate04/                                                             Gate 04: Entra gallery app
│   │   ├── gate04-entra-verification.json                                  Gate 04 verification record
│   │   ├── gate04-screenshot-1-enterprise-apps-list.jpg                    Enterprise apps list with the AWS app
│   │   ├── gate04-screenshot-1b-app-overview.jpg                           App overview with the full app name
│   │   ├── gate04-screenshot-2-enterprise-app-overview.jpg                 Enterprise app overview
│   │   ├── gate04-screenshot-3-4-saml-selected-basic-config.jpg            SAML selected and basic configuration
│   │   ├── gate04-screenshot-4-saml-certificates.jpg                       SAML signing certificates
│   │   ├── gate04-screenshot-5-graph-service-principal.png                 Graph service principal lookup
│   │   ├── gate04-screenshot-6-aws-identity-source.jpg                     Identity source in AWS
│   │   └── gate04-step27-balbank-app01-domain-check.png                    BALBANK-APP01 domain check
│   ├── gate05/                                                             Gate 05: SAML federation
│   │   ├── AWS IAM Identity Center (successor to AWS Single Sign-On).xml   SAML metadata export (tenant ID masked)
│   │   ├── gate05-part20-balbank-app01-secure-channel.png                  Secure channel check
│   │   ├── gate05-rebuild-screenshot-1-aws-sp-metadata.png                 AWS service provider metadata
│   │   ├── gate05-rebuild-screenshot-2-3-entra-basic-saml-and-claims.jpg   Entra basic SAML and claims
│   │   ├── gate05-rebuild-screenshot-4-entra-federation-metadata.jpg       Entra federation metadata
│   │   ├── gate05-rebuild-screenshot-5-aws-identity-source.jpg             AWS identity source after federation
│   │   ├── gate05-rebuild-screenshot-6-aws-portal-tiqs.png                 AWS access portal sign-in (rebuild)
│   │   ├── gate05-rebuild-screenshot-7-entra-signin-log.jpg                Entra sign-in log (rebuild)
│   │   ├── gate05-screenshot-6-aws-portal-authenticated.png                AWS access portal after sign-in
│   │   ├── gate05-screenshot-7-entra-signin-basic-info.png                 Entra sign-in basic information
│   │   ├── gate05-screenshot-7b-entra-signin-app-details.png               Entra sign-in app details
│   │   ├── gate05-screenshot-7c-entra-signin-user-agent.png                Entra sign-in user agent
│   │   └── gate05-verification.json                                        Gate 05 verification record
│   ├── gate06/                                                             Gate 06: SCIM provisioning
│   │   ├── gate06-screenshot-1-aws-automatic-provisioning.jpg              AWS provisioning method SCIM, Active
│   │   ├── gate06-screenshot-2-entra-provisioning-connection.jpg           Entra connection test (token hidden)
│   │   ├── gate06-screenshot-3-provisioning-scope.jpg                      Scope: assigned users and groups only
│   │   ├── gate06-screenshot-4-user-mapping.jpg                            User attribute mappings
│   │   ├── gate06-screenshot-5-group-mapping.jpg                           Group attribute mappings
│   │   ├── gate06-screenshot-6-entra-test-group.jpg                        Entra test group AWS_SCIM_Gate06
│   │   ├── gate06-screenshot-7a-provision-on-demand-steps-1-2.jpg          Provision on demand, steps 1-2
│   │   ├── gate06-screenshot-7b-provision-on-demand-steps-1-4.jpg          Provision on demand, steps 1-4
│   │   ├── gate06-screenshot-8-aws-identity-store-user.jpg                 Test user in Identity Center
│   │   ├── gate06-screenshot-8b-aws-users-created-by-scim.jpg              Users created by SCIM
│   │   ├── gate06-screenshot-9-aws-group-membership.jpg                    AWS_SCIM_Gate06 membership in AWS
│   │   ├── gate06-screenshot-10a-provisioning-logs-actions.jpg             Provisioning log actions
│   │   ├── gate06-screenshot-10b-provisioning-logs-status.jpg              Provisioning log status
│   │   └── gate06-verification.json                                        Gate 06 verification record
│   ├── gate07/                                                             Gate 07: Entra access groups
│   │   ├── gate07-screenshot-1-entra-groups.jpg                            Entra groups
│   │   ├── gate07-screenshot-2-operators-membership.jpg                    Operators group membership
│   │   ├── gate07-screenshot-3-app-assignments.jpg                         App assignments
│   │   ├── gate07-screenshot-4-direct-assignment-removed.jpg               Direct assignment removed
│   │   ├── gate07-screenshot-5-provisioning-success.jpg                    Provisioning success
│   │   ├── gate07-screenshot-6-aws-identity-store-groups.jpg               AWS identity store groups
│   │   ├── gate07-screenshot-7-aws-operators-membership.jpg                AWS Operators membership
│   │   ├── gate07-screenshot-8-aws-cli-verification.png                    CLI verification
│   │   └── gate07-verification.json                                        Gate 07 verification record
│   ├── gate08/                                                             Gate 08: Tagging and control resource
│   │   ├── gate08-control-resource-tags.txt                                Tags on NOT-BALERICA-TEST01 (text)
│   │   ├── gate08-screenshot-1-balbank-app01-tags.png                      BALBANK-APP01 tags
│   │   ├── gate08-screenshot-2-control-resource-tags.jpg                   NOT-BALERICA-TEST01 tags
│   │   ├── gate08-screenshot-3-cli-positive-resource.png                   CLI check on the Balerica resource
│   │   ├── gate08-screenshot-4-cli-negative-resource.png                   CLI check on the control resource
│   │   ├── gate08-screenshot-5-inventory.png                               Tagged inventory
│   │   ├── gate08-screenshot-5a-inventory-part1.png                        Inventory, part 1
│   │   ├── gate08-screenshot-5b-inventory-part2.png                        Inventory, part 2
│   │   ├── gate08-subnet-tags.txt                                          Subnet tags (text)
│   │   ├── gate08-terminated-instance-check.txt                            Check that the terminated instance is gone (text)
│   │   └── gate08-verification.json                                        Gate 08 verification record
│   ├── gate09/                                                             Gate 09: Permission set
│   │   ├── gate09-screenshot-1-permission-set.png                          Permission set details
│   │   ├── gate09-screenshot-2-inline-policy.png                           Inline policy
│   │   ├── gate09-screenshot-3-operators-group-assignment.png              Operators group assignment
│   │   ├── gate09-screenshot-4-provisioned-account.png                     Provisioned account
│   │   ├── gate09-screenshot-5-cli-describe-permission-set.png             CLI describe output
│   │   ├── gate09-screenshot-6-cli-account-assignments.png                 CLI account assignments
│   │   ├── gate09-screenshot-7-awsreservedsso-role.png                     Provisioned role
│   │   ├── gate09-screenshot-8-aws-access-portal-scim-test-user.png        Access portal for the test user
│   │   └── gate09-verification.json                                        Gate 09 verification record
│   ├── gate10/                                                             Gate 10: Positive authorization test
│   │   ├── gate10-screenshot-1-entra-operators-membership.png              Entra Operators membership
│   │   ├── gate10-screenshot-10-tags.png                                   Balerica tags after restart
│   │   ├── gate10-screenshot-2-aws-access-portal.png                       Access portal
│   │   ├── gate10-screenshot-3-console-federated-identity.png              Federated identity in the console
│   │   ├── gate10-screenshot-3-federated-cli-identity.png                  Federated identity in the CLI
│   │   ├── gate10-screenshot-4-discovery.png                               Discovery of both instances
│   │   ├── gate10-screenshot-5-dry-run.png                                 Positive dry-run results
│   │   ├── gate10-screenshot-6-stop.png                                    Stop test
│   │   ├── gate10-screenshot-6b-stopped-state.png                          Stopped state
│   │   ├── gate10-screenshot-7-start.png                                   Start test
│   │   ├── gate10-screenshot-8-ssm-health.png                              SSM health
│   │   ├── gate10-screenshot-9-domain-health.png                           Domain health
│   │   └── gate10-verification.json                                        Gate 10 verification record
│   ├── gate11/                                                             Gate 11: Negative authorization test
│   │   ├── gate11-denial-transcript.txt                                    Text record of the denial results
│   │   ├── gate11-denials-dryrun.png                                       Dry-run denials on the control resource
│   │   ├── gate11-stop-denial-real.png                                     Real stop attempt, denied
│   │   └── gate11-verification.json                                        Gate 11 verification record
│   └── gate12/                                                             Gate 12: Revocation
│       ├── gate12-rebuild-checker-before-revocation.txt                    First rebuild: checker before revocation
│       ├── gate12-rebuild-checker-after-revocation.txt                     First rebuild: checker after revocation
│       ├── gate12-rebuild-screenshot-3-entra-membership-removed.png        Entra membership removed
│       ├── gate12-rebuild-screenshot-4-scim-provisioning-log.png           SCIM provisioning log
│       ├── gate12-rebuild-screenshot-5-aws-operators-membership-empty.png  AWS Operators group empty
│       ├── gate12-rebuild-screenshot-5a-aws-user-disabled-still-member.png  User disabled but still a member
│       ├── gate12-rebuild-screenshot-7-permission-set-preserved.jpg        Permission set still exists
│       ├── gate12-rebuild-screenshot-8-account-assignment.jpg              Account assignment still exists
│       ├── gate12-rebuild-screenshot-9-fresh-portal-aadsts50105.png        Fresh browser sign-in, AADSTS50105
│       ├── gate12-rebuild-screenshot-10a-cli-login-refused.png             Fresh CLI sign-in refused
│       ├── gate12-rebuild-screenshot-10b-cli-logout-login.png              CLI logout and login attempt
│       ├── gate12-rebuild2-checker-after-revocation-with-domain.txt        Second rebuild: checker after revocation, with domain checks
│       ├── gate12-rebuild2-screenshot-6-operators-group-exists.jpg         Operators group still exists
│       ├── gate12-rebuild2-screenshot-10a-cli-login-refused.png            Fresh CLI sign-in refused
│       ├── gate12-rebuild2-screenshot-10b-cli-no-token.png                 CLI has no Operator token
│       ├── gate12-rebuild2-screenshot-11-balbank-app01-tags.jpg            BALBANK-APP01 tags unchanged
│       ├── gate12-rebuild2-screenshot-12-windows-domain-health.jpg         Domain membership and secure channel
│       ├── gate12-screenshot-browser-revoked.png                           Original build: fresh browser, no accounts
│       ├── gate12-screenshot-cli-revoked.png                               Original build: fresh CLI, ForbiddenException
│       └── gate12-verification.json                                        Gate 12 verification record
├── gates/                                                                  Lab gate documents
│   ├── gate01.md                                                           Gate 01: Managed Microsoft AD
│   ├── gate02.md                                                           Gate 02: Domain join
│   ├── gate03.md                                                           Gate 03: IAM Identity Center
│   ├── gate04.md                                                           Gate 04: Entra gallery app
│   ├── gate05.md                                                           Gate 05: SAML federation
│   ├── gate06.md                                                           Gate 06: SCIM provisioning
│   ├── gate07.md                                                           Gate 07: Entra access groups
│   ├── gate08.md                                                           Gate 08: Tagging
│   ├── gate09.md                                                           Gate 09: Permission set
│   ├── gate10.md                                                           Gate 10: Positive test
│   ├── gate11.md                                                           Gate 11: Negative test
│   ├── gate12.md                                                           Gate 12: Revocation
│   └── readme-lab-instructions.md                                          Canonical lab overview
├── policies/                                                               IAM and certificate documents used by the lab
│   ├── AWS IAM Identity Center (successor to AWS Single Sign-On).cer       Public certificate for the Identity Center SAML app
│   ├── balerica_operator_policy.json                                       Inline policy for BalericaBank-Operator
│   └── trust.json                                                          EC2 trust policy for the workload role
├── python/                                                                 Read-only checker programs (standard library only)
│   ├── tests/                                                              Offline unit tests for the checkers' decision logic
│   │   └── test_checker_logic.py                                           Policy, org instance, dry-run, and revocation cases
│   ├── 1-5GatesChecker.py                                                  Verifies Gates 01–05
│   └── Final_All_Gates_Checker.py                                          Verifies Gates 01–12
├── reports/                                                                Checker output (generated; ignored by git)
│   ├── balerica_all_gates_report.json                                      Output of Final_All_Gates_Checker.py
│   └── gates_1_5_report.json                                               Output of 1-5GatesChecker.py
├── scripts/                                                                Deployment, cleanup, and IAM scripts
│   ├── cleanup.sh                                                          Billing teardown (`make cleanup`); `--full` also removes the network and EC2 role (`make teardown`)
│   ├── deploy.sh                                                           Builds the lab infrastructure (`make deploy`)
│   └── iam_role.sh                                                         Workload role and instance profile (`make role`)
├── terraform/                                                              Terraform version of the lab (infrastructure)
│   ├── 0-authentication.tf                                                 Terraform and provider versions; AWS account check
│   ├── 1-backend.tf                                                        Local state for the infrastructure
│   ├── 2-variables.tf                                                      Account, region, network, directory, and role inputs
│   ├── 3-locals.tf                                                         Canonical and control tags; subnet layout
│   ├── 4-vpc.tf                                                            VPC and internet gateway
│   ├── 5-subnets.tf                                                        Nine subnets, three route tables, and the public route
│   ├── 6-nat.tf                                                            Regional NAT gateway and private routes
│   ├── 7-security-group.tf                                                 Security group and its rules
│   ├── 8-iam.tf                                                            EC2 role, SSM policies, and instance profile
│   ├── 9-directory.tf                                                      AWS Managed Microsoft AD (Gate 01)
│   ├── 10-compute.tf                                                       BALBANK-APP01 and NOT-BALERICA-TEST01 (Gates 02 and 08)
│   ├── 11-domain-join.tf                                                   Domain join through SSM (Gate 02)
│   ├── 12-outputs.tf                                                       Resource IDs and next steps
│   ├── README.md                                                           How to run it, what stays manual, and troubleshooting
│   ├── terraform.tfvars.example                                            Example inputs for the infrastructure
│   ├── identity/                                                           Identity side, with its own state
│   │   ├── 0-authentication.tf                                             AWS and Entra provider versions; account and tenant checks
│   │   ├── 1-backend.tf                                                    Local state for the identity side
│   │   ├── 2-variables.tf                                                  Account, tenant, app name, and stage switches
│   │   ├── 3-entra-groups.tf                                               Entra groups and their app assignment (Gate 07)
│   │   ├── 4-operator-access.tf                                            Operator permission set, policy, and assignment (Gate 09)
│   │   ├── 5-outputs.tf                                                    Group IDs and permission set ARN
│   │   └── terraform.tfvars.example                                        Example inputs for the identity side
│   └── scripts/                                                            Helper scripts
│       ├── preflight.sh                                                    Read-only checks before apply
│       └── post_apply.sh                                                   Sets the directory password and confirms the domain join
├── .gitattributes                                                          Keeps scripts and the Makefile in LF line endings on checkout
├── .gitignore                                                              Excludes secrets, generated reports, local state, and caches
├── balerica-network.env                                                    Network state written by scripts/deploy.sh (generated; ignored by git); after teardown only AWS_REGION and VPC_CIDR
├── CLAUDE.md                                                               Guidance for Claude Code working in this repository
├── Makefile                                                                deploy, role, cleanup, teardown, check, check-foundations, check-revoked, and test targets
└── README.md                                                               This document
```

Design rules that the files follow:

- **Read-only checkers.** The checkers never create, change, tag, start, stop, or delete resources. The only exception is a read-only PowerShell query over SSM for domain health. `MANUAL` means a person must verify something the tools cannot.
- **Evidence never holds secrets.** No passwords, SCIM tokens, access keys, session tokens, cookies, or private keys.
- **No personal details in published evidence.** Account IDs, role IDs that reveal the account ID, account names, personal email addresses, the Windows username and PC name, profile photos, and browser bookmarks are masked in screenshots, and tenant identifiers are blurred where an image shows them. Text records have the account ID, tenant ID, Azure admin sign-in name, personal email, and Windows username replaced with placeholders (section 5.3).

---

## **4. Steps Used to Complete This Lab**

The full procedure is in [**RUNBOOK.md**](docs/RUNBOOK.md), and each gate number in section 4.7 links to its detailed steps.

### **4.1 Sign in and set the variables**

```bash
aws sts get-caller-identity --profile <profile>
az account show --query '{tenant:tenantId, user:user.name}' -o table

export EXPECTED_ACCOUNT_ID=<12-digit-account-id>
export EXPECTED_TENANT_ID=<entra-tenant-id>
export AWS_REGION=us-east-1
```

### **4.2 Build the infrastructure (Gates 01, 02, 07, and 08)**

```bash
make deploy
```

This creates the network, the EC2 role, the Managed AD directory, the three Entra groups, both instances, the domain join, and the tags. The directory took about 31 to 35 minutes to become Active. If the run stops, fix the cause and run it again; it resumes at the first missing resource.

### **4.3 Connect Entra ID to AWS (Gates 03 to 06, by hand)**

1. Enable IAM Identity Center as an **organization** instance in `us-east-1`.
2. In Entra, add the gallery app "AWS IAM Identity Center" and select SAML.
3. Exchange the SAML metadata and change the AWS identity source to the external identity provider.
4. Turn on SCIM provisioning for assigned users and groups only. Enter the token by hand, and never save it.

### **4.4 Grant access (Gates 07 and 09)**

Assign the three groups to the Entra app, then add the test user to the Operators group:

```bash
TEST_USER_ID=$(az ad user show --id <test-user-upn> --query id -o tsv)
OPS_ID=$(az ad group show --group AWS_Balerica_Operators --query id -o tsv)
az ad group member add --group "$OPS_ID" --member-id "$TEST_USER_ID"
```

Create the permission set `BalericaBank-Operator` with a 1-hour session and the inline policy in [`policies/balerica_operator_policy.json`](policies/balerica_operator_policy.json), then assign it to `AWS_Balerica_Operators`. Replace `<AWS_ACCOUNT_ID>` with your account ID when you paste the policy, not in the file.

### **4.5 Test what is allowed and denied (Gates 10 and 11)**

```bash
aws configure sso --profile balerica-operator   # first time only
aws sso login --profile balerica-operator
make check USER_UPN=<test-user-upn> OPERATOR_PROFILE=balerica-operator
```

The checker uses dry-runs only. For Gate 10, the real stop, start, and reboot of `BALBANK-APP01` were run by hand.

### **4.6 Revoke access and prove it (Gate 12)**

```bash
az ad group member remove --group "$OPS_ID" --member-id "$TEST_USER_ID"
aws sso logout --profile balerica-operator
make check-revoked USER_UPN=<test-user-upn> OPERATOR_PROFILE=balerica-operator
```

Wait for SCIM to remove the AWS membership before the check, then sign in again from a new private browser window and a new CLI login. Both must be refused.

### **4.7 Results by gate**

| **Gate**                  | **Title**            | **What was built**                                                                                                                            | **Result**                                |
|---------------------------|----------------------|-----------------------------------------------------------------------------------------------------------------------------------------------|-------------------------------------------|
| [**01**](gates/gate01.md) | Managed Microsoft AD | `corp.balericabank.com` directory in private subnets                                                                                          | Active                                    |
| [**02**](gates/gate02.md) | Domain join          | `BALBANK-APP01` joined over SSM; EC2 role with SSM policies                                                                                   | Secure channel verified                   |
| [**03**](gates/gate03.md) | IAM Identity Center  | Organization instance, identity source set to external IdP                                                                                    | Enabled                                   |
| [**04**](gates/gate04.md) | Entra gallery app    | "AWS IAM Identity Center" app, SAML selected                                                                                                  | Created                                   |
| [**05**](gates/gate05.md) | SAML federation      | Entra sign-in to the AWS access portal                                                                                                        | Verified                                  |
| [**06**](gates/gate06.md) | SCIM provisioning    | Entra provisions users and groups to Identity Center                                                                                          | Provisioning succeeds                     |
| [**07**](gates/gate07.md) | Entra access groups  | `AWS_Balerica_ReadOnly`, `_Operators`, `_Admins`                                                                                              | Groups and memberships verified           |
| [**08**](gates/gate08.md) | Tagging              | `Project=BalericaBank`, `Environment=SEIR`, `Application=BalericaLegacyBank`; control instance `NOT-BALERICA-TEST01` (`Project=OtherProject`) | Tags verified                             |
| [**09**](gates/gate09.md) | Permission set       | `BalericaBank-Operator` (1 hour session), tag-conditioned EC2 start/stop/reboot                                                               | 24 of 24 criteria pass                    |
| [**10**](gates/gate10.md) | Positive test        | Operator starts, stops, and reboots `BALBANK-APP01`                                                                                           | Passes, including stopped state           |
| [**11**](gates/gate11.md) | Negative test        | Same operator denied on `NOT-BALERICA-TEST01`                                                                                                 | Denied; control unchanged                 |
| [**12**](gates/gate12.md) | Revocation           | Test user removed from `AWS_Balerica_Operators` in Entra; SCIM removes the AWS membership                                                     | Revoked in fresh browser and CLI sessions |

Result counts such as "24 of 24 criteria" come from the Success Criteria checklist at the end of each gate document, as recorded in that gate's `gateNN-verification.json`. Gate 09 has 24 criteria, three of them explanations a person confirms. The checker counts in section 5.1 measure something else: for Gate 09, its 21 `PASS` results are automated checks that only partly overlap the checklist.

---

## **5. Artifacts and Screenshots**

"Show your work": every gate has a JSON verification record in `evidence/gateNN/`. The screenshots below are the key artifacts. Full listings are in section 5.3. The evidence covers the screenshot lists in the gate documents for Gates 01–12, and every image and text record was reviewed and masked by 2026-12-13, before the repository was made public (section 5.3).

Screenshots are named `gateNN-screenshot-<N><letter>-<description>`, where `N` is the "Screenshot N" number in the gate document and a letter marks a second view of the same item. Files from the original build have no prefix. `gateNN-rebuild-…` files come from the first rebuild, and `gateNN-rebuild2-…` files from the second (both on 2026-12-05 UTC). Checker output is kept as `.txt` transcripts. How to capture and mask evidence, and which items need the running lab, is in [**RUNBOOK.md, section 8.1**](docs/RUNBOOK.md#81-evidence-capture-before-teardown).

### **5.1 Checker reports**

The two checkers write JSON reports to `reports/`. The lab was rebuilt three times with `make deploy`, twice on 2026-12-05 (UTC) and once on 2026-12-12, each time recreating the network, directory, and instances. The first three tables come from the first rebuild, and the last one from the second. The third rebuild matched the before-revocation table. The full reports are not published here, because they contain account, tenant, and user identifiers. `reports/` is excluded by `.gitignore`.

**1-5GatesChecker.py (Gates 01–05)** (`reports/gates_1_5_report.json`, kept on the lab computer only), generated 2026-12-05 02:10 UTC on the first rebuild. This checker always skips the Gate 02 Windows checks.

| **Gate**    | **PASS** | **FAIL** | **ERROR** | **MANUAL** |
|-------------|----------|----------|-----------|------------|
| **Gate 01** | 11       | 0        | 0         | 0          |
| **Gate 02** | 8        | 0        | 0         | 1          |
| **Gate 03** | 9        | 0        | 0         | 1          |
| **Gate 04** | 5        | 0        | 0         | 1          |
| **Gate 05** | 8        | 0        | 0         | 4          |
| **Total**   | 41       | 0        | 0         | 7          |

**Final_All_Gates_Checker.py before revocation** (`make check`, exit 0). Gates 10 and 11 ran the Operator dry-runs.

| **Gate**    | **PASS** | **FAIL** | **ERROR** | **MANUAL** |
|-------------|----------|----------|-----------|------------|
| **Gate 01** | 11       | 0        | 0         | 0          |
| **Gate 02** | 11       | 0        | 0         | 0          |
| **Gate 03** | 9        | 0        | 0         | 1          |
| **Gate 04** | 5        | 0        | 0         | 1          |
| **Gate 05** | 8        | 0        | 0         | 4          |
| **Gate 06** | 2        | 0        | 0         | 1          |
| **Gate 07** | 18       | 0        | 0         | 0          |
| **Gate 08** | 10       | 0        | 0         | 1          |
| **Gate 09** | 21       | 0        | 0         | 0          |
| **Gate 10** | 4        | 0        | 0         | 1          |
| **Gate 11** | 6        | 0        | 0         | 0          |
| **Gate 12** | 0        | 0        | 0         | 1          |
| **Total**   | 105      | 0        | 0         | 10         |

**Final_All_Gates_Checker.py after revocation, first rebuild** (`make check-revoked`, exit 0). `make check-revoked` passes `--skip-remote-windows`, so the Gate 02 domain checks are `MANUAL`.

| **Gate**    | **PASS** | **FAIL** | **ERROR** | **MANUAL** |
|-------------|----------|----------|-----------|------------|
| **Gate 01** | 11       | 0        | 0         | 0          |
| **Gate 02** | 8        | 0        | 0         | 1          |
| **Gate 03** | 9        | 0        | 0         | 1          |
| **Gate 04** | 5        | 0        | 0         | 1          |
| **Gate 05** | 7        | 0        | 0         | 5          |
| **Gate 06** | 2        | 0        | 0         | 1          |
| **Gate 07** | 18       | 0        | 0         | 0          |
| **Gate 08** | 10       | 0        | 0         | 1          |
| **Gate 09** | 21       | 0        | 0         | 0          |
| **Gate 10** | 0        | 0        | 0         | 1          |
| **Gate 11** | 0        | 0        | 0         | 1          |
| **Gate 12** | 3        | 0        | 0         | 1          |
| **Total**   | 94       | 0        | 0         | 13         |

**Second rebuild.** `make check` matched the first rebuild exactly: 105 PASS, 0 FAIL, 0 ERROR, 10 MANUAL, exit 0. The first `make check-revoked` after removing the user returned 100 PASS and 1 FAIL: Gate 10 failed because the Operator session from before the removal was still cached and still worked. After `aws sso logout --profile balerica-operator`, the fresh login was refused. The checker was then run directly with `--expect-revoked` and without `--skip-remote-windows`, so the Gate 02 domain checks ran over SSM while the user was revoked.

**Final_All_Gates_Checker.py after revocation, second rebuild** (direct run, exit 0), generated 2026-12-05 05:39 UTC with `--expect-revoked` and the Windows checks on. A later run has since overwritten the JSON, so the published record is the transcript, [**gate12-rebuild2-checker-after-revocation-with-domain.txt**](evidence/gate12/gate12-rebuild2-checker-after-revocation-with-domain.txt).

| **Gate**    | **PASS** | **FAIL** | **ERROR** | **MANUAL** |
|-------------|----------|----------|-----------|------------|
| **Gate 01** | 11       | 0        | 0         | 0          |
| **Gate 02** | 11       | 0        | 0         | 0          |
| **Gate 03** | 9        | 0        | 0         | 1          |
| **Gate 04** | 5        | 0        | 0         | 1          |
| **Gate 05** | 7        | 0        | 0         | 5          |
| **Gate 06** | 2        | 0        | 0         | 1          |
| **Gate 07** | 18       | 0        | 0         | 0          |
| **Gate 08** | 10       | 0        | 0         | 1          |
| **Gate 09** | 21       | 0        | 0         | 0          |
| **Gate 10** | 0        | 0        | 0         | 1          |
| **Gate 11** | 0        | 0        | 0         | 1          |
| **Gate 12** | 3        | 0        | 0         | 1          |
| **Total**   | 97       | 0        | 0         | 12         |

**Result by gate (second rebuild, after revocation).** Every gate has 0 `FAIL` and 0 `ERROR`, so all twelve pass. Gates 10 and 11 show 0 `PASS` in this report because it ran after revocation: the removed user cannot get Operator credentials, so the dry-runs cannot run. Their passing results come from the run before revocation (`make check`: Gate 10 had 4 `PASS`, Gate 11 had 6). Each checker run overwrites the JSON, so that run is recorded in [**gate12-rebuild-checker-before-revocation.txt**](evidence/gate12/gate12-rebuild-checker-before-revocation.txt) (same counts, first rebuild) and in the Gate 10 and Gate 11 verification records.

**Third rebuild (2026-12-12).** `make check` returned 105 PASS, 0 FAIL, 0 ERROR, 10 MANUAL, exit 0, with the same count in every gate as the before-revocation table above. The report, generated 21:50 UTC, is the one now in `reports/balerica_all_gates_report.json`, which stays on the lab computer because it holds real account IDs. Revocation was not repeated on this build, and no new evidence files were captured.

**Checks marked `MANUAL` in the after-revocation runs, and the evidence for each**

| **Gate**    | **Check that needs a person to verify**                                                           | **Evidence**                                                                                       |
|-------------|---------------------------------------------------------------------------------------------------|----------------------------------------------------------------------------------------------------|
| **Gate 02** | Windows domain/trust verification (only with `--skip-remote-windows`, as in `make check-revoked`) | Passed in the second-rebuild run; Gate 12 screenshot 12 (`gate12-rebuild2-screenshot-12-…`)        |
| **Gate 03** | AWS access portal URL                                                                             | Gate 03 screenshot 3; Gate 06 screenshot 1                                                         |
| **Gate 04** | SCIM provisioning not required yet                                                                | Gate order and dated Gate 04 and 05 evidence                                                       |
| **Gate 05** | Test user assigned to Entra enterprise app via group                                              | Removed by Gate 12 by design; passed before revocation                                             |
| **Gate 05** | AWS identity source = External identity provider                                                  | Gate 05 screenshot 5; Gate 06 screenshot 1                                                         |
| **Gate 05** | Provisioning remains manual before Gate 06                                                        | Gate 04 screenshot 6 (provisioning method Direct, before SCIM)                                     |
| **Gate 05** | Entra sign-in evidence                                                                            | Gate 05 screenshots 7 to 7c; the checker's Graph query times out after 30 s                        |
| **Gate 05** | SP-initiated SAML authentication                                                                  | Gate 05 screenshot 6 (access portal after sign-in)                                                 |
| **Gate 06** | SCIM endpoint/token handling                                                                      | Gate 06 screenshot 2 (connection test, token hidden)                                               |
| **Gate 08** | Shared-resource ownership review                                                                  | `gate08-subnet-tags.txt`                                                                           |
| **Gate 10** | Federated Operator CLI session                                                                    | Refused fresh sign-ins: Gate 12 screenshots 9, 10a, 10b                                            |
| **Gate 11** | Negative dry-runs (no Operator session after revocation)                                          | Same as Gate 10; denials recorded before revocation in `gate11-denial-transcript.txt`              |
| **Gate 12** | Fresh-session access-off proof                                                                    | AADSTS50105 (`gate12-rebuild-screenshot-9-…`), CLI refusal and no-token screenshots                |

A `MANUAL` result is deliberate. The check needs a person to verify it, because the tools cannot verify it read-only. Exit code 0 means no `FAIL` or `ERROR`. Exit code 2 means at least one `FAIL` or `ERROR`.

### **5.2 Key screenshots**

#### **Gate 01: Managed Microsoft AD**

![Directory list showing corp.balericabank.com as Active](evidence/gate01/gate01-screenshot-1-directory-list-active.jpg)

![Directory details: Standard edition, NetBIOS BALBANK](evidence/gate01/gate01-screenshot-1b-directory-details.jpg)

![Directory networking status in two availability zones](evidence/gate01/gate01-screenshot-2-networking-status.jpg)

![CLI confirmation of the directory settings](evidence/gate01/gate01-screenshot-3-cli-output.png)

#### **Gate 02: domain join for BALBANK-APP01**

![BALBANK-APP01 instance summary (instance ARN blurred)](evidence/gate02/gate02-screenshot-1-ec2-balbank-app01.jpg)

![Managed node online in Systems Manager](evidence/gate02/gate02-screenshot-2-ssm-online.jpg)

![Domain controller located with nltest](evidence/gate02/gate02-screenshot-5-nltest.png)

![Secure channel to the domain is good](evidence/gate02/gate02-screenshot-session-domain-secure-channel.png)

![DNS and LDAP SRV records resolve](evidence/gate02/gate02-dns-ldap-srv.png)

![Kerberos SRV records and DNS port check](evidence/gate02/gate02-kerberos-srv-port53.png)

![Ports 88, 389, and 445 reachable from the app host](evidence/gate02/gate02-ports-88-389-445.png)

#### **Gate 03: IAM Identity Center organization instance**

![Dashboard after the organization instance was created](evidence/gate03/gate03-screenshot-1-dashboard-enabled.jpg)

![Organization instance settings](evidence/gate03/gate03-screenshot-2-organization-instance-settings.jpg)

![Identity source and access portal URLs](evidence/gate03/gate03-screenshot-3-identity-source-portal-issuer.jpg)

![Identity Center instance details (owner account blurred)](evidence/gate03/gate03-screenshot-5-cli-output.png)

![Domain check after enabling Identity Center](evidence/gate03/gate03-gate02-regression-domain-check.png)

#### **Gate 04: Entra gallery app for AWS IAM Identity Center**

![Enterprise apps list with the AWS IAM Identity Center app](evidence/gate04/gate04-screenshot-1-enterprise-apps-list.jpg)

![Enterprise application overview](evidence/gate04/gate04-screenshot-2-enterprise-app-overview.jpg)

![SAML selected, basic configuration not yet complete](evidence/gate04/gate04-screenshot-3-4-saml-selected-basic-config.jpg)

![SAML certificates and metadata URLs (tenant values blurred)](evidence/gate04/gate04-screenshot-4-saml-certificates.jpg)

![AWS identity source settings](evidence/gate04/gate04-screenshot-6-aws-identity-source.jpg)

![Service principal lookup (user path blurred)](evidence/gate04/gate04-screenshot-5-graph-service-principal.png)

![BALBANK-APP01 domain check](evidence/gate04/gate04-step27-balbank-app01-domain-check.png)

#### **Gate 05: SAML federation**

![Secure channel check on BALBANK-APP01](evidence/gate05/gate05-part20-balbank-app01-secure-channel.png)

![AWS service provider metadata](evidence/gate05/gate05-rebuild-screenshot-1-aws-sp-metadata.png)

![Entra federation metadata (tenant value blurred)](evidence/gate05/gate05-rebuild-screenshot-4-entra-federation-metadata.jpg)

![Identity source changed to external identity provider](evidence/gate05/gate05-rebuild-screenshot-5-aws-identity-source.jpg)

![Access portal after federated sign-in](evidence/gate05/gate05-screenshot-6-aws-portal-authenticated.png)

#### **Gate 06: SCIM provisioning**

![AWS automatic provisioning: method SCIM, status Active](evidence/gate06/gate06-screenshot-1-aws-automatic-provisioning.jpg)

![Provisioning scope: assigned users and groups only (notification email blurred)](evidence/gate06/gate06-screenshot-3-provisioning-scope.jpg)

![Test group and its member synchronized into IAM Identity Center](evidence/gate06/gate06-screenshot-9-aws-group-membership.jpg)

![Provisioning log: user and group created, then updated](evidence/gate06/gate06-screenshot-10b-provisioning-logs-status.jpg)

#### **Gate 07: groups and assignments**

![Balerica groups in Entra (unrelated group names and object IDs blurred)](evidence/gate07/gate07-screenshot-1-entra-groups.jpg)

![Balerica groups assigned to the Entra app](evidence/gate07/gate07-screenshot-3-app-assignments.jpg)

![AWS_Balerica_Operators members in Entra (names blurred)](evidence/gate07/gate07-screenshot-2-operators-membership.jpg)

![Groups synchronized into IAM Identity Center](evidence/gate07/gate07-screenshot-6-aws-identity-store-groups.jpg)

![AWS_Balerica_Operators members in IAM Identity Center (names blurred)](evidence/gate07/gate07-screenshot-7-aws-operators-membership.jpg)

#### **Gate 08: resource tags and classification**

![BALBANK-APP01 tags](evidence/gate08/gate08-screenshot-1-balbank-app01-tags.png)

![NOT-BALERICA-TEST01 tags: Project=OtherProject (instance ARN blurred)](evidence/gate08/gate08-screenshot-2-control-resource-tags.jpg)

![CLI check of the positive resource tags](evidence/gate08/gate08-screenshot-3-cli-positive-resource.png)

![CLI check of the control resource tags](evidence/gate08/gate08-screenshot-4-cli-negative-resource.png)

#### **Gate 09: permission set and inline policy**

![Permission set BalericaBank-Operator](evidence/gate09/gate09-screenshot-1-permission-set.png)

![Inline policy with tag conditions](evidence/gate09/gate09-screenshot-2-inline-policy.png)

#### **Gate 10: positive authorization test**

![AWS access portal showing the account and permission set](evidence/gate10/gate10-screenshot-2-aws-access-portal.png)

![Control instance stopped after the Operator stop test](evidence/gate10/gate10-screenshot-6b-stopped-state.png)

![Balerica tags confirmed after restart](evidence/gate10/gate10-screenshot-10-tags.png)

#### **Gate 11: negative authorization test (control resource)**

![Dry-run denials on NOT-BALERICA-TEST01](evidence/gate11/gate11-denials-dryrun.png)

![Real stop attempt denied; control stayed stopped](evidence/gate11/gate11-stop-denial-real.png)

#### **Gate 12: revocation proof in fresh sessions**

![Fresh InPrivate browser sign-in shows no AWS accounts](evidence/gate12/gate12-screenshot-browser-revoked.png)

![Fresh CLI sign-in gets ForbiddenException: No access](evidence/gate12/gate12-screenshot-cli-revoked.png)

Rebuilt lab:

![Fresh browser sign-in refused by Entra with AADSTS50105 (bookmarks blurred)](evidence/gate12/gate12-rebuild-screenshot-9-fresh-portal-aadsts50105.png)

![AWS_Balerica_Operators still exists, with no members](evidence/gate12/gate12-rebuild2-screenshot-6-operators-group-exists.jpg)

![BALBANK-APP01 still joined to corp.balericabank.com with a good secure channel after revocation](evidence/gate12/gate12-rebuild2-screenshot-12-windows-domain-health.jpg)

### **5.3 All evidence files**

| **Gate** | **Images**                                                                                                                                                                                                                                                                                                     | **Text and JSON records**                                                                                                                                                                                                                                                                                                                                                                                                                            |
|----------|----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| **01**   | `gate01-screenshot-1-directory-list-active.jpg`, `-1b-directory-details.jpg`, `-2-networking-status.jpg`, `gate01-screenshot-3-cli-output.png`                                                                                                                                                                 | [**gate01-directory-config.json**](evidence/gate01/gate01-directory-config.json), [**gate01-directory-enis.json**](evidence/gate01/gate01-directory-enis.json)                                                                                                                                                                                                                                                                                       |
| **02**   | `gate02-screenshot-1-ec2-balbank-app01.jpg`, `-2-ssm-online.jpg`, `-5-nltest.png`, `gate02-screenshot-session-domain-secure-channel.png`, DNS and port checks (`gate02-dns-ldap-srv.png`, `gate02-kerberos-srv-port53.png`, `gate02-port53-dns1.png`, `gate02-port53-dns2.png`, `gate02-ports-88-389-445.png`) | [**gate02-aws-verification.json**](evidence/gate02/gate02-aws-verification.json)                                                                                                                                                                                                                                                                                                                                                                     |
| **03**   | `gate03-screenshot-1-dashboard-enabled.jpg`, `-2-organization-instance-settings.jpg`, `-3-identity-source-portal-issuer.jpg`, `gate03-screenshot-5-cli-output.png`, `gate03-gate02-regression-domain-check.png`                                                                                                | [**gate03-iam-identity-center-verification.json**](evidence/gate03/gate03-iam-identity-center-verification.json)                                                                                                                                                                                                                                                                                                                                     |
| **04**   | `gate04-screenshot-1-enterprise-apps-list.jpg`, `-1b-app-overview.jpg`, `gate04-screenshot-2-enterprise-app-overview.jpg`, `-3-4-saml-selected-basic-config.jpg`, `-4-saml-certificates.jpg`, `-5-graph-service-principal.png`, `-6-aws-identity-source.jpg`, `gate04-step27-balbank-app01-domain-check.png`   | [**gate04-entra-verification.json**](evidence/gate04/gate04-entra-verification.json)                                                                                                                                                                                                                                                                                                                                                                 |
| **05**   | `gate05-rebuild-screenshot-1-aws-sp-metadata.png` through `-5-aws-identity-source.jpg`, `gate05-screenshot-6-aws-portal-authenticated.png`, `gate05-screenshot-7*` sign-in detail images, `gate05-part20-balbank-app01-secure-channel.png`                                                                     | [**gate05-verification.json**](evidence/gate05/gate05-verification.json)                                                                                                                                                                                                                                                                                                                                                                             |
| **06**   | `gate06-screenshot-1-aws-automatic-provisioning.jpg` through `-10b-provisioning-logs-status.jpg` (AWS provisioning, Entra connection, scope, user and group mappings, test group, provision on demand, Identity Center user and group, provisioning logs)                                                      | [**gate06-verification.json**](evidence/gate06/gate06-verification.json)                                                                                                                                                                                                                                                                                                                                                                             |
| **07**   | `gate07-screenshot-1-entra-groups.jpg` through `-7-aws-operators-membership.jpg`, `gate07-screenshot-8-aws-cli-verification.png`                                                                                                                                                                               | [**gate07-verification.json**](evidence/gate07/gate07-verification.json)                                                                                                                                                                                                                                                                                                                                                                             |
| **08**   | `gate08-screenshot-1-balbank-app01-tags.png`, `-2-control-resource-tags.jpg`, `-3-cli-positive-resource.png`, `-4-cli-negative-resource.png`, `-5-inventory.png`, `-5a-inventory-part1.png`, `-5b-inventory-part2.png`                                                                                         | [**gate08-verification.json**](evidence/gate08/gate08-verification.json), [**gate08-control-resource-tags.txt**](evidence/gate08/gate08-control-resource-tags.txt), [**gate08-subnet-tags.txt**](evidence/gate08/gate08-subnet-tags.txt), [**gate08-terminated-instance-check.txt**](evidence/gate08/gate08-terminated-instance-check.txt)                                                                                                           |
| **09**   | `gate09-screenshot-1` to `-8` (permission set, inline policy, group assignment, provisioned account, CLI describe, CLI assignments, provisioned role, portal)                                                                                                                                                  | [**gate09-verification.json**](evidence/gate09/gate09-verification.json)                                                                                                                                                                                                                                                                                                                                                                             |
| **10**   | `gate10-screenshot-1` to `-10` (Entra membership, portal, federated identity, discovery, dry-run, stop, start, SSM health, domain health, tags, stopped state)                                                                                                                                                 | [**gate10-verification.json**](evidence/gate10/gate10-verification.json)                                                                                                                                                                                                                                                                                                                                                                             |
| **11**   | `gate11-denials-dryrun.png`, `gate11-stop-denial-real.png`                                                                                                                                                                                                                                                     | [**gate11-verification.json**](evidence/gate11/gate11-verification.json), [**gate11-denial-transcript.txt**](evidence/gate11/gate11-denial-transcript.txt)                                                                                                                                                                                                                                                                                           |
| **12**   | `gate12-screenshot-browser-revoked.png`, `gate12-screenshot-cli-revoked.png`; first rebuild `gate12-rebuild-screenshot-3` to `-10b`; second rebuild `gate12-rebuild2-screenshot-6`, `-10a`, `-10b`, `-11`, `-12`                                                                                               | [**gate12-verification.json**](evidence/gate12/gate12-verification.json), [**gate12-rebuild-checker-before-revocation.txt**](evidence/gate12/gate12-rebuild-checker-before-revocation.txt), [**gate12-rebuild-checker-after-revocation.txt**](evidence/gate12/gate12-rebuild-checker-after-revocation.txt), [**gate12-rebuild2-checker-after-revocation-with-domain.txt**](evidence/gate12/gate12-rebuild2-checker-after-revocation-with-domain.txt) |

**Privacy review status.** Gate 09 through gate 12 images were redacted at capture: account IDs, names, email addresses, and bookmarks were masked, and terminal prompts were covered. Gate 01 through gate 08 images were reviewed. The section 5.2 images from those gates show no account IDs, user names, or tenant identifiers. Nine images that still showed an account ID, tenant identifier, user path, or user name were blurred in place: gate 02 EC2 summary (instance ARN), gate 03 CLI output (owner account), gate 04 certificate page (tenant values) and service principal lookup (user path), gate 05 federation metadata (tenant value) and sign-in log (request IDs), and gate 07 groups and both membership views (names and object IDs). The gate 05 sign-in log is **not** embedded in section 5.2 because its timestamps and sign-in pattern remain visible. The gate 05 `.xml` export is also not embedded. The Gate 04, 06, 08, and 12 images added on 2026-12-05 were masked at capture: the console account badge, the account ID in instance ARNs, the account name and email on the assignment page, the Gate 06 notification email, and browser bookmarks. On 2026-12-13 every image was reviewed again before publishing, and 20 images from Gates 04, 05, 07, 10, and 12 were masked with solid boxes: profile photos, terminal prompts, the tenant ID, part of the admin sign-in name, and a role ID that reveals the account ID.

**Text records.** On 2026-12-05 the AWS account ID was replaced with `############` and the Entra tenant ID with `<tenant-id>` in every text record in `evidence/`: the JSON verification records, the Gate 12 checker transcripts, and the Gate 05 SAML metadata export (where the placeholder is `TENANT-ID-REDACTED`, because XML cannot hold angle brackets in a value). A search afterwards found neither ID, and every JSON record and the XML export still parse. On 2026-12-12 the Azure admin sign-in name was also replaced, with `<AZURE_ADMIN_UPN>`, in the five records that held it. On 2026-12-13 a personal email was replaced with `<PERSONAL_EMAIL>` in the Gate 06 record, and the Windows username with `<user>` in three Gate 12 checker transcripts. The masking and check commands are in [**RUNBOOK.md, section 8.1**](docs/RUNBOOK.md#81-evidence-capture-before-teardown). The masking command first copied `evidence/` to a backup folder outside the repository; that copy held the unmasked originals and was deleted the same day, after the checks passed. `reports/` is not masked: it is generated output, excluded by `.gitignore`, and must not be published. It is now the only place the real IDs remain. After adding or editing a text record in `evidence/`, run those checks again and update this paragraph if the result changes. The same masking rules are written in RUNBOOK section 8.1 and in `CLAUDE.md`; change all three together.

The repository is public, so review each new image and text record before you push it.

**Gate 06 names differ from the gate document.** The document names the test user `scimtest@TheoWAFUniversity…` and the group `AWS_SCIM_Gate06_Test`. The lab used `scimtest-gate06@theinternationalquietstorm.com` and `AWS_SCIM_Gate06`, and the Gate 06 screenshots show those names. In screenshot 7, step 4 shows **Skipped** because the user was already in sync; the original creation is in the screenshot 10 provisioning logs.

---

## **6. Teardown**

Capture any evidence that needs the running lab first. Both commands need `EXPECTED_ACCOUNT_ID` and `EXPECTED_TENANT_ID`, list what they will remove, and ask for a typed confirmation.

| **Command**         | **Use it when**                    | **Removes**                                                                              | **Type to confirm** |
|---------------------|------------------------------------|------------------------------------------------------------------------------------------|---------------------|
| **`make cleanup`**  | You will rebuild soon              | Both instances and their leftover volumes, the directory, the NAT gateway and Elastic IP | `DELETE BILLING`    |
| **`make teardown`** | You are finished with the AWS side | All of the above, plus the VPC and everything in it, the EC2 role, and instance profile  | `DELETE LAB`        |

```bash
make teardown
```

Neither command touches the Entra app and groups, SAML, SCIM, IAM Identity Center, or the permission set. A lab built with Terraform is removed with `terraform destroy` instead, never with these scripts.

**Current state:** the lab was torn down on 2026-12-12 and nothing from it is billing. The same steps by hand are in [**RUNBOOK.md, section 9**](docs/RUNBOOK.md#9-teardown).

---

## **7. Lessons Learned**

### **7.1 What is relatable to the customer**

- **Access should follow the person's job, and their group membership should drive it.** When someone leaves the operations group, one change in the identity provider removes their AWS access. No one has to edit AWS by hand.
- **Authentication is not authorization.** A user can sign in successfully and still get `ForbiddenException: No access` when AWS is asked for credentials, because the authorization is missing. Support teams should know this distinction.
- **Tags decide what a role can touch.** A stray `Project=OtherProject` tag is enough to block the operator from a resource in the same account.

### **7.2 Struggles during the lab**

- **Access that looks revoked may not be.** A cached SSO session stays usable until it expires. The revocation proof had to come from a new browser window and a new CLI login, not from a session that was already open. On the second rebuild this showed up directly: the CLI had logged in before the user was removed, so `make check-revoked` reported Gate 10 as `FAIL` until `aws sso logout`.
- **Silent cleanup changes.** Between sessions, the Entra app was recreated with a new Application ID, and the old one was soft-deleted. The checker kept the old ID as its default, so Gate 04 failed for a reason unrelated to the lab. Hard-coded defaults drift; keep them in sync with the gate documents.
- **Group membership changes can happen twice.** The provisioning log showed a removal and a re-add about three hours before the real revocation. The audit trail showed which admin account made each change, but not whether a person or a script did it. Record administrative changes as they happen.
- **Checkers can pass for the wrong reason.** One early version counted any group assigned to the app as access, including an unrelated test group the user still belonged to. The check was narrowed to the three Balerica groups.
- **Revocation can disable the user instead of removing the membership.** The test user's only path to the app was `AWS_Balerica_Operators`. Removing them put them out of SCIM scope, so the next cycle disabled the user in AWS and left the AWS group membership in place. Running Provision on demand on the group, not the user, sent the membership removal. A fresh browser sign-in then failed with AADSTS50105. On the second rebuild SCIM removed the membership by itself, so check the AWS group before reaching for Provision on demand.
- **Partial redaction is easy to miss.** Several captures left part of the account ID visible at the end of a line. Mask by checking the image again after each edit.
- **Text records need masking too, and the placeholder matters.** Screenshots were masked at capture, but the JSON records and checker transcripts still held the account ID or tenant ID until a later review. The first bulk mask ran in PowerShell and changed nothing, because it needed bash. The second used `<tenant-id>` everywhere, which broke the SAML metadata XML, since XML reads angle brackets as markup. The fix was `TENANT-ID-REDACTED` in XML, and every masking pass now ends with an ID search and a JSON and XML parse.
- **Mask before the first push.** A review before publishing found private details that were already in earlier commits. A new commit does not remove them from the history, and old commits can stay reachable by their ID. The commits had to be rebuilt and the repository recreated before it could be made public.

### **7.3 Saving money and teardown challenges**

**How money was saved:** the directory, the NAT gateway, the running instances, and leftover EBS volumes drive the cost. Each of the three rebuilds was removed with `make teardown` once it had been checked. A read-only check after each one found no directory, NAT gateway, Elastic IP, lab instance, volume, VPC, or EC2 role left. The savings have not been measured against the bill yet.

**Challenges:**

- **Keep the connections.** The identity setup is the slow, manual part and costs nothing while idle, so neither teardown command touches it. The next build then only needs the infrastructure.
- **Order matters.** A VPC cannot be deleted while anything is attached to it. The script removes resources in order, and waits for the network interfaces left by the directory and the NAT gateway.
- **The state file must match AWS.** If `balerica-network.env` still names deleted resources, the next `make deploy` stops. `make teardown` clears those entries.

---

## **8. References**

### **8.1 AWS documentation**

- [**AWS IAM Identity Center User Guide**](https://docs.aws.amazon.com/singlesignon/latest/userguide/)
- [**IAM Identity Center: SCIM profile and SAML 2.0 implementation**](https://docs.aws.amazon.com/singlesignon/latest/userguide/scim-profile-saml.html)
- [**IAM Identity Center: permission sets**](https://docs.aws.amazon.com/singlesignon/latest/userguide/permissionsetsconcept.html)
- [**AWS Managed Microsoft AD**](https://docs.aws.amazon.com/directoryservice/latest/admin-guide/directory_microsoft_ad.html)
- [**Amazon EC2 User Guide**](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/)
- [**IAM: controlling access to AWS resources using tags**](https://docs.aws.amazon.com/IAM/latest/UserGuide/access_tags.html)
- [**Amazon VPC: regional NAT gateways**](https://docs.aws.amazon.com/vpc/latest/userguide/nat-gateways-regional.html)
- [**AWS Systems Manager Run Command**](https://docs.aws.amazon.com/systems-manager/latest/userguide/run-command.html)
- [**AWS CLI: SSO configuration**](https://docs.aws.amazon.com/cli/latest/userguide/sso-configure-profile-token.html)

### **8.2 Microsoft documentation**

- [**Microsoft Entra: single sign-on with AWS IAM Identity Center**](https://learn.microsoft.com/entra/identity/saas-apps/aws-single-sign-on-tutorial)
- [**Microsoft Entra: provisioning AWS IAM Identity Center with SCIM**](https://learn.microsoft.com/entra/identity/saas-apps/aws-single-sign-on-provisioning-tutorial)
- [**Microsoft Graph: provisioning logs**](https://learn.microsoft.com/graph/api/resources/provisioningobjectsummary)
- [**Microsoft Graph: directory audit logs**](https://learn.microsoft.com/graph/api/resources/directoryaudit)
- [**Azure CLI: `az ad group member`**](https://learn.microsoft.com/cli/azure/ad/group/member)

### **8.3 Terraform documentation**

- [**Terraform documentation**](https://developer.hashicorp.com/terraform/docs)
- [**Terraform AWS provider**](https://registry.terraform.io/providers/hashicorp/aws/latest/docs)
- [**Terraform AzureAD provider**](https://registry.terraform.io/providers/hashicorp/azuread/latest/docs)

### **8.4 Repositories and course material**

- [**This repository: `class-7-5-azure-labs`**](https://github.com/tiqsclass6/class-7-5-azure-labs)
- [**SEIR-1 Module 1, AWS Connectivity: lab instructions**](gates/readme-lab-instructions.md)

---

## **9. Troubleshooting**

Use this order: **observe, collect evidence, identify the layer, verify, then repair.** Do not delete everything and start again. The full list is in [**RUNBOOK.md, section 10**](docs/RUNBOOK.md#10-troubleshooting).

### **9.1 Commands and checks that failed**

| **Symptom**                                                                                     | **Likely cause**                                            | **First command or fix**                                                           |
|-------------------------------------------------------------------------------------------------|-------------------------------------------------------------|------------------------------------------------------------------------------------|
| **`aws sso login` succeeds, but `get-caller-identity` returns `ForbiddenException: No access`** | Authorization is missing. Expected after revocation         | `aws sts get-caller-identity --profile <profile>`                                  |
| **`make check-revoked` reports Gate 10 as `FAIL`**                                              | An Operator session from before the removal is still cached | `aws sso logout --profile balerica-operator`, then run it again                    |
| **SSM command fails with `AccessDenied`**                                                       | The Operator role has no SSM permission                     | Run the read-only check with the admin profile                                     |
| **`DescribeInstances` lists the control instance, but start is denied**                         | Expected: the tag condition is not met                      | Check the `Project` tag                                                            |
| **Domain health shows `PartOfDomain False`**                                                    | Domain join (Gate 02)                                       | `Get-CimInstance Win32_ComputerSystem` over SSM                                    |
| **Provisioning change not visible in AWS**                                                      | The SCIM cycle has not run yet                              | Check the Entra provisioning logs, then `aws identitystore list-group-memberships` |
| **The masking command changed nothing**                                                         | It ran in PowerShell, where `grep` and `sed -i` fail        | Run it in a Git Bash window                                                        |

### **9.2 Misconfigurations**

| **Symptom**                                                     | **Cause**                                                         | **Fix**                                                                            |
|-----------------------------------------------------------------|-------------------------------------------------------------------|------------------------------------------------------------------------------------|
| **Gate 04 fails with "No service principal found"**             | The checker default held the ID of an app that had been recreated | Let the checker find the app by name, or pass the current ID with `--entra-app-id` |
| **The revoked user is Disabled in AWS but still in the group**  | The user left SCIM scope, so Entra sent no membership change      | Run **Provision on demand** on the group, not the user                             |
| **An XML evidence file stops parsing after masking**            | XML reads the angle brackets in `<tenant-id>` as markup           | Use `TENANT-ID-REDACTED` in `.xml` files                                           |
| **`make deploy` stops: "records VPC_ID=… but AWS has nothing"** | The state file names resources that were deleted                  | Keep only `AWS_REGION` and `VPC_CIDR` in `balerica-network.env`                    |

### **9.3 Commands used to troubleshoot**

```bash
# Who am I, and which account?
aws sts get-caller-identity --profile <profile>

# Is the instance reachable through SSM?
aws ssm describe-instance-information --filters Key=InstanceIds,Values=<id> \
  --query 'InstanceInformationList[0].PingStatus' --output text

# Is the server still joined to the domain? (read-only)
aws ssm send-command --instance-ids <id> --document-name AWS-RunPowerShellScript \
  --parameters '{"commands":["Test-ComputerSecureChannel","nltest /sc_query:corp.balericabank.com"]}'

# Did SCIM send the change?
az rest --method get \
  --url "https://graph.microsoft.com/v1.0/auditLogs/provisioning?\$top=20"

# Who changed a group?
az rest --method get \
  --url "https://graph.microsoft.com/v1.0/auditLogs/directoryAudits?\$top=100"

# Offline tests for the checker logic
make test
```

---

## **10. Author and Contributors**

| **Role**           | **Name**                                                                  |
|--------------------|---------------------------------------------------------------------------|
| **Author**         | T.I.Q.S.                                                                  |
| **Group Leader**   | John Sweeney                                                              |
| **Group Name**     | JerMutants - Brotherhood of the Wolfpack                                  |
| **Cloud Platform** | Azure                                                                     |
| **Lab**            | SEIR-1 AWS Connectivity: Module 1                                         |
| **Project**        | Balerica Bank: Cross-Cloud Workforce Identity and Tag-Based Authorization |
| **Version**        | 1.7                                                                       |
| **Last Updated**   | December 13, 2026                                                         |
