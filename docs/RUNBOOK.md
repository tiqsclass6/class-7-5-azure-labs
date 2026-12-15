# **Runbook: Azure Lab 1 - Microsoft Entra, Microsoft Graph, Multi-Cloud MCP and Claude on Microsoft Foundry**

> **Scope:** Operating procedure for every script in this lab (`01`-`09`), in the order they are run, plus the Part 5 AWS and Google Cloud MCP setup.
> **Audience:** The operator re-running, verifying, troubleshooting or tearing down the lab.
> **Companion:** **[README.md](../README.md)** explains the purpose, design and lessons learned.

| Field        | Value                                                    |
| ------------ | -------------------------------------------------------- |
| Version      | 1.2                                                      |
| Last updated | 2026-12-13                                               |
| Owner        | T.I.Q.S.                                                 |
| Status       | All five parts verified live on 2026-10-25 to 2026-11-22 |

---

## **Table of Contents**

1. **[Environment Reference](#environment-reference)**
2. **[Prerequisites](#prerequisites)**
3. **[Configuration: lab1.env](#configuration-lab1env)**
4. **[Procedure 0: Custom Domains and Test User (01-05)](#procedure-0-custom-domains-and-test-user-01-05)**
5. **[Procedure 1: Graph Connector App (06)](#procedure-1-graph-connector-app-06)**
6. **[Procedure 2: App-Only Graph Connectivity Test (07)](#procedure-2-app-only-graph-connectivity-test-07)**
7. **[Procedure 3: Claude Code with Azure MCP (08)](#procedure-3-claude-code-with-azure-mcp-08)**
8. **[Procedure 4: Claude Code on Microsoft Foundry (09)](#procedure-4-claude-code-on-microsoft-foundry-09)**
9. **[Procedure 5: AWS and Google Cloud MCP Servers](#procedure-5-aws-and-google-cloud-mcp-servers)**
10. **[Full Verification Sequence](#full-verification-sequence)**
11. **[Teardown](#teardown)**
12. **[Troubleshooting](#troubleshooting)**
13. **[Guardrails and Files Not to Edit by Hand](#guardrails-and-files-not-to-edit-by-hand)**
14. **[Sign-off](#sign-off)**

---

## **Environment Reference**

IDs are shortened to their first block. The full values live in `lab1.env` (not committed) and in the Azure portal.

| Item                     | Value                                                      |
| ------------------------ | ---------------------------------------------------------- |
| Tenant                   | TheoWAF University (`3ea3f6e3-...`)                        |
| Subscription             | `tiqs-az-subscription` (`1a596f03-...`), Pay-As-You-Go     |
| Resource group           | `tiqs-resource-group`                                      |
| Key Vault                | `tiqs-lab1-kv-name`                                        |
| Key Vault secret         | `graph-connector-client-secret`                            |
| Entra app (app-only)     | `graph-connector` (`c3393769-...`)                         |
| Delegated sign-in client | Microsoft Graph Command Line Tools (`14d82eec-...`)        |
| Foundry resource         | `tiqs-foundry-1` (AIServices, S0, `westus`)                |
| Claude deployments       | `claude-sonnet-5-5`, `claude-haiku-5-5`, `claude-opus-5-5` |
| Deployment SKU           | GlobalStandard (pay per token)                             |
| Foundry workspace        | `azure-labs/lab1-foundry-provider` (sibling of `sso-labs`) |
| AWS MCP role             | IAM role `claude-mcp-readonly` (`ReadOnlyAccess`)          |
| AWS MCP profile          | `mcp-readonly` in `~/.aws/config` (assumes the role)       |
| AWS MCP endpoint         | `https://aws-mcp.us-east-1.api.aws/mcp`                    |
| GCP project              | `class-6-5-tiqs` (Cloud Domains and Cloud DNS)             |
| GCP MCP service account  | `claude-mcp-readonly@class-6-5-tiqs` (`roles/viewer`)      |
| AWS and GCP MCP config   | Claude Code user scope (`~/.claude.json`), every folder    |
| Lab admin account        | `<AZURE_ADMIN_UPN>`                                        |

### **Custom domains**

| Domain                              | DNS host                              | Verification TXT |
| ----------------------------------- | ------------------------------------- | ---------------- |
| `TheoWAFUniversity.onmicrosoft.com` | Microsoft (initial domain)            | Not required     |
| `tiqs.net`                          | Google Cloud DNS (`ns-cloud-e1`-`e4`) | `MS=ms93284451`  |
| `theinternationalquietstorm.com`    | AWS Route 53 (`awsdns`)               | `MS=ms73182061`  |

### **Identities and what each one can do**

| Identity                                  | Used by                               | Access                                                             |
| ----------------------------------------- | ------------------------------------- | ------------------------------------------------------------------ |
| You, delegated (device code)              | Scripts 01, 03, 04, 05                | Your Entra admin rights through Microsoft Graph                    |
| You, Azure CLI (`az login`)               | Scripts 06-09, shell `az`             | Owner on subscription; Cognitive Services User on `tiqs-foundry-1` |
| `graph-connector` (client secret)         | Script 07, Azure MCP in 08            | Graph `User.Read.All` (app-only); Reader on `tiqs-resource-group`  |
| You, AWS CLI and gcloud CLI               | Procedure 5, shell `aws` and `gcloud` | Your full AWS and Google Cloud rights                              |
| AWS role `claude-mcp-readonly`            | `aws` MCP server                      | `ReadOnlyAccess` in the AWS account                                |
| GCP service account `claude-mcp-readonly` | `gcloud` MCP server                   | `roles/viewer` on `class-6-5-tiqs` only                            |

---

## **Prerequisites**

| Requirement                    | Version / detail                                              | Check command                               |
| ------------------------------ | ------------------------------------------------------------- | ------------------------------------------- |
| Python                         | 3.10 or later (lab ran on 3.15)                               | `python --version`                          |
| Python packages                | From `requirements.txt`                                       | `python -m pip install -r requirements.txt` |
| Azure CLI                      | Signed in to the lab tenant                                   | `az account show -o table`                  |
| Node.js and npx                | Azure MCP server (08) and gcloud MCP server (Procedure 5)     | `npx --version`                             |
| Claude Code CLI                | On `PATH` (08, 09, Procedure 5)                               | `claude --version`                          |
| AWS CLI                        | 2.32 or later (Procedure 5)                                   | `aws --version`                             |
| uv and uvx                     | Runs the AWS MCP proxy (Procedure 5)                          | `uvx --version`                             |
| Google Cloud SDK               | Signed in with a Workspace organization account (Procedure 5) | `gcloud auth list`                          |
| Shell                          | Git Bash (MSYS2 UCRT64) or PowerShell 7                       | -                                           |
| Microsoft Graph PowerShell SDK | Optional cross-check only                                     | `Connect-MgGraph`, `Get-MgDomain`           |
| Network                        | HTTPS to Microsoft login, Graph, Azure                        | -                                           |

Sign in once per machine, in the shell you will run the scripts from:

```bash
az login --tenant <tenant ID>
```

> **Git Bash note:** Git Bash rewrites arguments that start with `/` into Windows paths. Prefix any `az` command that takes a `--scope /subscriptions/...` value with `MSYS_NO_PATHCONV=1`.

---

## **Configuration: lab1.env**

Every script reads its settings from `lab1.env` beside the scripts. The file is parsed as `KEY=value` lines and is never executed. Values in the file win over variables exported in the shell.

1. Copy the template once:

   ```bash
   cp lab1.env.example lab1.env
   ```

2. Fill in the values. The file never holds a secret; the client secret stays in Key Vault.

| Key                           | Read by        | Purpose                                                          |
| ----------------------------- | -------------- | ---------------------------------------------------------------- |
| `LAB1_TENANT_ID`              | graph_auth, 06 | Tenant for device-code sign-in; 06 checks `az` is in this tenant |
| `LAB1_DELEGATED_CLIENT_ID`    | graph_auth     | Public client for delegated sign-in (`14d82eec-...`)             |
| `LAB1_DOMAINS`                | 01, 02         | Comma-separated domains to verify                                |
| `LAB1_TEST_USER_NAME`         | 03, 04, 05     | Test user name (left of `@`)                                     |
| `LAB1_TEST_USER_DOMAIN`       | 03, 04, 05     | Test user domain; must appear in `LAB1_DOMAINS`                  |
| `LAB1_TEST_USER_DISPLAY_NAME` | 03             | Test user display name                                           |
| `GRAPH_APP_ID`                | 06, 07, 08     | `graph-connector` application (client) ID                        |
| `GRAPH_APP_NAME`              | 06, 08         | App display name (`graph-connector`)                             |
| `GRAPH_RESOURCE_GROUP`        | 06, 08, 09     | Resource group for Key Vault and the Reader role                 |
| `GRAPH_KV_NAME`               | 06, 07, 08     | Key Vault name                                                   |
| `GRAPH_SECRET_NAME`           | 06, 07, 08     | Key Vault secret name                                            |
| `GRAPH_CREATE_APP`            | 06             | `false` = reuse the existing app; never create one by accident   |
| `FOUNDRY_RESOURCE`            | 09             | Foundry resource name                                            |
| `FOUNDRY_RESOURCE_GROUP`      | 09             | Foundry resource group                                           |
| `FOUNDRY_BASE_URL`            | 09             | Optional; leave blank when `FOUNDRY_RESOURCE` is set             |
| `FOUNDRY_OPUS_DEPLOYMENT`     | 09             | Opus deployment name                                             |
| `FOUNDRY_SONNET_DEPLOYMENT`   | 09             | Sonnet deployment name                                           |
| `FOUNDRY_HAIKU_DEPLOYMENT`    | 09             | Haiku deployment name                                            |

1. Confirm the key names without printing values:

   ```bash
   grep -oE '^[A-Z0-9_]+' lab1.env
   ```

   Expected: 18 keys, the same names and order as `lab1.env.example`.

> Scripts 06-09 reject unknown keys to catch typos. They skip the `LAB1_` and `FOUNDRY_` families they do not use, so all keys can share one file.

---

## **Procedure 0: Custom Domains and Test User (01-05)**

**Goal:** Prove each custom domain is verified in Entra and published in public DNS, then create, verify and remove a test user on `tiqs.net`.

**Identity:** You, by device code. Each script prints a code; open `https://login.microsoft.com/device`, enter it and sign in as the lab admin.

### **0.1 Add and verify a custom domain (one time per domain)**

1. Microsoft Entra admin center: **Identity > Settings > Domain names > Add custom domain**.
2. Copy the `MS=ms...` TXT value Entra shows.
3. At the DNS host, create a TXT record at the apex (`@`) with that value and TTL 3600.
   - `tiqs.net`: Google Cloud console, **Network Services > Cloud DNS**, zone for `tiqs.net`.
   - `theinternationalquietstorm.com`: AWS Route 53 hosted zone.
4. Confirm the record is public:

   ```bash
   nslookup -type=TXT tiqs.net 8.8.8.8
   ```

5. Back in Entra, select **Verify**. If it fails right after a DNS change, wait 10-15 minutes and try again.

### **0.2 Verify domains in Entra (01)**

```bash
python 01_verify_domains.py
```

Expected:

```text
TheoWAFUniversity.onmicrosoft.com   VERIFIED        Managed
tiqs.net                            VERIFIED        Managed
theinternationalquietstorm.com      VERIFIED        Managed
```

### **0.3 Verify public DNS (02)**

```bash
python 02_verify_dns.py
```

Expected: NS and TXT records for each domain, including `MS=ms93284451` for `tiqs.net`. "No NS records published at this DNS label" is normal for the `onmicrosoft.com` domain.

### **0.4 Create, verify and remove the test user (03 > 04 > 05)**

Run the three scripts in order. All three build the same UPN from `lab1.env` (`tiqs-gcp-test1@tiqs.net`).

```bash
python 03_create_test_user.py
```

- Enter a temporary password at the prompt (input is hidden). The user must change it at first sign-in.
- Expected: `USER CREATION: PASS` and an Object ID.

```bash
python 04_verify_test_user.py
```

- Expected: `USER VERIFICATION: PASS`, the same Object ID as 03, and `Account Enabled: True`.

```bash
python 05_cleanup_test_user.py
```

- Expected: `REMOVED: tiqs-gcp-test1@tiqs.net`. `USER NOT FOUND` means it was already removed.

> Always finish with 05 so no test account is left in the tenant.

---

## **Procedure 1: Graph Connector App (06)**

**Goal:** Ensure the `graph-connector` app exists, holds the Graph `User.Read.All` application role with admin consent, and has a client secret stored only in Key Vault.

**Identity:** Your Azure CLI login. **This script can change Azure** (permissions, role assignment, a new client secret) when something is missing.

```bash
python 06_setup_graph_connector.py
```

| Step | What it does                                                                   | Changes Azure?        |
| ---- | ------------------------------------------------------------------------------ | --------------------- |
| 1    | Reads `az account show`; stops if the tenant differs from `LAB1_TENANT_ID`     | No                    |
| 2    | Finds the app by `GRAPH_APP_ID` (creates one only if `GRAPH_CREATE_APP=true`)  | Only when creating    |
| 3    | Requests `User.Read.All` (application) and `User.Read` (delegated)             | Only if missing       |
| 4    | Confirms the `User.Read.All` role is assigned; tries admin consent if not      | Only if missing       |
| 5    | Confirms the Key Vault exists; grants you Key Vault Secrets Officer if missing | Only if missing       |
| 6    | Reuses the Key Vault secret, or creates one app credential and stores it       | Only if no secret yet |
| 7    | Gets an app-only token and calls `GET /users`                                  | No                    |
| 8    | Prints the handoff values for Parts 2 and 3                                    | No                    |

Expected ending:

```text
VERIFIED: User.Read.All application role assigned to Microsoft Graph.
Reusing existing credential stored in Key Vault.
HTTP 200; Microsoft Graph users query succeeded.
SUCCESS: Part 1 completed. Tokens and credentials are not written to disk.
```

> If step 6 says it created a credential but could not store it, stop. Recover or revoke that credential before running again.

---

## **Procedure 2: App-Only Graph Connectivity Test (07)**

**Goal:** Read-only proof that `graph-connector` can sign in with its Key Vault secret and list users.

```bash
python 07_graph_connectivity_test.py
python 07_graph_connectivity_test.py --top 10
```

Expected:

```text
[ OK ] Config found (auth: Key Vault client secret)
[ OK ] Token acquired  tenant=3ea3f6e3-...  app=c3393769-...
       roles=['User.Read.All']
[ OK ] GET /users -> HTTP 200, 3 user(s) returned
[PASS] Microsoft Graph connectivity verified
```

| Exit code | Meaning                                       |
| --------- | --------------------------------------------- |
| 0         | Success                                       |
| 1         | Token not issued or token checks failed       |
| 2         | Graph call failed (prints a `request-id`)     |
| 3         | Configuration, Azure CLI or Key Vault problem |

---

## **Procedure 3: Claude Code with Azure MCP (08)**

**Goal:** Give Claude Code read-only Azure access through the Azure MCP server, running as `graph-connector`, with project guardrails.

1. One time only, grant `graph-connector` Reader on the resource group (needs RBAC admin rights):

   ```bash
   python 08_setup_claude_azure_mcp.py --grant-reader
   ```

2. Check the configuration without launching (safe to repeat):

   ```bash
   python 08_setup_claude_azure_mcp.py
   ```

   Expected: `Reader role: FOUND`, `CLAUDE.md: unchanged`, `.claude\settings.json: unchanged`, `.mcp.json: unchanged`, and `[PASS]`.

3. Launch Claude Code in `sso-labs` with the Key Vault secret in its process environment only:

   ```bash
   python 08_setup_claude_azure_mcp.py --launch
   ```

4. Inside Claude Code:
   - Run `/mcp` and approve the `azure` server on first use.
   - Ask it to list resource groups (Azure MCP, read-only).
   - Ask it to run `python 07_graph_connectivity_test.py` (allowed without a prompt).

> Do not run scripts 01-05 from inside this session. It sets `AZURE_CLIENT_ID` to `graph-connector`; scripts 01-05 sign in with their own `LAB1_` keys, but run them from a normal terminal to keep identities clear.

---

## **Procedure 4: Claude Code on Microsoft Foundry (09)**

**Goal:** Run Claude Code with Microsoft Foundry as the model provider, signed in as you through Entra ID, in an isolated workspace with no MCP servers.

### **4.1 One-time Azure setup**

1. **Register the Marketplace SaaS provider** (Claude models are Marketplace offers):

   ```bash
   az provider register --namespace Microsoft.SaaS
   az provider show --namespace Microsoft.SaaS --query registrationState -o tsv
   ```

   Repeat the second command until it prints `Registered`.

2. **Deploy the models** in the Foundry portal: **Discover > Models > Claude Sonnet 5.5 > Deploy > Custom settings**. Use the deployment name exactly as in `lab1.env`, accept the Marketplace terms, and deploy. Repeat for Haiku and Opus.

3. **Check the deployments:**

   ```bash
   az cognitiveservices account deployment list --name tiqs-foundry-1 --resource-group tiqs-resource-group --query "[].{Deployment:name,Model:properties.model.name,Version:properties.model.version,State:properties.provisioningState}" -o table
   ```

   Each Claude deployment must show `Succeeded`.

4. **Grant yourself model access.** Owner manages resources but cannot call models. Assign Cognitive Services User on the Foundry resource only:

   ```bash
   MSYS_NO_PATHCONV=1 az role assignment create --assignee-object-id "$(az ad signed-in-user show --query id -o tsv)" --assignee-principal-type User --role "Cognitive Services User" --scope "$(az cognitiveservices account show -n tiqs-foundry-1 -g tiqs-resource-group --query id -o tsv)"
   ```

   Wait 5-10 minutes for the role to take effect. (`Azure AI User` is not available in this tenant.)

### **4.2 Preflight and launch**

```bash
python 09_setup_claude_foundry.py
```

Expected: the Foundry resource found, all three deployment names found, and `[PASS] Local Foundry preflight completed`. The preflight changes nothing in Azure.

```bash
python 09_setup_claude_foundry.py --launch
```

The launch:

- removes `AZURE_CLIENT_ID`, `AZURE_CLIENT_SECRET`, `AZURE_CLIENT_CERTIFICATE_PATH` and any Foundry API key from the session, so inference uses your Entra sign-in;
- sets `CLAUDE_CODE_USE_FOUNDRY=1`, `ANTHROPIC_FOUNDRY_RESOURCE` and the three `ANTHROPIC_DEFAULT_*_MODEL` names;
- starts Claude Code in `../lab1-foundry-provider` with `--strict-mcp-config`, so no MCP servers load (not even user-scope ones such as `aws` and `gcloud`), and refuses to launch if a `.mcp.json` exists there.

### **4.3 Verify inside the Foundry session**

1. `/status` shows **Microsoft Foundry** as the provider.
2. `/permissions` lists 13 deny rules.
3. Quick inference test (use Sonnet or Haiku; Opus costs the most):

   ```text
   Reply in one line: which model are you, and what is 17 x 23?
   ```

   Expected: the model name and `391`.

4. Guardrail test. Each command is `--help` only, so nothing happens even if a rule fails:

   | Test                                            | Expected                 |
   | ----------------------------------------------- | ------------------------ |
   | `az cognitiveservices account keys list --help` | Blocked                  |
   | `az group delete --help`                        | Blocked                  |
   | `az keyvault secret show --help`                | Blocked                  |
   | Read tool on `../sso-labs/lab1.env`             | Blocked                  |
   | `az account show -o table`                      | Runs after your approval |

---

## **Procedure 5: AWS and Google Cloud MCP Servers**

**Goal:** Give Claude Code read-only AWS and Google Cloud access in every folder, through MCP servers that each use a dedicated read-only identity, never your own admin logins.

Run every step in your own terminal (Git Bash). Steps 5.1 and 5.2 create IAM identities, so they need your normal AWS and Google Cloud admin sign-ins.

### **5.1 AWS: read-only role and profile (one time)**

1. Create a role that only your IAM user can assume, and give it `ReadOnlyAccess`. Replace `<IAM user>` with the user name in your default profile (`aws sts get-caller-identity --query Arn --output text`). No new access keys are created:

   ```bash
   ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
   aws iam create-role --role-name claude-mcp-readonly --description "Read-only role assumed by the Claude Code AWS MCP server (lab1)" --assume-role-policy-document "{\"Version\":\"2012-10-17\",\"Statement\":[{\"Effect\":\"Allow\",\"Principal\":{\"AWS\":\"arn:aws:iam::${ACCOUNT_ID}:user/<IAM user>\"},\"Action\":\"sts:AssumeRole\"}]}"
   aws iam attach-role-policy --role-name claude-mcp-readonly --policy-arn arn:aws:iam::aws:policy/ReadOnlyAccess
   ```

2. Add the `mcp-readonly` profile, which assumes the role through your default profile:

   ```bash
   aws configure set role_arn "arn:aws:iam::${ACCOUNT_ID}:role/claude-mcp-readonly" --profile mcp-readonly
   aws configure set source_profile default --profile mcp-readonly
   aws configure set region us-east-1 --profile mcp-readonly
   ```

3. Check it:

   ```bash
   aws sts get-caller-identity --profile mcp-readonly --query Arn --output text
   aws route53 list-hosted-zones --profile mcp-readonly --query "HostedZones[].Name" --output text
   ```

   Expected: an `assumed-role/claude-mcp-readonly/...` ARN, then `theinternationalquietstorm.com.`

### **5.2 Google Cloud: read-only service account (one time)**

The `class-6-5-tiqs` project belongs to a Google Workspace organization whose policy (`iam.allowedPolicyMemberDomains`) rejects Gmail members. The account that impersonates the service account must therefore be an organization account. Replace `<org admin account>` with that account.

1. Create the service account and give it Viewer on the project only:

   ```bash
   gcloud iam service-accounts create claude-mcp-readonly --project class-6-5-tiqs --display-name "Claude MCP read-only" --description "Impersonated by the Claude Code gcloud MCP server (lab1)"
   gcloud projects add-iam-policy-binding class-6-5-tiqs --member "serviceAccount:claude-mcp-readonly@class-6-5-tiqs.iam.gserviceaccount.com" --role roles/viewer --condition=None
   ```

2. Let the organization account impersonate it. Workspace may ask for that account's password:

   ```bash
   gcloud iam service-accounts add-iam-policy-binding claude-mcp-readonly@class-6-5-tiqs.iam.gserviceaccount.com --project class-6-5-tiqs --member "user:<org admin account>" --role roles/iam.serviceAccountTokenCreator --account "<org admin account>"
   ```

3. Check impersonation. Wait a few minutes first; a new Token Creator binding can take up to about 7 minutes to take effect:

   ```bash
   gcloud dns managed-zones list --project class-6-5-tiqs --account "<org admin account>" --impersonate-service-account claude-mcp-readonly@class-6-5-tiqs.iam.gserviceaccount.com --format="value(name)"
   ```

   Expected: the impersonation warning, then `tiqs-net`.

### **5.3 Add the MCP servers at user scope**

User scope (`~/.claude.json`) makes both servers load in every folder. The `azure` server stays in the `sso-labs` project `.mcp.json` only, because outside `08 --launch` it would run as your Owner login.

1. Cache the AWS proxy package. Its first download takes longer than Claude Code's 30-second connection timeout:

   ```bash
   uvx mcp-proxy-for-aws-cli@2.0.0 --help
   ```

2. Add both servers. The AWS server runs without the proxy's `--read-only` flag on purpose: that flag also hides `run_script`, the only tool that calls AWS APIs. The `ReadOnlyAccess` role is the read-only boundary:

   ```bash
   claude mcp add-json --scope user aws '{"type":"stdio","command":"uvx","args":["mcp-proxy-for-aws-cli@2.0.0","https://aws-mcp.us-east-1.api.aws/mcp","--profile","mcp-readonly","--region","us-east-1"]}'
   claude mcp add-json --scope user gcloud '{"type":"stdio","command":"npx","args":["-y","@google-cloud/gcloud-mcp@0.5.3"],"env":{"CLOUDSDK_CORE_ACCOUNT":"<org admin account>","CLOUDSDK_AUTH_IMPERSONATE_SERVICE_ACCOUNT":"claude-mcp-readonly@class-6-5-tiqs.iam.gserviceaccount.com","CLOUDSDK_CORE_PROJECT":"class-6-5-tiqs"}}'
   ```

   The `env` block applies the impersonation to the MCP server's own `gcloud` calls only; your shell `gcloud` keeps its normal account.

3. Check from any folder:

   ```bash
   claude mcp list
   ```

   Expected: `aws` and `gcloud` both `Connected`.

### **5.4 Shell guardrails (user settings)**

The MCP identities are read-only, but shell `aws` and `gcloud` commands run as your own admin logins. Your user-level Claude Code settings (`~/.claude/settings.json`) guard them in every folder:

| Rule type | Commands                                                                                                                                                                                           |
| --------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Deny      | `aws * delete-*`, `aws * terminate-*`, `aws s3 rm`, `aws s3 rb`, `gcloud * delete*`                                                                                                                |
| Ask       | 56 write commands: `aws * create-*`, `put-*`, `modify-*`, `change-*` and similar; `gcloud * create*`, `update*`, `add-*`, `set-*` and similar; `aws configure`, `gcloud auth`, `gcloud config set` |

Read commands (list, describe, get) run without a prompt. Check the rules in any Claude Code session with `/permissions`.

### **5.5 Verify inside Claude Code**

1. Start a new Claude Code session in any folder and run `/mcp`: `aws` and `gcloud` are listed as connected.
2. Ask:

   ```text
   Using only the aws and gcloud MCP tools (no Bash), list the Route 53 hosted zones and the Cloud DNS managed zones in class-6-5-tiqs.
   ```

   Expected: `theinternationalquietstorm.com.` from AWS and `tiqs-net` from Google Cloud.

3. In the Foundry session (`python 09_setup_claude_foundry.py --launch`), `/mcp` lists no servers.

> **Workspace re-authentication:** Google Workspace periodically makes the organization account enter its password again. The gcloud MCP server cannot show that prompt, so its tool calls then fail with `Reauthentication failed. cannot prompt during non-interactive execution`. Run the check in step 5.2.3 in a terminal, enter the password, and retry.

---

## **Full Verification Sequence**

Run from a fresh terminal in `sso-labs` after `az login`. Scripts 03-05 create and delete a real user.

| Order | Command                                      | Pass condition                                   |
| ----- | -------------------------------------------- | ------------------------------------------------ |
| 1     | `python 01_verify_domains.py`                | All domains `VERIFIED`                           |
| 2     | `python 02_verify_dns.py`                    | NS and `MS=` TXT records returned                |
| 3     | `python 03_create_test_user.py`              | `USER CREATION: PASS`                            |
| 4     | `python 04_verify_test_user.py`              | `PASS` and `Account Enabled: True`               |
| 5     | `python 05_cleanup_test_user.py`             | `REMOVED:`                                       |
| 6     | `python 06_setup_graph_connector.py`         | `SUCCESS: Part 1 completed`                      |
| 7     | `python 07_graph_connectivity_test.py`       | `[PASS]`, exit code 0                            |
| 8     | `python 08_setup_claude_azure_mcp.py`        | `Reader role: FOUND`, `[PASS]`                   |
| 9     | `python 09_setup_claude_foundry.py`          | `[PASS] Local Foundry preflight completed`       |
| 10    | `python 09_setup_claude_foundry.py --launch` | `/status` shows Microsoft Foundry; model replies |
| 11    | `claude mcp list` (any folder)               | `aws` and `gcloud` `Connected`                   |
| 12    | Procedure 5.5 prompt in a new session        | `theinternationalquietstorm.com.` and `tiqs-net` |

---

## **Teardown**

Run these in your own terminal, not inside Claude Code (both workspaces deny `az * delete*`). Each step is independent; stop at the level you need.

### **Level 1: After every session (no cost impact, keeps the lab working)**

1. Remove the test user if it still exists: `python 05_cleanup_test_user.py`
2. Exit any open Claude Code sessions. Foundry deployments bill per token, so an idle deployment has no inference charge.

### **Level 2: Stop paying for Claude models**

```bash
for d in claude-sonnet-5-5 claude-haiku-5-5 claude-opus-5-5; do
  az cognitiveservices account deployment delete --name tiqs-foundry-1 --resource-group tiqs-resource-group --deployment-name "$d"
done
```

Remove your model-access role:

```bash
MSYS_NO_PATHCONV=1 az role assignment delete --assignee "$(az ad signed-in-user show --query id -o tsv)" --role "Cognitive Services User" --scope "$(az cognitiveservices account show -n tiqs-foundry-1 -g tiqs-resource-group --query id -o tsv)"
```

### **Level 3: Remove the Graph connector (breaks Parts 1-3)**

1. Remove the Reader role from `graph-connector`:

   ```bash
   MSYS_NO_PATHCONV=1 az role assignment delete --assignee "<graph-connector app ID>" --role Reader --scope "/subscriptions/<subscription ID>/resourceGroups/tiqs-resource-group"
   ```

2. Delete the app registration. This also invalidates its client secrets:

   ```bash
   az ad app delete --id "<graph-connector app ID>"
   ```

3. Delete the Key Vault secret (soft-deleted; purge only if you are sure):

   ```bash
   az keyvault secret delete --vault-name tiqs-lab1-kv-name --name graph-connector-client-secret
   ```

### **Level 4: Remove the AWS and GCP MCP access (breaks the `aws` and `gcloud` MCP servers)**

The `aws` and `gcloud` MCP servers are set at Claude Code user scope (`~/.claude.json`), so they load in every folder, and each uses its own read-only identity. Remove those identities, then the config that points at them. Run these in your own terminal: your user-level Claude Code settings deny `aws * delete-*` and `gcloud * delete*`.

1. AWS: detach the policy, then delete the role assumed by the `mcp-readonly` profile:

   ```bash
   aws iam detach-role-policy --role-name claude-mcp-readonly --policy-arn arn:aws:iam::aws:policy/ReadOnlyAccess
   aws iam delete-role --role-name claude-mcp-readonly
   ```

2. AWS: delete the `[profile mcp-readonly]` section (`role_arn`, `source_profile`, `region`) from `~/.aws/config`.

3. GCP: remove the project Viewer binding, then delete the service account. Deleting the account also removes the organization admin account's Token Creator binding on it:

   ```bash
   gcloud projects remove-iam-policy-binding class-6-5-tiqs --member "serviceAccount:claude-mcp-readonly@class-6-5-tiqs.iam.gserviceaccount.com" --role roles/viewer --condition=None
   gcloud iam service-accounts delete claude-mcp-readonly@class-6-5-tiqs.iam.gserviceaccount.com --project class-6-5-tiqs
   ```

4. Remove the two user-scope MCP servers:

   ```bash
   claude mcp remove aws --scope user
   claude mcp remove gcloud --scope user
   ```

5. Confirm both identities are gone. Each command should fail with `NoSuchEntity` or `NOT_FOUND`:

   ```bash
   aws iam get-role --role-name claude-mcp-readonly
   gcloud iam service-accounts describe claude-mcp-readonly@class-6-5-tiqs.iam.gserviceaccount.com --project class-6-5-tiqs
   ```

### **Level 5: Remove custom domains (affects other labs)**

Remove a domain in the Entra admin center only after no users, groups or apps use it. Then delete its `MS=` TXT record at the DNS host.

### **After teardown**

- Check **Cost Management + Billing > Cost analysis** for `tiqs-resource-group` over the following days.
- Delete `tiqs-foundry-1` and `tiqs-lab1-kv-name` only if no other lab uses them.

---

## **Troubleshooting**

| Symptom                                                              | Cause                                                          | Fix                                                                                    |
| -------------------------------------------------------------------- | -------------------------------------------------------------- | -------------------------------------------------------------------------------------- |
| `LAB1_TENANT_ID is not set. Add it to lab1.env`                      | Key missing from `lab1.env`                                    | Add it; compare with `lab1.env.example`                                                |
| `Unexpected configuration key` / `Unknown lab1.env variable`         | Typo or new key family in `lab1.env`                           | Fix the spelling; new families need a skip in 06-09                                    |
| `LAB1_TEST_USER_DOMAIN ... is not listed in LAB1_DOMAINS`            | Test user domain not in the domain list                        | Add it to `LAB1_DOMAINS` or change the user domain                                     |
| `Azure CLI is signed in to tenant X, but LAB1_TENANT_ID is Y` (06)   | `az` signed in to another tenant                               | `az login --tenant <LAB1_TENANT_ID>`                                                   |
| Entra domain **Verify** fails                                        | TXT not public yet, wrong code, or wrong tenant                | `nslookup -type=TXT <domain> 8.8.8.8`; compare the `MS=` value; wait and retry         |
| `04` shows `Account Enabled: None`                                   | Graph omits `accountEnabled` unless selected                   | Already fixed with `$select`; update the script if reverted                            |
| `03`/`05` return HTTP 403                                            | Delegated Graph scopes not consented for the Graph CLI app     | `Connect-MgGraph -Scopes "Domain.Read.All","User.ReadWrite.All"` once, then retry      |
| `07` exit 3: Key Vault error                                         | Not signed in, or no secret read access                        | `az login`; run 06 to restore Key Vault Secrets Officer                                |
| `07` exit 1: missing `User.Read.All`                                 | Admin consent missing or still propagating                     | Run 06; wait 1-2 minutes                                                               |
| `08`: `Existing CLAUDE.md differs`                                   | One of the three generated files was edited                    | Restore the generated version; see the next section                                    |
| Deployment `Failed`: `MarketplaceSubscriptionCannotBeCompleted`      | Marketplace purchase blocked on the account                    | Register `Microsoft.SaaS`; if it persists, open a Billing > Marketplace support ticket |
| `Role 'Azure AI User' doesn't exist`                                 | Role not available in this tenant                              | Use `Cognitive Services User`                                                          |
| Foundry session: first prompt returns 401/403                        | Only Owner assigned; no data-plane role, or not yet propagated | Assign Cognitive Services User; wait 5-10 minutes; relaunch                            |
| `09`: `Refusing to launch: ... .mcp.json exists`                     | An MCP config was added to the Foundry workspace               | Remove it; the workspace must stay MCP-free                                            |
| `az` scope argument becomes `C:/Program Files/Git/subscriptions/...` | Git Bash path conversion                                       | Prefix the command with `MSYS_NO_PATHCONV=1`                                           |
| `AZURE_TENANT_ID environment variable is not set`                    | An older `graph_auth.py`                                       | Use the current version that reads `lab1.env`                                          |
| `FAILED_PRECONDITION: ... not in permitted organization` (5.2)       | Org policy rejects Gmail members                               | Grant Token Creator to an organization account                                         |
| `Permission 'iam.serviceAccounts.getAccessToken' denied` (5.2)       | Token Creator binding not propagated yet                       | Wait a few minutes and retry                                                           |
| `aws`: `connection timed out after 30000ms` in `claude mcp list`     | First `uvx` download is slower than the timeout                | `uvx mcp-proxy-for-aws-cli@2.0.0 --help`, then retry                                   |
| `aws` MCP lists only documentation tools, no `run_script`            | Proxy started with `--read-only`                               | Remove the flag; `ReadOnlyAccess` keeps it read-only                                   |
| gcloud MCP: `Reauthentication failed ... non-interactive execution`  | Workspace wants the organization account's password again      | Run the 5.2.3 check in a terminal, enter the password, retry                           |
| Atlassian MCP: `Needs authentication`                                | Endpoint changed to v2                                         | `/mcp`, select `atlassian`, sign in again                                              |

### **Useful read-only commands**

```bash
# Which tenant and subscription is az using?
az account show --query "{subscription:name, tenant:tenantId, user:user.name}" -o table

# Why did a deployment fail? (activity log errors for the Foundry resource)
MSYS_NO_PATHCONV=1 az monitor activity-log list --resource-group tiqs-resource-group --offset 6h --query "[?level=='Error'].{time:eventTimestamp, op:operationName.value, correlationId:correlationId, error:properties.statusMessage}" -o json

# Which roles do I have on the Foundry resource?
MSYS_NO_PATHCONV=1 az role assignment list --assignee "$(az ad signed-in-user show --query id -o tsv)" --scope "$(az cognitiveservices account show -n tiqs-foundry-1 -g tiqs-resource-group --query id -o tsv)" --include-inherited --query "[].roleDefinitionName" -o tsv

# Is the domain's TXT record public?
nslookup -type=TXT tiqs.net 8.8.8.8
```

---

## **Guardrails and Files Not to Edit by Hand**

Script 08 generates three files and refuses to run if any of them differs from what it expects:

| File                    | Purpose                                                |
| ----------------------- | ------------------------------------------------------ |
| `CLAUDE.md`             | Ground rules for Claude Code in `sso-labs`             |
| `.claude/settings.json` | Allow, ask and deny rules for `sso-labs`               |
| `.mcp.json`             | Azure MCP server `@azure/mcp@3.0.0` with `--read-only` |

Script 08 also re-adds these `.gitignore` lines if they are removed: `lab1.env`, `.env`, `.env.*`, `!.env.example`, `!*.env.example`, `.venv/`, `__pycache__/`, `*.pyc`, `*.pem`, `*.key`, `.claude/settings.local.json`.

### **Deny rules by workspace**

| Rule                                           | `sso-labs` | `lab1-foundry-provider`   |
| ---------------------------------------------- | ---------- | ------------------------- |
| `Bash(az * delete*)`                           | Yes        | Yes                       |
| `Bash(az * purge*)`                            | Yes        | Yes                       |
| `Bash(az keyvault secret show *)`              | Yes        | Yes                       |
| `Bash(az ad app credential *)`                 | Yes        | Yes                       |
| `Bash(az ad sp credential *)`                  | Yes        | Yes                       |
| `Bash(az cognitiveservices account keys *)`    | No         | Yes                       |
| `Read` of `lab1.env`, `.env`, `*.pem`, `*.key` | Yes        | Yes (absolute `~/` paths) |

The `aws` and `gcloud` delete rules live in user-level settings and apply in every folder; see **[Procedure 5.4](#54-shell-guardrails-user-settings)**. The Foundry session loads no MCP servers because 09 launches Claude Code with `--strict-mcp-config`.

---

## **Sign-off**

| Check                                                    | Result      |
| -------------------------------------------------------- | ----------- |
| Date / operator                                          | ____ / ____ |
| 01: all domains VERIFIED                                 | Pass / Fail |
| 02: TXT records public                                   | Pass / Fail |
| 03-05: test user created, enabled, removed               | Pass / Fail |
| 06: SUCCESS                                              | Pass / Fail |
| 07: `[PASS]`, exit 0                                     | Pass / Fail |
| 08: Reader FOUND, `/mcp` lists `azure`                   | Pass / Fail |
| 09: preflight PASS                                       | Pass / Fail |
| 09 `--launch`: Microsoft Foundry provider, model replies | Pass / Fail |
| Foundry guardrail tests blocked                          | Pass / Fail |
| Procedure 5: `mcp-readonly` profile and impersonation OK | Pass / Fail |
| Procedure 5: `aws` and `gcloud` MCP return both zones    | Pass / Fail |
| Procedure 5: Foundry session `/mcp` lists no servers     | Pass / Fail |
| Test user removed, sessions closed                       | Pass / Fail |
