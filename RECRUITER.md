# **Balerica Bank: Cross-Cloud Access Control**

## **A project guide for recruiters, engineers, and business leaders**

![Microsoft Entra ID](https://img.shields.io/badge/Microsoft%20Entra%20ID-Identity-0078D4?style=for-the-badge)
![AWS](https://img.shields.io/badge/AWS-IAM%20Identity%20Center-232F3E?style=for-the-badge&logo=amazonaws&logoColor=white)
![Terraform](https://img.shields.io/badge/Terraform-IaC-7B42BC?style=for-the-badge&logo=terraform&logoColor=white)
![Python](https://img.shields.io/badge/Python-Automated%20checks-3776AB?style=for-the-badge&logo=python&logoColor=white)
![Status](https://img.shields.io/badge/RESULT-12%20OF%2012%20GATES%20PASSED-2EA44F?style=for-the-badge)

![Architecture diagram: access granted, then revoked](docs/images/diagram.svg)

This page explains one project at three levels, so you can stop reading at the level you need.

| **If you are a...**              | **Read**                                                            | **Time**  |
|----------------------------------|---------------------------------------------------------------------|-----------|
| **Executive or business leader** | [**Executive Overview**](#executive-overview)                       | 3 minutes |
| **Hiring manager or engineer**   | [**Technical Overview**](#technical-overview)                       | 7 minutes |
| **Recruiter or talent partner**  | [**Use Case**](#use-case) and [**For Recruiters**](#for-recruiters) | 3 minutes |

---

## **Use Case**

**The situation.** Balerica Bank, a fictional bank used for this lab, keeps its staff accounts in Microsoft Entra ID, the identity service behind Microsoft 365. Its older banking application runs on a Windows server in Amazon Web Services (AWS). Many companies in 2026 work this way: people sign in with Microsoft, and the systems they look after run in a different cloud.

**The need.** A small team of operators must be able to start, stop, and restart that one server, and do nothing else. When an operator changes jobs or leaves, their access must end, and nobody should have to remember to remove it by hand in a second system.

**The question this project answers:**

> Can one change in Microsoft Entra ID give a person exactly the AWS access their job needs, and can one change take it away again?

**The answer: yes.** It was tested end to end and repeated on three rebuilt copies of the environment with the same result.

---

## **Executive Overview**

### **Bottom line**

Balerica Bank can give and remove a person's access to its AWS systems from one place: the company directory it already uses for Microsoft 365. One change grants an operator exactly the access their job needs. One change takes it away. Neither change requires anyone to touch the bank's servers or its AWS security rules.

### **Why it matters**

- **Fewer forgotten accounts.** Access lives in one directory, so when someone leaves, removing them there ends their cloud access too. Leftover access after an employee departs is a common cause of security incidents and audit findings.
- **Mistakes stay contained.** Operators can manage only the servers labeled as theirs. They cannot delete servers or change the labels that define their boundary.
- **Proof, not promises.** Every result is backed by automated checks and recorded evidence that an auditor can review.
- **Built to scale.** The same pattern, one group, one set of permissions, and one label per team, can be repeated for other teams and applications.

### **Results**

| **Question**                                       | **Answer**                                 |
|----------------------------------------------------|--------------------------------------------|
| Can an operator manage the bank's server?          | Yes                                        |
| Can the same operator touch another team's server? | No                                         |
| Does removal from the directory end AWS access?    | Yes                                        |
| Does removing a person disrupt the application?    | No                                         |
| Can the environment be rebuilt reliably?           | Yes: three rebuilds, same result each time |

### **Risks and recommendations**

| **Risk**                                                                                                   | **Recommendation**                                                                                                                |
|------------------------------------------------------------------------------------------------------------|-----------------------------------------------------------------------------------------------------------------------------------|
| **Removal is not instant.** A session already open can keep working for up to one hour.                    | For urgent removals, such as an employee leaving on bad terms, end active sessions as well as removing the person from the group. |
| **Access depends on correct labels.** A server labeled wrongly could fall inside or outside the boundary.  | Limit who can change labels, and review them regularly.                                                                           |
| **Some checks need a person.** 10 of 115 checks cannot be confirmed automatically.                         | Keep the recorded evidence, and repeat those checks after major changes.                                                          |
| **Idle environments cost money.** The directory, network gateway, and servers are billed while they exist. | Tear down test environments when not in use, as was done after each rebuild.                                                      |

### **Limits of this result**

This was a lab with one application server, one AWS account, and test users. It shows the design works; it was not tested at production scale, and the cost savings have not yet been confirmed against an AWS bill.

**Recommended next step:** apply the same pattern to one more team, and write an urgent-removal procedure that covers active sessions.

One-page version: [**docs/EXECUTIVE_SUMMARY.md**](docs/EXECUTIVE_SUMMARY.md).

---

## **Technical Overview**

### **Architecture**

The design keeps three identity planes separate, so a change to one does not affect the others.

| **Plane**              | **Technology**                                                       | **Responsibility**                                    |
|------------------------|----------------------------------------------------------------------|-------------------------------------------------------|
| **Workforce identity** | Microsoft Entra ID → AWS IAM Identity Center (organization instance) | Authentication (SAML 2.0) and provisioning (SCIM 2.0) |
| **Windows identity**   | AWS Managed Microsoft AD (`corp.balericabank.com`)                   | Kerberos and domain join for `BALBANK-APP01`          |
| **Workload identity**  | EC2 instance role `BalericaLegacyBankEC2Role`                        | AWS API calls made by the server itself (SSM)         |

Each control has one job: **SAML = authentication. SCIM = provisioning and lifecycle. Permission set = authorization. Resource tag = classification.**

```text
Entra user ─► Entra group ─► Enterprise app ─SAML─► IAM Identity Center ─► Permission set ─► AWSReservedSSO role ─► EC2 (tag check)
                                            ─SCIM─► Identity Store (users and groups)
```

### **Authorization: attribute-based access control (ABAC)**

The `BalericaBank-Operator` permission set allows read-only EC2 discovery everywhere, and state changes only on instances that carry the bank's tags:

```json
{
  "Sid": "OperateBalericaBankInstances",
  "Effect": "Allow",
  "Action": ["ec2:StartInstances", "ec2:StopInstances", "ec2:RebootInstances"],
  "Resource": "arn:aws:ec2:us-east-1:<AWS_ACCOUNT_ID>:instance/*",
  "Condition": {
    "StringEquals": {
      "aws:ResourceTag/Project": "BalericaBank",
      "aws:ResourceTag/Environment": "SEIR"
    }
  }
}
```

The policy grants no `ec2:TerminateInstances`, `ec2:CreateTags`, or `ec2:DeleteTags`, so an operator cannot delete a server or move a server into or out of their own boundary by changing its tags. Full policy: [**`policies/balerica_operator_policy.json`**](policies/balerica_operator_policy.json).

### **Test design**

| **Gate** | **Test**               | **Method**                                                                                                                 | **Result**                       |
|----------|------------------------|----------------------------------------------------------------------------------------------------------------------------|----------------------------------|
| **10**   | Positive authorization | EC2 `--dry-run` plus real stop, start, and reboot on `BALBANK-APP01`                                                       | Allowed (`DryRunOperation`)      |
| **11**   | Negative authorization | Same actions, plus terminate and tag changes, on `NOT-BALERICA-TEST01` (`Project=OtherProject`)                            | Denied (`UnauthorizedOperation`) |
| **12**   | Revocation             | Remove the user from the Entra group, run a SCIM sync, then sign in with a fresh browser, AWS session, and CLI SSO session | No AWS credentials issued        |

### **Verification tooling**

- **`python/Final_All_Gates_Checker.py`** (about 2,600 lines, Python standard library only) checks all 12 gates by calling the AWS and Azure CLIs.
- **Read-only by design.** It never creates, changes, or deletes resources. Authorization tests use EC2 dry runs, and the Windows checks send only read-only PowerShell through SSM.
- **Honest results.** Each check returns `PASS`, `FAIL`, `ERROR`, or `MANUAL`. Items that cannot be proven read-only are marked `MANUAL` and backed by screenshot evidence, never counted as passes. The script exits with code `2` on any `FAIL` or `ERROR`, so it can gate a pipeline.
- **44 offline unit tests** (`make test`) cover the checker's decision logic without touching the cloud.
- **Latest run:** 105 `PASS`, 0 `FAIL`, 0 `ERROR`, 10 `MANUAL`, exit `0`, on the third rebuild (December 12, 2026).

### **Automation and Infrastructure as Code**

- **Make and Bash:** `make deploy`, `make check`, `make check-revoked`, `make cleanup`, and `make teardown` build, verify, and remove the environment. All three rebuilds used these scripts.
- **Terraform:** [**`terraform/`**](terraform/README.md) describes the same environment (VPC, nine subnets, regional NAT gateway, Managed AD, two instances, IAM role, and SSM domain join). The Entra groups and permission set live in a separate root, [**`terraform/identity/`**](terraform/identity/), so a destroy of the billable infrastructure keeps the identity connections. Both pass `terraform validate` and `terraform plan` (40 resources); neither has been applied yet.
- **Secrets stay out of state.** The directory password and the SCIM token are never written to Terraform state, and group membership is not managed in code, so a later apply cannot undo a revocation.

### **Engineering findings**

- **Revocation is not instant.** A session issued before removal stays valid until it expires. Revocation evidence has to come from fresh sessions, and the checker reports a cached session as a `FAIL`.
- **SCIM can disable instead of remove.** When the user's only path to the app was the removed group, SCIM disabled the user in AWS but left the group membership in place. Provisioning the group on demand sent the removal.
- **A check can pass for the wrong reason.** An early checker version counted any assigned group as access, including an unrelated test group. The check was narrowed to the three Balerica groups.
- **Public repository hygiene.** Account and tenant IDs, admin sign-in names, and personal details were masked in every screenshot and text record before publishing. Commits are signed, and secret scanning and push protection are on.

**Stack:** Microsoft Entra ID · AWS IAM Identity Center · AWS Organizations · AWS Managed Microsoft AD · Amazon EC2 · AWS Systems Manager · AWS Secrets Manager · Amazon VPC · Terraform · Python · Bash · GNU Make · AWS CLI · Azure CLI

Full design, evidence, and troubleshooting: [**README.md**](README.md). Build and teardown steps: [**docs/RUNBOOK.md**](docs/RUNBOOK.md).

---

## **For Recruiters**

### **What this project is, in plain language**

Think of a hotel key card.

| **At a hotel**                                         | **In this project**                                                       |
|--------------------------------------------------------|---------------------------------------------------------------------------|
| The front desk checks your ID                          | Microsoft Entra ID confirms who the employee is                           |
| Your card opens only your room                         | The operator can control only the bank's server, not anyone else's        |
| The room number tells the lock which card it accepts   | A label on each server (a "tag") tells AWS whose server it is             |
| At checkout, the front desk turns off your card        | Removing the employee from a group in Entra turns off their AWS access    |

I designed, built, and tested this setup across two cloud providers, Microsoft and AWS, then wrote automated checks that prove each step works, and documentation that lets someone else rebuild it.

### **What was proven**

- ✅ **Allowed:** an operator signed in with their company account and stopped, started, and restarted the bank's server.
- ✅ **Denied:** the same operator was blocked from a different team's server in the same AWS account.
- ✅ **Revoked:** after the operator was removed from their group, new sign-ins no longer gave them any AWS access.
- ✅ **Repeatable:** the environment was torn down and rebuilt three times, and the automated checks returned the same result each time: 105 passed, 0 failed, 0 errors.

One finding mattered most: turning off someone's access does not end a session they already have open. That session can keep working for up to an hour. The project documents this and recommends a step for urgent removals.

### **Skills this project shows**

| **Skill (common job-posting term)**               | **Where it shows up in this project**                                                     |
|---------------------------------------------------|-------------------------------------------------------------------------------------------|
| **Identity and Access Management (IAM)**          | Designed who can sign in, what they can do, and how access is removed                     |
| **Zero Trust and least privilege**                | Operators get only start, stop, and restart, and only on the bank's servers               |
| **Single sign-on (SSO) with SAML**                | Staff sign in to AWS with their existing Microsoft account                                |
| **User provisioning with SCIM**                   | Users and groups are copied from Microsoft to AWS automatically                           |
| **Joiner, mover, leaver (JML) process**           | Tested that removing a person from a group removes their access                           |
| **Multi-cloud architecture (Azure and AWS)**      | Connected Microsoft Entra ID to AWS IAM Identity Center                                   |
| **Infrastructure as Code (Terraform)**            | Wrote a Terraform version of the environment, validated and planned against AWS           |
| **Automation and scripting (Python, Bash, Make)** | Wrote a 2,600-line checker that tests 115 items, plus build and teardown scripts          |
| **Security testing and audit evidence**           | Tested both "allowed" and "denied" cases, and kept screenshots and records for every step |
| **Troubleshooting**                               | Found and fixed issues across identity, network, and Windows layers                       |
| **Cloud cost control**                            | Tore the environment down after every rebuild, so idle resources were not billed          |
| **Technical writing**                             | README, runbook, executive summary, and 12 step-by-step lab guides                        |

**Roles this work relates to:** Cloud Security Engineer, Identity and Access Management (IAM) Engineer, Cloud Engineer, DevSecOps Engineer, and Platform Engineer.

**Scope, stated plainly:** this is a training lab with one application server, one AWS account, and test users. It was not run at production scale.

---

## **About the Author**

| **Role**         | **Name**                                                                                                                        |
|------------------|---------------------------------------------------------------------------------------------------------------------------------|
| **Author**       | T.I.Q.S.                                                                                                                        |
| **Program**      | SEIR-1 AWS Connectivity: Module 1                                                                                               |
| **Repository**   | [**tiqsclass6/class-7-5-azure-labs**](https://github.com/tiqsclass6/class-7-5-azure-labs/tree/cross-cloud-iam-azure-to-aws-lab) |
| **Last Updated** | December 14, 2026                                                                                                               |
