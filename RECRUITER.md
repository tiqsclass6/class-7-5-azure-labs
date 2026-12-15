# **Safe AI Assistants for Cloud Operations: Microsoft, AWS, and Google Cloud**

### **A project guide for recruiters, engineers, and business leaders**

![Microsoft Entra ID](https://img.shields.io/badge/Microsoft%20Entra%20ID-Identity-0078D4?style=for-the-badge)
![Microsoft Foundry](https://img.shields.io/badge/Microsoft%20Foundry-Claude%20Models-5C2D91?style=for-the-badge)
![Claude Code](https://img.shields.io/badge/Claude%20Code-MCP-D97757?style=for-the-badge&logo=anthropic&logoColor=white)
![AWS](https://img.shields.io/badge/AWS-Read--only%20MCP-FF9900?style=for-the-badge)
![Google Cloud](https://img.shields.io/badge/Google%20Cloud-Read--only%20MCP-4285F4?style=for-the-badge&logo=googlecloud&logoColor=white)
![Status](https://img.shields.io/badge/RESULT-ALL%206%20STAGES%20PASSING-2EA44F?style=for-the-badge)

This page explains one project at three levels, so you can stop reading at the level you need.

| **If you are a...**              | **Read**                                                            | **Time**  |
|----------------------------------|---------------------------------------------------------------------|-----------|
| **Executive or business leader** | [**Executive Overview**](#executive-overview)                       | 3 minutes |
| **Hiring manager or engineer**   | [**Technical Overview**](#technical-overview)                       | 7 minutes |
| **Recruiter or talent partner**  | [**Use Case**](#use-case) and [**For Recruiters**](#for-recruiters) | 3 minutes |

---

## **Use Case**

**The situation.** Teams in 2026 want AI coding assistants to help run their cloud environments: answer questions about what is deployed, find problems, and explain settings. Most companies also use more than one cloud. The risk is that an AI assistant signed in with an engineer's own account can do anything that engineer can do, including delete things.

**The need.** Give an AI assistant useful visibility into Microsoft Azure, AWS, and Google Cloud, while making sure it can only look, never change or delete. Run the AI models inside the company's own Azure account, under the company's normal sign-in, rather than with a separate API key. Keep every secret out of files on disk.

**The question this project answers:**

> Can an AI assistant be given read-only access to three clouds, each through its own limited identity, with guardrails that hold even when a person with full rights is the one running it?

**The answer: yes.** All six stages of the lab passed, and all four guardrail tests were blocked as intended.

---

## **Executive Overview**

### **Bottom line**

An AI assistant (Claude Code) can now inspect the company's Microsoft Azure, AWS, and Google Cloud environments without being able to change them. Each cloud gives the assistant its own read-only identity, and the AI models run inside the company's own Azure account, signed in with company credentials. Attempts to make the assistant delete or change resources were blocked.

### **Why it matters**

- **AI adoption without new risk.** The assistant can help engineers understand their environments, but the clouds themselves refuse any change it attempts.
- **Guardrails that do not depend on trust.** Limits are set in each cloud's own permission system and in the assistant's configuration, not left to the assistant's judgment.
- **Company control of AI use.** The models are deployed in the company's own Azure subscription and reached with company sign-in, so access and billing follow existing controls.
- **No secrets lying around.** The one application secret is stored in Azure Key Vault and loaded into memory only when needed.

### **Results**

| **Question**                                                   | **Answer**  |
|----------------------------------------------------------------|-------------|
| Can automation read the company directory without changing it? | Yes         |
| Can the AI assistant see Azure resources, read-only?           | Yes         |
| Can the AI models run inside the company's own Azure account?  | Yes         |
| Can the assistant see AWS and Google Cloud, read-only?         | Yes         |
| Were attempts to change or delete resources blocked?           | Yes, 4 of 4 |

### **Risks and recommendations**

| **Risk**                                                                                                                                                 | **Recommendation**                                                                                     |
|----------------------------------------------------------------------------------------------------------------------------------------------------------|--------------------------------------------------------------------------------------------------------|
| **A tool's own "read-only" switch is not a security boundary.** One tool's read-only setting also hid features the lab needed, and it can be turned off. | Enforce read-only access in each cloud's permission system, and treat tool settings as a second layer. |
| **Managing a resource is not the same as using it.** An owner could deploy AI models but not use them until a separate, narrow role was granted.         | Grant model access with its own role, scoped to one resource, and review it like any other access.     |
| **AI usage is billed per use.** Model calls cost money, and the most capable model costs the most.                                                       | Set a budget alert before deploying models, and use smaller models for routine tests.                  |
| **Purchases can be blocked by account settings.** Deploying the models first failed until a support ticket removed a purchase block.                     | Check marketplace and purchasing settings before a rollout date.                                       |

### **Cost**

The lab uses no always-on servers. AI models are billed per use, so an idle deployment has no usage charge. Key Vault and the Foundry resource are the only billable resources, and both are shared with later labs.

### **Limits of this result**

This was a lab with test users and one person's workstation. It shows the design works; it was not tested at production scale or with a team.

---

## **Technical Overview**

### **Architecture**

The lab is built in six stages. Each stage adds one capability and one identity.

| **Stage**  | **What it proves**                                                       | **Identity used**                                      |
|------------|--------------------------------------------------------------------------|--------------------------------------------------------|
| **Part 0** | Custom domains are verified; a user can be created, checked, and removed | Operator, delegated (device code)                      |
| **Part 1** | An app registration has Graph `User.Read.All` and a Key Vault secret     | Operator, Azure CLI                                    |
| **Part 2** | That app can sign in on its own and read users (read-only)               | `graph-connector`, app-only                            |
| **Part 3** | Claude Code can inspect Azure through a read-only MCP server             | `graph-connector` with Reader                          |
| **Part 4** | Claude Code runs on Claude models hosted in Microsoft Foundry            | Operator, Entra ID (no API key)                        |
| **Part 5** | Claude Code can inspect AWS and Google Cloud                             | `claude-mcp-readonly` AWS role and GCP service account |

```text
Claude Code ── Azure MCP ── graph-connector (Reader) ──────────────── Azure subscription
            ── aws MCP ──── mcp-proxy-for-aws ─ profile mcp-readonly ─ IAM role claude-mcp-readonly (ReadOnlyAccess)
            └─ gcloud MCP ─ gcloud CLI ─ impersonates ─────────────── service account claude-mcp-readonly (roles/viewer)

Claude Code on Foundry (separate workspace, --strict-mcp-config: no MCP servers)
            └─ Entra ID sign-in ─ Cognitive Services User ─ Claude Sonnet 5.5, Haiku 5.5, Opus 5.5 deployments
```

### **Identity and DNS foundation**

- **Custom domains:** `tiqs.net` (Google Cloud Domains and Cloud DNS) and `theinternationalquietstorm.com` (AWS Route 53), verified in Entra through public `MS=` TXT records.
- **Python and Microsoft Graph:** nine numbered scripts verify domains and DNS, create, check, and remove a test user, set up the app registration, and launch Claude Code in each mode.
- **One configuration file:** every script reads `lab1.env`; no tenant-specific value is hard-coded. The file is kept out of Git.

### **Guardrails in two layers**

1. **Cloud IAM is the boundary.** Azure Reader, AWS `ReadOnlyAccess`, and GCP `roles/viewer` each give an MCP server its own read-only identity, never the operator's login.
2. **Claude Code permission rules are the second layer.** Shell `az`, `aws`, and `gcloud` write commands ask first; deletes are denied outright, and reading `lab1.env`, `.env`, and key files is blocked.
3. **Isolation for the most powerful session.** The Foundry session runs as the operator, so it is launched in a separate workspace with no MCP servers (`--strict-mcp-config`) and its own deny rules. Four of four guardrail tests were blocked there.

### **Results**

| **Script**    | **Result**                                                             |
|---------------|------------------------------------------------------------------------|
| **`01`–`02`** | 3 of 3 domains verified; NS and TXT records public                     |
| **`03`–`05`** | Test user created, verified (`Account Enabled: True`), and removed     |
| **`06`–`07`** | App and Key Vault secret set up; app-only Graph read passed            |
| **`08`**      | Reader role found; Claude Code connected to the Azure MCP server       |
| **`09`**      | Preflight passed; Claude Sonnet 5.5 answered through Microsoft Foundry |
| **Part 5**    | Read-only MCP queries listed the Route 53 zone and the Cloud DNS zone  |

### **Engineering findings**

- **Data plane is not control plane.** Owner could deploy models but not call them; `Cognitive Services User`, scoped to one Foundry resource, was required.
- **Read-only flags can hide what you need.** The AWS MCP proxy's `--read-only` flag hid the tool that calls AWS APIs, so the flag was dropped and the IAM role became the boundary.
- **Organization policy shapes identity design.** Google Cloud rejected a Gmail account as an impersonator; an organization account was granted Token Creator instead.
- **User-scope servers leak into every folder.** Without `--strict-mcp-config`, the AWS and Google Cloud MCP servers would also have loaded in the Foundry workspace.
- **Graph returns less than you expect.** `accountEnabled` is omitted unless requested with `$select`.

**Stack:** Microsoft Entra ID · Microsoft Graph · Azure Key Vault · Azure RBAC · Microsoft Foundry · Claude Code · Model Context Protocol (MCP) · AWS IAM · AWS Route 53 · Google Cloud IAM · Cloud DNS · Python · Azure CLI · AWS CLI · gcloud CLI

Full steps, evidence, and troubleshooting: [**README.md**](README.md) and [**docs/RUNBOOK.md**](docs/RUNBOOK.md).

---

## **For Recruiters**

### **What this project is, in plain language**

Think of hiring a very fast new assistant and giving them a visitor badge.

| **In an office**                                          | **In this project**                                                               |
|-----------------------------------------------------------|-----------------------------------------------------------------------------------|
| A visitor badge lets someone look around, not take things | The AI assistant gets read-only access to each cloud                              |
| Each building issues its own visitor badge                | Microsoft, AWS, and Google Cloud each give the assistant its own limited identity |
| Some rooms stay locked even when a manager walks them in  | Delete and change commands stay blocked, even under a full-rights account         |
| The office safe holds the only key                        | The one secret lives in Azure Key Vault, not in a file                            |

I connected an AI coding assistant to three cloud providers so it can answer questions about what is running, while making sure it cannot change or delete anything. I also ran the AI models inside a company Azure account, signed in with company credentials, and tested that the safety rules held.

### **What was proven**

- ✅ **Identity foundation:** two custom domains were verified, and a test user was created, checked, and removed by script.
- ✅ **Read-only automation:** an app read the company directory on its own, without the ability to change it.
- ✅ **AI with limits:** the AI assistant inspected Azure, AWS, and Google Cloud, each with read-only access.
- ✅ **Company-hosted AI:** Claude models ran in Microsoft Foundry under company sign-in, with no separate API key.
- ✅ **Guardrails held:** 4 of 4 attempts to break the safety rules were blocked.

### **Skills this project shows**

| **Skill (common job-posting term)**                     | **Where it shows up in this project**                                                     |
|---------------------------------------------------------|-------------------------------------------------------------------------------------------|
| **AI platform engineering and AI governance**           | Deployed Claude models in Microsoft Foundry and put guardrails around an AI agent         |
| **Model Context Protocol (MCP) and agentic AI**         | Connected Claude Code to Azure, AWS, and Google Cloud through MCP servers                 |
| **Identity and Access Management (IAM)**                | Gave each tool its own identity with only the access it needed                            |
| **Zero Trust and least privilege**                      | Read-only roles in three clouds; deletes blocked in two layers                            |
| **Multi-cloud (Azure, AWS, Google Cloud)**              | Worked across all three, including DNS in AWS and Google Cloud                            |
| **Secrets management**                                  | Stored the only secret in Azure Key Vault; no secrets on disk                             |
| **Microsoft Graph and automation (Python)**             | Nine scripts that set up, verify, and clean up identities and access                      |
| **DNS and domain management**                           | Verified custom domains with TXT records in Route 53 and Cloud DNS                        |
| **Troubleshooting**                                     | Solved permission, policy, purchasing, and tooling problems across three clouds           |
| **Cloud cost control**                                  | No always-on servers; per-use AI billing; smaller models for tests                        |

**Roles this work relates to:** AI Platform Engineer, Cloud Engineer, Cloud Security Engineer, Identity and Access Management (IAM) Engineer, and DevSecOps Engineer.

**Scope, stated plainly:** this is a training lab on one workstation with test users. It was not run at production scale.

---

## **About the Author**

| **Role**         | **Name**                                                                                                |
|------------------|---------------------------------------------------------------------------------------------------------|
| **Author**       | T.I.Q.S.                                                                                                |
| **Course**       | TheoWAF, Class 7.5                                                                                      |
| **Repository**   | [**tiqsclass6/class-7-5-azure-labs**](https://github.com/tiqsclass6/class-7-5-azure-labs/tree/sso-labs) |
| **Last Updated** | December 14, 2026                                                                                       |
