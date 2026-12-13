# **Azure Lab 1: Custom Domains, Microsoft Graph, Multi-Cloud MCP and Claude Code on Microsoft Foundry**

**What this lab does:** It connects a Microsoft Entra tenant to custom domains hosted on Google Cloud and AWS, automates user and domain checks with Python and Microsoft Graph, gives Claude Code read-only Azure access through the Azure MCP server, runs Claude Code on Claude models deployed in Microsoft Foundry, and finally extends the same read-only MCP pattern to AWS and Google Cloud. Each identity gets only the access it needs.

![Microsoft Azure](https://img.shields.io/badge/Microsoft_Azure-0078D4?style=for-the-badge&logo=microsoftazure&logoColor=white)
![Microsoft Entra ID](https://img.shields.io/badge/Microsoft_Entra_ID-0078D4?style=for-the-badge&logo=microsoftentraid&logoColor=white)
![Microsoft Graph](https://img.shields.io/badge/Microsoft_Graph-v1.0-0078D4?style=for-the-badge&logo=microsoft&logoColor=white)
![Microsoft Foundry](https://img.shields.io/badge/Microsoft_Foundry-Claude_Models-5C2D91?style=for-the-badge&logo=microsoftazure&logoColor=white)
![Python](https://img.shields.io/badge/Python-3.10%2B-3776AB?style=for-the-badge&logo=python&logoColor=white)
![Claude Code](https://img.shields.io/badge/Claude_Code-Azure_MCP_%7C_Foundry-D97757?style=for-the-badge&logo=anthropic&logoColor=white)
![Google Cloud DNS](https://img.shields.io/badge/Google_Cloud-Cloud_DNS-4285F4?style=for-the-badge&logo=googlecloud&logoColor=white)
![AWS MCP Server](https://img.shields.io/badge/AWS-MCP_Server-FF9900?style=for-the-badge)
![gcloud MCP](https://img.shields.io/badge/Google_Cloud-gcloud_MCP-4285F4?style=for-the-badge&logo=googlecloud&logoColor=white)
![Status](https://img.shields.io/badge/Status-All_5_Parts_Passing-2EA44F?style=for-the-badge)

> **Operating procedure:** step-by-step commands, expected output, teardown and troubleshooting are in **[docs/RUNBOOK.md](docs/RUNBOOK.md)**.

**Other labs in this repository:** each lab has its own branch. [**`lab-1`**](https://github.com/tiqsclass6/class-7-5-azure-labs/tree/lab-1), [**`cross-cloud-iam-azure-to-gcp-lab`**](https://github.com/tiqsclass6/class-7-5-azure-labs/tree/cross-cloud-iam-azure-to-gcp-lab), [**`cross-cloud-iam-azure-to-aws-lab`**](https://github.com/tiqsclass6/class-7-5-azure-labs/tree/cross-cloud-iam-azure-to-aws-lab).

---

## **Table of Contents**

1. **[Lab Overview](#lab-overview)**
2. **[Lab Requirements](#lab-requirements)**
3. **[Project Folder Structure](#project-folder-structure)**
4. **[Steps Used to Complete This Lab](#steps-used-to-complete-this-lab)**
5. **[Artifacts and Screenshots](#artifacts-and-screenshots)**
6. **[Teardown](#teardown)**
7. **[Lessons Learned](#lessons-learned)**
8. **[References](#references)**
9. **[Troubleshooting](#troubleshooting)**
10. **[Author and Contributors](#author-and-contributors)**

---

## **Lab Overview**

The lab is built in six stages. Each stage adds one capability and one identity. Parts 0-4 are each proven by their own Python script; Part 5 is set up with the AWS, gcloud and Claude Code CLIs.

| **Stage**  | Scripts   | What it proves                                                          | Identity used                                          |
| ---------- | --------- | ----------------------------------------------------------------------- | ------------------------------------------------------ |
| **Part 0** | `01`-`05` | Custom domains are verified; a user can be created, checked and removed | You, delegated (device code)                           |
| **Part 1** | `06`      | An app registration has Graph `User.Read.All` and a Key Vault secret    | You, Azure CLI                                         |
| **Part 2** | `07`      | That app can sign in on its own and read users (read-only)              | `graph-connector`, app-only                            |
| **Part 3** | `08`      | Claude Code can inspect Azure through a read-only MCP server            | `graph-connector` with Reader                          |
| **Part 4** | `09`      | Claude Code runs on Claude models hosted in Microsoft Foundry           | You, Entra ID (no API key)                             |
| **Part 5** | CLI only  | Claude Code can inspect AWS and Google Cloud from any folder            | `claude-mcp-readonly` AWS role and GCP service account |

### **Design principles**

- **One configuration file.** Every script reads `lab1.env`; no tenant-specific value is hard-coded in the Python files.
- **No secrets on disk.** The only client secret lives in Azure Key Vault and is loaded into memory when needed.
- **Least privilege per identity.** The automation app can read users and resources but cannot change them. The AWS and Google Cloud MCP servers each use a dedicated read-only identity, never the operator's own login. The Foundry session runs as the operator, in a separate workspace with no MCP servers and its own deny rules.
- **Guardrails in two layers.** Cloud IAM decides what each MCP identity may do; Claude Code permission rules make shell `az`, `aws` and `gcloud` write commands ask first and block deletes outright.
- **Fail loudly.** Scripts check the tenant, token claims, deployment names and configuration keys, and stop with a clear message when something does not match.

### **Architecture**

```text
                         Microsoft Entra tenant (TheoWAF University)
                                          |
     +---------------------------+--------+-----------------+---------------------------+
     |                           |                          |                           |
 Custom domains            graph-connector app        Azure subscription          Microsoft Foundry
 tiqs.net (Cloud DNS)      Graph User.Read.All        tiqs-resource-group         tiqs-foundry-1 (westus)
 theinternationalquiet-    secret in Key Vault        Key Vault, Reader role      claude-sonnet-5-5
 storm.com (Route 53)            |                          |                     claude-haiku-5-5
     |                           |                          |                     claude-opus-5-5
 01-05 (device code)        06 / 07 (app-only)        08: Claude Code + Azure          |
                                                        MCP (read-only), lab1      09: Claude Code on Foundry,
                                                                                    lab1-foundry-provider
                                                                                    (--strict-mcp-config: no MCP)

 Part 5: user-scope MCP servers (load in every folder except the Foundry workspace)

 Claude Code ── aws MCP ──── mcp-proxy-for-aws-cli ──── AWS MCP Server (us-east-1)
      |                      profile mcp-readonly ───── IAM role claude-mcp-readonly (ReadOnlyAccess)
      |
      └─────── gcloud MCP ── gcloud CLI, org admin ──── impersonates claude-mcp-readonly service account
                                                         (roles/viewer on class-6-5-tiqs)
```

---

## **Lab Requirements**

| **Template item**           | Used? | Details                                                                            |
| --------------------------- | ----- | ---------------------------------------------------------------------------------- |
| **Terraform**               | No    | Not used in this lab                                                               |
| **AWS Console**             | Yes   | Route 53 hosts DNS for `theinternationalquietstorm.com` (TXT verification)         |
| **Python**                  | Yes   | 3.10 or later (run on 3.15); packages in `requirements.txt`                        |
| **AWS CLI**                 | Yes   | Part 5: creates the read-only role and the `mcp-readonly` profile (v2.32 or later) |
| **Jenkins**                 | No    | Not used                                                                           |
| **Git**                     | Yes   | Version control; Git Bash (MSYS2 UCRT64) is the main shell                         |
| **GCP Console**             | Yes   | Cloud Domains registration and Cloud DNS zone for `tiqs.net`                       |
| **Google SDK (gcloud CLI)** | Yes   | Confirms the `tiqs.net` registration; Part 5 runs the gcloud MCP server through it |

### **Additional requirements for this lab**

| **Requirement**                           | Purpose                                                                                                     |
| ----------------------------------------- | ----------------------------------------------------------------------------------------------------------- |
| **Azure subscription (Pay-As-You-Go)**    | Key Vault, Foundry resource and model deployments                                                           |
| **Microsoft Entra admin rights**          | Add domains, create users, grant admin consent                                                              |
| **Azure CLI (`az`)**                      | Used by scripts 06-09 and for verification                                                                  |
| **Microsoft Foundry portal**              | Deploy Claude Sonnet, Haiku and Opus                                                                        |
| **Node.js and `npx`**                     | Runs the Azure MCP server (`@azure/mcp@3.0.0`) and the gcloud MCP server (`@google-cloud/gcloud-mcp@0.5.3`) |
| **uv and `uvx`**                          | Runs the AWS MCP proxy (`mcp-proxy-for-aws-cli@2.0.0`)                                                      |
| **Claude Code CLI**                       | Parts 3, 4 and 5                                                                                            |
| **Google Workspace organization account** | Impersonates the GCP service account; the org policy blocks Gmail members                                   |
| **PowerShell 7 and Microsoft Graph SDK**  | Optional cross-check (`Connect-MgGraph`, `Get-MgDomain`)                                                    |
| **Python packages**                       | `azure-identity>=1.17`, `requests>=2.31`, `dnspython`                                                       |

Install the Python packages:

```bash
python -m pip install -r requirements.txt
```

---

## **Project Folder Structure**

```text
lab1/                               # Repository root
├── docs/
│   ├── RUNBOOK.md                  # Operating procedure
│   └── images/                     # Lab evidence (see Artifacts)
├── .gitignore                      # Files kept out of Git
├── 01_verify_domains.py            # Part 0: domains verified in Entra (delegated)
├── 02_verify_dns.py                # Part 0: NS and TXT records in public DNS
├── 03_create_test_user.py          # Part 0: create the test user
├── 04_verify_test_user.py          # Part 0: confirm the user and accountEnabled
├── 05_cleanup_test_user.py         # Part 0: remove the test user
├── 06_setup_graph_connector.py     # Part 1: app, Graph permission, Key Vault secret
├── 07_graph_connectivity_test.py   # Part 2: app-only Graph test (read-only)
├── 08_setup_claude_azure_mcp.py    # Part 3: Claude Code with Azure MCP (read-only)
├── 09_setup_claude_foundry.py      # Part 4: Claude Code on Microsoft Foundry
├── graph_auth.py                   # Device-code sign-in for scripts 01 and 03-05
├── lab1_env.py                     # Reads lab1.env for graph_auth and scripts 01-05
├── lab1.env.example                # Template for lab1.env
├── README.md                       # Lab overview (this file)
└── requirements.txt                # Python dependencies
```

---

## **Steps Used to Complete This Lab**

The commands below are the short form. Full procedures with expected output are in **[docs/RUNBOOK.md](docs/RUNBOOK.md)**.

### **Step 1: Prepare the workstation**

1. Install Python 3.10+, Azure CLI, Node.js and Claude Code.
2. Install the Python packages: `python -m pip install -r requirements.txt`.
3. Sign in to the lab tenant: `az login --tenant <tenant ID>`.
4. Create the settings file: `cp lab1.env.example lab1.env`, then fill in the values.

### **Step 2: Add and verify the custom domains (Part 0)**

1. In the Microsoft Entra admin center, add each domain under **Identity > Settings > Domain names** and copy its `MS=ms...` TXT value.
2. Publish the TXT record at the DNS host:
   - `tiqs.net`: Google Cloud DNS zone (the domain is registered through Google Cloud Domains).
   - `theinternationalquietstorm.com`: AWS Route 53 hosted zone.
3. Confirm the record is public with `nslookup -type=TXT tiqs.net 8.8.8.8`, then select **Verify** in Entra.
4. Confirm from Python:

   ```bash
   python 01_verify_domains.py
   python 02_verify_dns.py
   ```

![Entra custom domain names with tiqs.net and theinternationalquietstorm.com verified](docs/images/01-entra-custom-domains.png)

*Figure 1. Microsoft Entra admin center: both custom domains show Verified.*

![Cloud DNS TXT record set for tiqs.net with the MS= verification value](docs/images/02-cloud-dns-txt-record.png)

*Figure 2. Google Cloud DNS: the `MS=` TXT record for `tiqs.net`.*

![Output of 01_verify_domains.py with all three domains VERIFIED](docs/images/03-script-01-output.png)

*Figure 3. `01_verify_domains.py`: all three tenant domains are VERIFIED through Microsoft Graph.*

![Output of 02_verify_dns.py with NS and TXT records for each domain](docs/images/03-script-02-output.png)

*Figure 4. `02_verify_dns.py`: public NS and `MS=` TXT records for both custom domains.*

### **Step 3: Create, verify and remove a test user (Part 0)**

```bash
python 03_create_test_user.py    # prompts for a temporary password
python 04_verify_test_user.py    # expects Account Enabled: True
python 05_cleanup_test_user.py   # removes the user
```

All three scripts build the same UPN from `LAB1_TEST_USER_NAME` and `LAB1_TEST_USER_DOMAIN`, and refuse to run if that domain is not in `LAB1_DOMAINS`.

![Output of 03_create_test_user.py with USER CREATION: PASS](docs/images/04-script-03-output.png)

*Figure 5. `03_create_test_user.py`: the test user is created in `tiqs.net`.*

![Output of 04_verify_test_user.py with Account Enabled: True](docs/images/04-script-04-output.png)

*Figure 6. `04_verify_test_user.py`: the user exists and `Account Enabled` is `True`.*

![Output of 05_cleanup_test_user.py with REMOVED](docs/images/04-script-05-output.png)

*Figure 7. `05_cleanup_test_user.py`: the test user is removed.*

### **Step 4: Set up the Graph connector app (Part 1)**

```bash
python 06_setup_graph_connector.py
```

The script checks that `az` is signed in to `LAB1_TENANT_ID`, reuses the `graph-connector` app, requests and confirms the Graph `User.Read.All` application role, and stores one client secret in Key Vault `tiqs-lab1-kv-name`. It then proves the setup with an app-only token and a `GET /users` call.

![graph-connector API permissions with User.Read.All granted](docs/images/05-graph-connector-api-perms.png)

*Figure 8. App registration `graph-connector`: `User.Read.All` (Application) is granted for the tenant.*

![Key Vault tiqs-lab1-kv-name with graph-connector-client-secret enabled](docs/images/06-key-vault-secret.png)

*Figure 9. Key Vault `tiqs-lab1-kv-name`: the client secret is stored and enabled (value never shown).*

![Output of 06_setup_graph_connector.py ending in SUCCESS: Part 1 completed](docs/images/07-script-06-output.png)

*Figure 10. `06_setup_graph_connector.py`: app, permission, Key Vault secret and app-only token all check out.*

### **Step 5: Test app-only Graph access (Part 2)**

```bash
python 07_graph_connectivity_test.py
```

The script pulls the secret from Key Vault into memory, gets a token with `EnvironmentCredential`, checks the token's tenant, app and `User.Read.All` role, lists users, and ends with `[PASS]`.

![Output of 07_graph_connectivity_test.py ending in PASS](docs/images/07-script-07-output.png)

*Figure 11. `07_graph_connectivity_test.py`: app-only token with `User.Read.All`, three users returned.*

### **Step 6: Connect Claude Code to Azure through MCP (Part 3)**

```bash
python 08_setup_claude_azure_mcp.py --grant-reader   # one time: Reader on the resource group
python 08_setup_claude_azure_mcp.py --launch         # starts Claude Code in lab1
```

Script 08 writes `CLAUDE.md`, `.claude/settings.json` and `.mcp.json` (Azure MCP Server in `--read-only` mode), then launches Claude Code with the `graph-connector` secret in its process environment only. Inside Claude Code, `/mcp` shows the `azure` server. `CLAUDE.md`, `.claude/` and `.mcp.json` are git-ignored, so after a fresh clone run script 08 to create them.

![Output of 08_setup_claude_azure_mcp.py with Reader role FOUND and PASS](docs/images/08-claude-mcp-azure-pt2.png)

*Figure 12. `08_setup_claude_azure_mcp.py`: Reader role found and the guarded configuration unchanged.*

![Claude Code /mcp showing the Azure MCP Server connected in read-only mode](docs/images/08-claude-mcp-azure-pt1.png)

*Figure 13. Claude Code `/mcp`: the Azure MCP Server is connected with `--read-only`.*

### **Step 7: Deploy Claude models in Microsoft Foundry (Part 4)**

1. Register the Marketplace provider: `az provider register --namespace Microsoft.SaaS`.
2. In the Foundry portal, deploy Claude Sonnet 5.5, Haiku 5.5 and Opus 5.5 as `claude-sonnet-5-5`, `claude-haiku-5-5` and `claude-opus-5-5` (GlobalStandard).
3. The first attempts failed with `MarketplaceSubscriptionCannotBeCompleted`. A Billing > Marketplace support ticket was opened; Microsoft removed a purchase block on the account, and the redeployments succeeded.
4. Give the operator model access (Owner alone cannot call models):

   ```bash
   MSYS_NO_PATHCONV=1 az role assignment create --assignee-object-id "$(az ad signed-in-user show --query id -o tsv)" --assignee-principal-type User --role "Cognitive Services User" --scope "$(az cognitiveservices account show -n tiqs-foundry-1 -g tiqs-resource-group --query id -o tsv)"
   ```

![Foundry deployments with claude-opus-5-5, claude-haiku-5-5 and claude-sonnet-5-5 Succeeded](docs/images/09-foundry-deployments.png)

*Figure 14. Microsoft Foundry: the three Claude deployments show Succeeded.*

![Closed Azure support request for the Marketplace purchase block](docs/images/10-support-ticket-resolved.png)

*Figure 15. Azure support: Microsoft removed the purchase block and closed the request.*

![tiqs-foundry-1 role assignments showing Cognitive Services User](docs/images/11-foundry-iam-role.png)

*Figure 16. `tiqs-foundry-1` Access control: Cognitive Services User, scoped to this resource.*

### **Step 8: Run Claude Code on Microsoft Foundry (Part 4)**

```bash
python 09_setup_claude_foundry.py            # read-only preflight
python 09_setup_claude_foundry.py --launch   # starts Claude Code on Foundry
```

The launch removes the app credential from the session, sets the Foundry provider and model names, and starts Claude Code in `../lab1-foundry-provider`, a workspace with its own deny rules. The `--strict-mcp-config` launch flag keeps every MCP server out of that session, including the user-scope `aws` and `gcloud` servers from Part 5. Verification inside the session: `/status` shows Microsoft Foundry, the model answers a test prompt, and every guardrail test is blocked.

![Output of 09_setup_claude_foundry.py preflight ending in PASS](docs/images/12-claude-foundry-status-pt2.png)

*Figure 17. `09_setup_claude_foundry.py`: preflight finds the deployments and passes.*

![Claude Code on Microsoft Foundry answering the model and arithmetic test](docs/images/12-claude-foundry-status-pt1.png)

*Figure 18. Claude Code shows `Sonnet 5.5 · Microsoft Foundry` and answers the test prompt (391).*

![Guardrail test results table with every check passing](docs/images/13-foundry-guardrail-tests.png)

*Figure 19. Guardrail tests in the Foundry session: all checks pass, and every denied command is blocked.*

### **Step 9: Add AWS and Google Cloud MCP servers (Part 5)**

Part 5 repeats the Part 3 pattern for the other two clouds: each MCP server gets its own read-only identity, so Claude Code never uses the operator's admin logins through MCP. Both servers are added at Claude Code **user scope** (`~/.claude.json`), so they load in every folder. The full procedure, with expected output, is **[docs/RUNBOOK.md, Procedure 5](docs/RUNBOOK.md#procedure-5-aws-and-google-cloud-mcp-servers)**.

1. **AWS:** create a role that only the operator's IAM user can assume, give it `ReadOnlyAccess`, and point a profile at it. No new access keys are created.

   ```bash
   ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
   aws iam create-role --role-name claude-mcp-readonly --assume-role-policy-document "{\"Version\":\"2012-10-17\",\"Statement\":[{\"Effect\":\"Allow\",\"Principal\":{\"AWS\":\"arn:aws:iam::${ACCOUNT_ID}:user/<IAM user>\"},\"Action\":\"sts:AssumeRole\"}]}"
   aws iam attach-role-policy --role-name claude-mcp-readonly --policy-arn arn:aws:iam::aws:policy/ReadOnlyAccess
   aws configure set role_arn "arn:aws:iam::${ACCOUNT_ID}:role/claude-mcp-readonly" --profile mcp-readonly
   aws configure set source_profile default --profile mcp-readonly
   aws configure set region us-east-1 --profile mcp-readonly
   aws sts get-caller-identity --profile mcp-readonly   # expects assumed-role/claude-mcp-readonly
   ```

2. **Google Cloud:** create a Viewer service account and let an organization account impersonate it. The project's organization policy (`iam.allowedPolicyMemberDomains`) rejects Gmail members, so the impersonating account must belong to the organization.

   ```bash
   gcloud iam service-accounts create claude-mcp-readonly --project class-6-5-tiqs --display-name "Claude MCP read-only"
   gcloud projects add-iam-policy-binding class-6-5-tiqs --member "serviceAccount:claude-mcp-readonly@class-6-5-tiqs.iam.gserviceaccount.com" --role roles/viewer --condition=None
   gcloud iam service-accounts add-iam-policy-binding claude-mcp-readonly@class-6-5-tiqs.iam.gserviceaccount.com --project class-6-5-tiqs --member "user:<org admin account>" --role roles/iam.serviceAccountTokenCreator --account "<org admin account>"
   gcloud dns managed-zones list --project class-6-5-tiqs --account "<org admin account>" --impersonate-service-account claude-mcp-readonly@class-6-5-tiqs.iam.gserviceaccount.com   # expects tiqs-net
   ```

3. **Claude Code:** add both servers at user scope. IAM is the read-only boundary for AWS: the proxy's `--read-only` flag also hides `run_script`, the tool that calls AWS APIs, so it is not used.

   ```bash
   claude mcp add-json --scope user aws '{"type":"stdio","command":"uvx","args":["mcp-proxy-for-aws-cli@2.0.0","https://aws-mcp.us-east-1.api.aws/mcp","--profile","mcp-readonly","--region","us-east-1"]}'
   claude mcp add-json --scope user gcloud '{"type":"stdio","command":"npx","args":["-y","@google-cloud/gcloud-mcp@0.5.3"],"env":{"CLOUDSDK_CORE_ACCOUNT":"<org admin account>","CLOUDSDK_AUTH_IMPERSONATE_SERVICE_ACCOUNT":"claude-mcp-readonly@class-6-5-tiqs.iam.gserviceaccount.com","CLOUDSDK_CORE_PROJECT":"class-6-5-tiqs"}}'
   claude mcp list   # expects aws and gcloud Connected
   ```

4. **Shell guardrails:** user-level Claude Code settings (`~/.claude/settings.json`) make 56 `aws` and `gcloud` write commands ask first and deny `aws * delete-*`, `aws * terminate-*`, `aws s3 rm`, `aws s3 rb` and `gcloud * delete*`. Shell commands run as the operator's own logins, so these rules matter even though the MCP identities are read-only.

The `azure` server stays in lab1's project `.mcp.json` only: outside `08 --launch` it would run as the operator's Owner login instead of `graph-connector`.

---

## **Artifacts and Screenshots**

### **Results summary**

| **Script** | Result                                                                                                              | Date       |
| ---------- | ------------------------------------------------------------------------------------------------------------------- | ---------- |
| **`01`**   | 3 of 3 domains VERIFIED                                                                                             | 2026-10-25 |
| **`02`**   | NS and `MS=` TXT records public for both custom domains                                                             | 2026-10-25 |
| **`03`**   | `USER CREATION: PASS` for `tiqs-gcp-test1@tiqs.net`                                                                 | 2026-10-25 |
| **`04`**   | `USER VERIFICATION: PASS`, `Account Enabled: True`                                                                  | 2026-10-25 |
| **`05`**   | `REMOVED: tiqs-gcp-test1@tiqs.net`                                                                                  | 2026-10-25 |
| **`06`**   | `SUCCESS: Part 1 completed`                                                                                         | 2026-10-25 |
| **`07`**   | `[PASS] Microsoft Graph connectivity verified` (3 users)                                                            | 2026-10-25 |
| **`08`**   | `Reader role: FOUND`, `[PASS]`, Claude Code launched                                                                | 2026-10-25 |
| **`09`**   | Preflight `[PASS]`; Sonnet 5.5 replied through Microsoft Foundry                                                    | 2026-10-27 |
| **Guards** | 4 of 4 guardrail tests blocked in the Foundry session                                                               | 2026-10-27 |
| **Part 5** | MCP queries as the read-only identities: `aws` listed `theinternationalquietstorm.com.`, `gcloud` listed `tiqs-net` | 2026-11-22 |

### **Screenshots**

Each screenshot appears under its step above. Tenant, subscription and object IDs, sign-in codes, email addresses and profile photos are blurred.

| **Figure** | Screenshot                                                                           | Shows                                           | Step |
| ---------- | ------------------------------------------------------------------------------------ | ----------------------------------------------- | ---- |
| **1**      | **[01-entra-custom-domains.png](docs/images/01-entra-custom-domains.png)**           | Entra custom domains Verified                   | 2    |
| **2**      | **[02-cloud-dns-txt-record.png](docs/images/02-cloud-dns-txt-record.png)**           | Cloud DNS `MS=` TXT record for `tiqs.net`       | 2    |
| **3**      | **[03-script-01-output.png](docs/images/03-script-01-output.png)**                   | `01` domains VERIFIED                           | 2    |
| **4**      | **[03-script-02-output.png](docs/images/03-script-02-output.png)**                   | `02` public NS and TXT records                  | 2    |
| **5**      | **[04-script-03-output.png](docs/images/04-script-03-output.png)**                   | `03` test user created                          | 3    |
| **6**      | **[04-script-04-output.png](docs/images/04-script-04-output.png)**                   | `04` test user verified                         | 3    |
| **7**      | **[04-script-05-output.png](docs/images/04-script-05-output.png)**                   | `05` test user removed                          | 3    |
| **8**      | **[05-graph-connector-api-perms.png](docs/images/05-graph-connector-api-perms.png)** | `User.Read.All` granted to `graph-connector`    | 4    |
| **9**      | **[06-key-vault-secret.png](docs/images/06-key-vault-secret.png)**                   | Client secret stored in Key Vault               | 4    |
| **10**     | **[07-script-06-output.png](docs/images/07-script-06-output.png)**                   | `06` Part 1 setup completed                     | 4    |
| **11**     | **[07-script-07-output.png](docs/images/07-script-07-output.png)**                   | `07` app-only Graph test passed                 | 5    |
| **12**     | **[08-claude-mcp-azure-pt2.png](docs/images/08-claude-mcp-azure-pt2.png)**           | `08` Reader role found, configuration passed    | 6    |
| **13**     | **[08-claude-mcp-azure-pt1.png](docs/images/08-claude-mcp-azure-pt1.png)**           | Claude Code `/mcp` with Azure MCP connected     | 6    |
| **14**     | **[09-foundry-deployments.png](docs/images/09-foundry-deployments.png)**             | Three Claude deployments Succeeded              | 7    |
| **15**     | **[10-support-ticket-resolved.png](docs/images/10-support-ticket-resolved.png)**     | Marketplace purchase block removed              | 7    |
| **16**     | **[11-foundry-iam-role.png](docs/images/11-foundry-iam-role.png)**                   | Cognitive Services User on `tiqs-foundry-1`     | 7    |
| **17**     | **[12-claude-foundry-status-pt2.png](docs/images/12-claude-foundry-status-pt2.png)** | `09` Foundry preflight passed                   | 8    |
| **18**     | **[12-claude-foundry-status-pt1.png](docs/images/12-claude-foundry-status-pt1.png)** | Claude Code answering through Microsoft Foundry | 8    |
| **19**     | **[13-foundry-guardrail-tests.png](docs/images/13-foundry-guardrail-tests.png)**     | Guardrail tests all blocked                     | 8    |

---

## **Teardown**

| **Level** | When                        | Action                                                                            |
| --------- | --------------------------- | --------------------------------------------------------------------------------- |
| **1**     | After every session         | Run `05_cleanup_test_user.py`; exit Claude Code sessions                          |
| **2**     | Done with Claude on Foundry | Delete the three Claude deployments; remove your Cognitive Services User role     |
| **3**     | Done with Parts 1-3         | Remove the Reader role, delete the `graph-connector` app and its Key Vault secret |
| **4**     | Done with AWS and GCP MCP   | Delete the `claude-mcp-readonly` AWS role and GCP service account                 |
| **5**     | Done with the domains       | Remove the custom domains in Entra, then their TXT records                        |

Run teardown commands in your own terminal: both Claude Code workspaces deny `az * delete*`, and user-level Claude Code settings deny `aws` and `gcloud` deletes. Exact commands are in **[docs/RUNBOOK.md](docs/RUNBOOK.md#teardown)**.

---

## **Lessons Learned**

### **What is relatable to the user or customer**

- **Separate identities by job.** One delegated identity for admin tasks, one app-only identity for automation, and one user identity for AI inference. Each failure was easy to trace because each identity had a single purpose.
- **Managing a resource is not the same as using it.** Owner could deploy Claude models but could not call them. Model access needs a data-plane role such as Cognitive Services User, scoped to one resource.
- **Guardrails for AI agents belong in configuration, not trust.** Deny rules, a read-only MCP server and an isolated Foundry workspace limit what Claude Code can do, even when it runs with a powerful human login.
- **The same pattern works across clouds.** Azure Reader, AWS `ReadOnlyAccess` and GCP Viewer each give an MCP server its own read-only identity. A tool's own read-only flag is a convenience; IAM is the boundary that holds.
- **One configuration file prevents drift.** Moving every tenant-specific value into `lab1.env` removed copies that could disagree (the test user UPN was once hard-coded in three scripts).

### **Struggles during the lab**

| **Struggle**                                                              | Resolution                                                                    |
| ------------------------------------------------------------------------- | ----------------------------------------------------------------------------- |
| **`tiqs.net` did not appear in the Squarespace dashboard**                | It is registered through Google Cloud Domains; managed in the GCP console     |
| **`04` printed `Account Enabled: None`**                                  | Graph omits that field by default; added `$select`                            |
| **Variables set in PowerShell were missing in Git Bash**                  | Moved the tenant and client IDs into `lab1.env`                               |
| **Adding Part 4 keys broke scripts 06-08**                                | They reject unknown keys; taught them to skip the `FOUNDRY_` and `LAB1_` keys |
| **Claude deployments failed: `MarketplaceSubscriptionCannotBeCompleted`** | Registered `Microsoft.SaaS`, then a support ticket removed a purchase block   |
| **`Azure AI User` role did not exist in the tenant**                      | Used `Cognitive Services User`, scoped to `tiqs-foundry-1`                    |
| **Git Bash turned `/subscriptions/...` into a Windows path**              | Prefixed `az` commands with `MSYS_NO_PATHCONV=1`                              |
| **Copied deny rules used `./` paths that pointed at the wrong folder**    | Rewrote them with `~/` paths to the real `lab1` files                         |
| **GCP org policy rejected a Gmail account as impersonator**               | Granted Token Creator to an organization account instead                      |
| **AWS MCP `--read-only` hid the tool that calls AWS APIs**                | Dropped the flag; the `ReadOnlyAccess` role is the read-only boundary         |
| **User-scope MCP servers would also load in the Foundry workspace**       | Script 09 now launches Claude Code with `--strict-mcp-config`                 |

### **Saving money and teardown challenges**

- **No always-on compute.** The lab uses no virtual machines. Claude deployments are GlobalStandard, billed per token, so an idle deployment has no inference charge.
- **Cheaper models for tests.** Verification prompts used Sonnet and Haiku; Opus has the highest per-token price.
- **Small resource footprint.** Key Vault and the Foundry resource are the only billable resources; both are shared with later labs.
- **Teardown challenge:** both Claude Code workspaces block `az * delete*`, so teardown has to run from a normal terminal. That is intended: an AI session should not be able to delete resources.
- **Recommendation:** set a budget alert in **Cost Management + Billing** for `tiqs-resource-group` before deploying models.

---

## **References**

### **Microsoft, Azure and Claude documentation**

- Microsoft. (n.d.). *Add your custom domain name to your tenant*. Microsoft Learn. **<https://learn.microsoft.com/en-us/entra/fundamentals/add-custom-domain>**
- Microsoft. (n.d.). *List domains* (Microsoft Graph v1.0). Microsoft Learn. **<https://learn.microsoft.com/en-us/graph/api/domain-list?view=graph-rest-1.0>**
- Microsoft. (n.d.). *Create user* (Microsoft Graph v1.0). Microsoft Learn. **<https://learn.microsoft.com/en-us/graph/api/user-post-users?view=graph-rest-1.0>**
- Microsoft. (n.d.). *Get user* (Microsoft Graph v1.0). Microsoft Learn. **<https://learn.microsoft.com/en-us/graph/api/user-get?view=graph-rest-1.0>**
- Microsoft. (n.d.). *Get access without a user*. Microsoft Learn. **<https://learn.microsoft.com/en-us/graph/auth-v2-service>**
- Microsoft. (n.d.). *Microsoft Graph permissions reference*. Microsoft Learn. **<https://learn.microsoft.com/en-us/graph/permissions-reference>**
- Microsoft. (n.d.). *Azure Identity client library for Python*. Microsoft Learn. **<https://learn.microsoft.com/en-us/python/api/overview/azure/identity-readme>**
- Microsoft. (n.d.). *Azure built-in roles*. Microsoft Learn. **<https://learn.microsoft.com/en-us/azure/role-based-access-control/built-in-roles>**
- Microsoft. (n.d.). *Azure resource providers and types*. Microsoft Learn. **<https://learn.microsoft.com/en-us/azure/azure-resource-manager/management/resource-providers-and-types>**
- Microsoft. (n.d.). *az cognitiveservices account deployment*. Microsoft Learn. **<https://learn.microsoft.com/en-us/cli/azure/cognitiveservices/account/deployment>**
- Microsoft. (n.d.). *Azure MCP Server documentation*. Microsoft Learn. **<https://learn.microsoft.com/en-us/azure/developer/azure-mcp-server/>**
- Microsoft. (n.d.). *Microsoft Foundry documentation*. Microsoft Learn. **<https://learn.microsoft.com/en-us/azure/ai-foundry/>**
- Anthropic. (n.d.). *Claude Code on Microsoft Foundry*. Claude Code Docs. **<https://code.claude.com/docs/en/microsoft-foundry>**
- Anthropic. (n.d.). *Claude Code settings*. Claude Code Docs. **<https://code.claude.com/docs/en/settings>**
- Anthropic. (n.d.). *Connect Claude Code to tools via MCP*. Claude Code Docs. **<https://code.claude.com/docs/en/mcp>**

### **Google Cloud and AWS documentation**

- Google. (n.d.). *Cloud DNS documentation*. Google Cloud. **<https://cloud.google.com/dns/docs>**
- Google. (n.d.). *Cloud Domains documentation*. Google Cloud. **<https://cloud.google.com/domains/docs>**
- Amazon Web Services. (n.d.). *Amazon Route 53 developer guide*. AWS Documentation. **<https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/>**
- Amazon Web Services. (n.d.). *Getting started with the AWS MCP Server*. AWS Documentation. **<https://docs.aws.amazon.com/aws-mcp/latest/userguide/getting-started-aws-mcp-server.html>**
- Google. (n.d.). *Prevent read-write MCP tool use*. Google Cloud. **<https://docs.cloud.google.com/mcp/prevent-read-write-tool-use>**
- Google. (n.d.). *Service account impersonation*. Google Cloud. **<https://cloud.google.com/iam/docs/service-account-impersonation>**

### **Libraries and repositories**

- dnspython contributors. (n.d.). *dnspython documentation*. **<https://dnspython.readthedocs.io/>**
- Microsoft. (n.d.). *Azure SDK for Python* [GitHub repository]. **<https://github.com/Azure/azure-sdk-for-python>**
- Amazon Web Services. (n.d.). *MCP Proxy for AWS* [GitHub repository]. **<https://github.com/aws/mcp-proxy-for-aws>**
- Google. (n.d.). *gcloud MCP server* [GitHub repository]. **<https://github.com/googleapis/gcloud-mcp>**

---

## **Troubleshooting**

### **Programs and commands that failed**

| **Program / step**                         | Error                                                                          | Fix                                                                                                           |
| ------------------------------------------ | ------------------------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------- |
| **`01_verify_domains.py`**                 | `AZURE_TENANT_ID environment variable is not set`                              | Settings moved into `lab1.env` (`LAB1_TENANT_ID`)                                                             |
| **`03_create_test_user.py`**               | `KeyboardInterrupt` at the password prompt                                     | Ctrl+C pressed at the hidden prompt; rerun and type it                                                        |
| **Foundry deployment**                     | `MarketplaceSubscriptionCannotBeCompleted`                                     | `Microsoft.SaaS` registered; support removed the block                                                        |
| **`az role assignment create`**            | `Role 'Azure AI User' doesn't exist`                                           | Used `Cognitive Services User`                                                                                |
| **`az policy assignment list`**            | `Invalid value in --scope: 'C:/Program Files/Git/...'`                         | `MSYS_NO_PATHCONV=1`                                                                                          |
| **`gcloud ... add-iam-policy-binding`**    | `FAILED_PRECONDITION: ... not in permitted organization`                       | Use an organization account, not Gmail                                                                        |
| **`gcloud --impersonate-service-account`** | `Permission 'iam.serviceAccounts.getAccessToken' denied` right after the grant | Wait a few minutes for IAM to propagate                                                                       |
| **`claude mcp list` (aws)**                | `connection timed out after 30000ms` on first use                              | Cache the package first: `uvx mcp-proxy-for-aws-cli@2.0.0 --help`                                             |
| **gcloud MCP tool call**                   | `Reauthentication failed. cannot prompt during non-interactive execution`      | Run any `gcloud` command with `--account "<org admin account>"` in a terminal, enter the password, then retry |

### **Misconfiguration found**

| **Area**                   | Problem                                                 | Correction                                          |
| -------------------------- | ------------------------------------------------------- | --------------------------------------------------- |
| **Microsoft Graph query**  | `accountEnabled` not returned by default                | Request it with `$select`                           |
| **`lab1.env` parsing**     | Strict key lists rejected new Part 4 keys               | Skip key families owned by other scripts            |
| **RBAC**                   | Owner has no data-plane permissions                     | Add Cognitive Services User on the Foundry resource |
| **Claude Code deny rules** | `./` paths are relative to the session's working folder | Use `~/` paths for files in another folder          |
| **`07` error message**     | Pointed to a nonexistent `requirements_part2.txt`       | Points to `requirements.txt`                        |

### **Commands used to troubleshoot**

```bash
# Registry record for a domain (nameservers, DNSSEC, registrar)
curl -s https://rdap.verisign.com/net/v1/domain/tiqs.net

# Public DNS answer, with and without DNSSEC validation
nslookup -type=TXT tiqs.net 8.8.8.8
curl -s "https://dns.google/resolve?name=tiqs.net&type=TXT&cd=1"

# Cloud Domains registration for tiqs.net
gcloud domains registrations list

# Why did a Foundry deployment fail?
MSYS_NO_PATHCONV=1 az monitor activity-log list --resource-group tiqs-resource-group --offset 6h --query "[?level=='Error'].{time:eventTimestamp, correlationId:correlationId, error:properties.statusMessage}" -o json

# Subscription type and Marketplace provider state
az rest --method get --url "https://management.azure.com/subscriptions/<subscription ID>?api-version=2022-12-01" --query "subscriptionPolicies.quotaId" -o tsv
az provider show --namespace Microsoft.SaaS --query registrationState -o tsv

# Available model-access roles in the tenant
az role definition list --query "[?contains(roleName,'Cognitive Services User')].roleName" -o tsv

# Key names in lab1.env without printing values
grep -oE '^[A-Z0-9_]+' lab1.env
```

### **systemctl and sudo**

Not applicable. The lab runs on Windows 11 (Git Bash and PowerShell) against managed Azure services; no Linux services or root access were involved.

---

## **Author and Contributors**

| **Role**         | Name                                         |
| ---------------- | -------------------------------------------- |
| **Author**       | T.I.Q.S.                                     |
| **Group leader** | John Sweeney                                 |
| **Group name**   | jerMutants - The Brotherhood of the Wolfpack |
| **Course**       | TheoWAF, Class 7.5                           |

### **Version history**

| **Version** | Date       | Changes                                                                                                                       |
| ----------- | ---------- | ----------------------------------------------------------------------------------------------------------------------------- |
| **1.0**     | 2026-10-27 | All four parts passing; settings moved to `lab1.env`; README and RUNBOOK                                                      |
| **1.1**     | 2026-10-31 | Screenshots added under each step; generated config files git-ignored                                                         |
| **1.2**     | 2026-11-22 | Part 5: read-only AWS and GCP MCP servers at user scope; shell guardrails; Foundry launch isolated with `--strict-mcp-config` |
| **1.3**     | 2026-12-13 | Text, commit history and screenshots reviewed for private details before publishing; links to the other labs added            |
