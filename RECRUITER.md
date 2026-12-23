# **Cross-Cloud IAM: One Sign-In for AWS and Google Cloud**

## **A project guide for recruiters, engineers, and business leaders**

![Microsoft Entra ID](https://img.shields.io/badge/Microsoft%20Entra%20ID-SSO%20%2B%20MFA-0078D4?style=for-the-badge)
![AWS](https://img.shields.io/badge/AWS-IAM%20Identity%20Center-232F3E?style=for-the-badge&logo=amazonaws&logoColor=white)
![Google Cloud](https://img.shields.io/badge/Google%20Cloud-Workforce%20Identity%20Federation-4285F4?style=for-the-badge&logo=googlecloud&logoColor=white)
![Terraform](https://img.shields.io/badge/Terraform-IaC-7B42BC?style=for-the-badge&logo=terraform&logoColor=white)
![Python](https://img.shields.io/badge/Python-Automated%20checks-3776AB?style=for-the-badge&logo=python&logoColor=white)
![Status](https://img.shields.io/badge/RESULT-73%20PASS%20%C2%B7%200%20FAIL-2EA44F?style=for-the-badge)

This page explains one project at three levels, so you can stop reading at the level you need.

| **If you are a...**              | **Read**                                                            | **Time**  |
|----------------------------------|---------------------------------------------------------------------|-----------|
| **Executive or business leader** | [**Executive Overview**](#executive-overview)                       | 3 minutes |
| **Hiring manager or engineer**   | [**Technical Overview**](#technical-overview)                       | 7 minutes |
| **Recruiter or talent partner**  | [**Use Case**](#use-case) and [**For Recruiters**](#for-recruiters) | 3 minutes |

---

## **Use Case**

**The situation.** Many companies keep their staff accounts in Microsoft Entra ID, the identity service behind Microsoft 365, but run their systems in more than one cloud. In this lab, the same person needs to work in both Amazon Web Services (AWS) and Google Cloud.

**The need.** That person should sign in once, with the company account they already have, and get into both clouds, with a second sign-in step (multi-factor authentication, or MFA) every time. When they change jobs or leave, one change should remove their access to both clouds, with no second or third system to clean up by hand.

**The question this project answers:**

> Can one company account, protected by MFA, open both AWS and Google Cloud, and can one change take that access away from both?

**The answer: yes.** It was built entirely with code (Terraform), tested end to end, revoked, and restored. The same code then added five more users, gave them access to both clouds, and removed them again.

---

## **Executive Overview**

### **Bottom line**

One sign-in, with MFA, now gives a person access to both AWS and Google Cloud. Access comes from membership in one group in the company directory, so a single change grants it and a single change removes it in both clouds. The whole setup is written as code, so it can be reviewed, repeated, and changed safely.

### **Why it matters**

- **One place to remove access.** When someone leaves, removing them from one group ends their access to both clouds. Leftover access after an employee departs is a common cause of security incidents and audit findings.
- **MFA everywhere, by policy.** A company rule requires the second sign-in step on every sign-in. It is not left to each person to turn on.
- **No extra accounts to forget.** Google Cloud trusts the company directory directly, so there is no separate Google account to create, manage, or delete.
- **Proof, not promises.** An automated checker verified 77 items across 13 checkpoints, all passing; the [**gate report (PDF)**](reports/gate_report.pdf) shows every one for an auditor to review.

### **Results**

| **Question**                                    | **Answer**                                                         |
|-------------------------------------------------|--------------------------------------------------------------------|
| Can one sign-in open both AWS and Google Cloud? | Yes                                                                |
| Is MFA required every time?                     | Yes: every successful sign-in in the log used MFA                  |
| Does one change remove access to both clouds?   | Yes: both sign-ins were refused within minutes                     |
| Can the same code add more people?              | Yes: five users were added, synced to AWS, and removed again       |
| Does it cost money to keep running?             | No resource charges; it relies on one Entra ID P2 license per user |
| Do the automated checks pass?                   | 73 passed, 0 failed, 0 errors, 1 item left for a person to confirm |

### **Risks and recommendations**

| **Risk**                                                                                                      | **Recommendation**                                                                                                      |
|---------------------------------------------------------------------------------------------------------------|-------------------------------------------------------------------------------------------------------------------------|
| **Removal is not instant.** A session already open can keep working for up to one hour in each cloud.         | For urgent removals, also end the person's active sessions in the directory.                                            |
| **Each MFA user needs a license.** The policy requires an Entra ID P1 or P2 license for every user it covers. | Budget one license per person; the five test users were removed to stay within the single license.                      |
| **The Google Cloud role is broad.** The test role (`Editor`) can create billable resources.                   | Give real users the narrowest role their job needs, and switch access off between uses.                                 |
| **One AWS sign-in path does not work yet.** The AWS tile on the Microsoft app launcher is refused.            | Users start from the AWS access portal link, which works. Fixing the tile changes a shared app, so it waits for review. |

### **Limits of this result**

This was a lab with one test user (plus five temporary ones), one AWS account, and one Google Cloud project. It shows the design works; it was not tested at production scale.

**Recommended next step:** replace the broad Google Cloud role with a narrower one, and write an urgent-removal procedure that also ends active sessions.

---

## **Technical Overview**

### **Architecture**

```text
                    entra-id-test-user@tiqs.net  (password + MFA)
                                   │
                      Microsoft Entra ID (one sign-in)
                  Conditional Access: MFA for the project's users
                                   │
                    group CrossCloud_EntraID_Users
               ┌───────────────────┴────────────────────┐
               ▼                                        ▼
 Entra app "AWS IAM Identity Center"      Entra app "Google Cloud Workforce
 (reused; SAML sign-in, SCIM sync)         Identity Federation" (OIDC, ID token)
               │                                        │
               ▼                                        ▼
 AWS IAM Identity Center                   Google Cloud workforce pool and provider
 permission set BalericaBank-Operator      roles/editor on class-6-5-tiqs
```

| **Cloud**        | **Sign-in**                          | **Provisioning**                                   | **Authorization**                                                   |
|------------------|--------------------------------------|----------------------------------------------------|---------------------------------------------------------------------|
| **AWS**          | SAML 2.0 through IAM Identity Center | SCIM 2.0 copies the group and its users            | Permission set `BalericaBank-Operator`, assigned to the group       |
| **Google Cloud** | OIDC ID token (no client secret)     | None needed: Google reads the group from the token | `roles/editor` for the group's `principalSet` in the workforce pool |

The group is the single switch. Google Cloud matches it by the group's object ID in the `groups` claim; AWS matches the copy that SCIM creates. Removing the user from the group removes both.

### **Infrastructure as Code**

- **Terraform only.** Three providers (AzureAD, AWS, Google) and 12 resources: the user, a generated first password, the group, the MFA policy, the Google app and its service principal, both app assignments, the workforce pool and provider, the project role, and the AWS account assignment.
- **Two stages.** The AWS account assignment needs the group that SCIM creates, so a switch (`aws_group_synced`) adds it in a second apply after the sync.
- **Revocation in code.** Group membership is managed by Terraform (`user_in_group`, `revoked_new_users`), so a portal change cannot be silently undone by the next apply.
- **Five more users on demand.** `terraform apply` asks for five usernames, creates the users with their first and last names, adds them to the group and the MFA policy, and asks Entra to sync them to AWS at once (one Graph `provisionOnDemand` call). Leaving the names empty removes them.
- **Secrets.** The generated password lives only in state, in a private, versioned bucket; the user must change it at first sign-in. The real tenant, account, and organization IDs stay in a file Git ignores.
- **Earlier labs untouched.** The AWS connection from the previous lab is read as data, never changed.

### **Verification tooling**

- **`python/gate_checker.py`** (about 1,000 lines, Python standard library only) checks 13 gates by calling the Terraform, Azure, AWS, and Google Cloud CLIs and Microsoft Graph.
- **Read-only by design.** It never creates, changes, or deletes anything; `terraform plan` runs without taking the state lock; it never reads the password outputs.
- **Honest results.** Each check returns `PASS`, `FAIL`, `ERROR`, or `MANUAL`. Items that cannot be proven by reading alone are `MANUAL`, never counted as passes. It exits with code `2` on any `FAIL` or `ERROR`, so it can gate a pipeline.
- **Reports.** A FINAL SCOREBOARD on screen, plus JSON and text reports, with the tenant, account, and organization IDs masked.
- **52 offline unit tests** cover the checker's logic without touching the cloud.
- **Latest run:** 73 `PASS`, 0 `FAIL`, 0 `ERROR`, 1 `MANUAL` (December 20, 2026).

| **Gates** | **What they prove**                                                                                     |
|-----------|---------------------------------------------------------------------------------------------------------|
| 01–02     | Tools and sign-ins are correct; the deployment matches the code (no drift)                              |
| 03–05     | The user, group, and MFA policy are right, the policy covers no one else, and licenses cover every user |
| 06–07     | The Google app, workforce pool, provider, and project role are configured as designed                   |
| 08–09     | SCIM is healthy and AWS has the right users, group members, and permission set                          |
| 10–11     | Each user signed in to both clouds with MFA; added users match the code                                 |
| 12        | Nothing secret can be committed to the public repository                                                |

### **Engineering findings**

- **AWS rejects users without both names.** SCIM failed with "The attribute name is required" until Terraform set a first and last name. Every user now gets both.
- **The app launcher tile and the portal link behave differently.** Starting from the Microsoft tile (IdP-initiated SAML) sent a Name ID format AWS refused, as CloudTrail and the decoded SAML response showed. Starting from the AWS access portal (SP-initiated) works.
- **Provider limits shaped the design.** On-demand provisioning takes one group with at most five members, and the Terraform resource for it cannot list members, so a small step calls the Graph API directly.
- **The obvious API field was missing.** Graph v1.0 sign-in records do not say whether MFA was used; the checker reads the beta API, which does.
- **Deleted users linger in AWS.** When a user is deleted in Entra, their username is renamed, and SCIM copies the rename to AWS instead of removing them from the group. The checker flags this as `MANUAL` rather than passing it.
- **Public repository hygiene.** Every screenshot and text record was masked before publishing: tenant, account, and object IDs, request IDs, sign-in addresses, IP addresses, and admin accounts.

**Stack:** Microsoft Entra ID (Conditional Access, SAML, SCIM, OIDC) · AWS IAM Identity Center · Google Cloud Workforce Identity Federation · Google Cloud IAM · Microsoft Graph · Terraform (AzureAD, AWS, Google providers) · Google Cloud Storage (state) · Python · Bash · Azure CLI · AWS CLI · gcloud CLI

Full design, evidence, and troubleshooting: [**README.md**](README.md). Every command: [**docs/RUNBOOK.md**](docs/RUNBOOK.md).

---

## **For Recruiters**

### **What this project is, in plain language**

Think of an employee badge that opens two buildings.

| **At work**                                                | **In this project**                                                     |
|------------------------------------------------------------|-------------------------------------------------------------------------|
| You show your badge and enter a PIN at the door            | You sign in with your company account and confirm with your phone (MFA) |
| One badge opens two buildings owned by different companies | One sign-in opens both AWS and Google Cloud                             |
| Your badge is on the list for the rooms your team uses     | Membership in one group decides what you can do in each cloud           |
| When you leave, security deactivates the badge once        | Removing you from the group ends your access to both clouds             |

I designed, built, and tested this across three providers, Microsoft, AWS, and Google, using only code (Terraform). I then wrote an automated checker that proves each part works and produces audit-ready reports, and documentation that lets someone else rebuild it.

### **What was proven**

- ✅ **One sign-in, two clouds:** the test user signed in once with MFA and reached both the AWS access portal and the Google Cloud console.
- ✅ **MFA every time:** the sign-in log shows MFA on every successful sign-in.
- ✅ **Revoked:** after one change in code, new sign-ins to both clouds were refused within minutes; a second change restored access.
- ✅ **Scales by code:** five more users were added by typing their names, synced to AWS automatically, verified, and removed again to stay within the license.
- ✅ **Checked automatically:** 73 of 74 checks passed with no failures; the remaining item is flagged for a person to confirm.

One finding mattered most: turning off someone's access does not end a session they already have open, which can keep working for up to an hour. The project documents this and recommends a step for urgent removals.

### **Skills this project shows**

| **Skill (common job-posting term)**                     | **Where it shows up in this project**                                                 |
|---------------------------------------------------------|---------------------------------------------------------------------------------------|
| **Identity and Access Management (IAM)**                | Designed who can sign in, what they can do in each cloud, and how access is removed   |
| **Single sign-on (SSO) with SAML and OIDC**             | One company sign-in opens AWS (SAML) and Google Cloud (OIDC)                          |
| **Multi-factor authentication and Conditional Access**  | A policy requires MFA on every sign-in, scoped to exactly the project's users         |
| **Workforce identity federation**                       | Google Cloud trusts Microsoft Entra ID directly, with no separate Google accounts     |
| **User provisioning with SCIM**                         | Users and groups are copied from Microsoft to AWS automatically, including on demand  |
| **Joiner, mover, leaver (JML) process**                 | Tested adding people, removing one, and restoring access, all through code            |
| **Multi-cloud architecture (Azure, AWS, Google Cloud)** | Connected one identity provider to two other clouds                                   |
| **Infrastructure as Code (Terraform)**                  | Built everything with three Terraform providers and remote state                      |
| **Automation and scripting (Python, Bash)**             | Wrote a 13-gate checker with JSON and text reports, and 52 unit tests                 |
| **Security testing and audit evidence**                 | Proved access, MFA, and revocation, and kept masked screenshots and records           |
| **Troubleshooting**                                     | Traced sign-in and sync failures through logs, CloudTrail, and decoded SAML responses |
| **Cloud cost and license control**                      | Confirmed nothing is billed, and kept MFA users within the license count              |
| **Technical writing**                                   | README, runbook, and this guide                                                       |

**Roles this work relates to:** Identity and Access Management (IAM) Engineer, Cloud Security Engineer, Cloud Engineer, DevSecOps Engineer, and Platform Engineer.

**Scope, stated plainly:** this is a training lab with one test user (plus five temporary ones), one AWS account, and one Google Cloud project. It was not run at production scale.

---

## **About the Author**

| **Role**         | **Name**                                                                                                                                |
|------------------|-----------------------------------------------------------------------------------------------------------------------------------------|
| **Author**       | T.I.Q.S.                                                                                                                                |
| **Group Leader** | John Sweeney                                                                                                                            |
| **Group Name**   | JerMutants - Brotherhood of the Wolfpack                                                                                                |
| **Repository**   | [**tiqsclass6/class-7-5-azure-labs**](https://github.com/tiqsclass6/class-7-5-azure-labs/tree/cross-cloud-iam-entra-id-user-deployment) |
| **Last Updated** | December 20, 2026                                                                                                                       |
