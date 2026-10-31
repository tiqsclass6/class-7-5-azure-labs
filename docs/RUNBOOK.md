# **Runbook: Azure Lab 1 - Microsoft Entra, Microsoft Graph, Azure MCP and Claude on Microsoft Foundry**

> **Scope:** Operating procedure for every script in this lab (`01`-`09`), in the order they are run.
> **Audience:** The operator re-running, verifying, troubleshooting or tearing down the lab.
> **Companion:** **[README.md](../README.md)** explains the purpose, design and lessons learned.

| Field        | Value                                                    |
| ------------ | -------------------------------------------------------- |
| Version      | 1.0                                                      |
| Last updated | 2026-10-27                                               |
| Owner        | T.I.Q.S.                                                 |
| Status       | All four parts verified live on 2026-10-25 to 2026-10-27 |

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
9. **[Full Verification Sequence](#full-verification-sequence)**
10. **[Teardown](#teardown)**
11. **[Troubleshooting](#troubleshooting)**
12. **[Guardrails and Files Not to Edit by Hand](#guardrails-and-files-not-to-edit-by-hand)**
13. **[Sign-off](#sign-off)**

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
| Foundry workspace        | `azure-labs/lab1-foundry-provider` (sibling of `lab1`)     |
| Lab admin account        | `<AZURE_ADMIN_UPN>`                                        |

### **Custom domains**

| Domain                              | DNS host                              | Verification TXT |
| ----------------------------------- | ------------------------------------- | ---------------- |
| `TheoWAFUniversity.onmicrosoft.com` | Microsoft (initial domain)            | Not required     |
| `tiqs.net`                          | Google Cloud DNS (`ns-cloud-e1`-`e4`) | `MS=ms93284451`  |
| `theinternationalquietstorm.com`    | AWS Route 53 (`awsdns`)               | `MS=ms73182061`  |

### **Identities and what each one can do**

| Identity                          | Used by                    | Azure / Graph access                                               |
| --------------------------------- | -------------------------- | ------------------------------------------------------------------ |
| You, delegated (device code)      | Scripts 01, 03, 04, 05     | Your Entra admin rights through Microsoft Graph                    |
| You, Azure CLI (`az login`)       | Scripts 06-09, shell `az`  | Owner on subscription; Cognitive Services User on `tiqs-foundry-1` |
| `graph-connector` (client secret) | Script 07, Azure MCP in 08 | Graph `User.Read.All` (app-only); Reader on `tiqs-resource-group`  |

---

## **Prerequisites**

| Requirement                    | Version / detail                        | Check command                               |
| ------------------------------ | --------------------------------------- | ------------------------------------------- |
| Python                         | 3.10 or later (lab ran on 3.15)         | `python --version`                          |
| Python packages                | From `requirements.txt`                 | `python -m pip install -r requirements.txt` |
| Azure CLI                      | Signed in to the lab tenant             | `az account show -o table`                  |
| Node.js and npx                | Needed for the Azure MCP server (08)    | `npx --version`                             |
| Claude Code CLI                | On `PATH` (08, 09)                      | `claude --version`                          |
| Shell                          | Git Bash (MSYS2 UCRT64) or PowerShell 7 | -                                           |
| Microsoft Graph PowerShell SDK | Optional cross-check only               | `Connect-MgGraph`, `Get-MgDomain`           |
| Network                        | HTTPS to Microsoft login, Graph, Azure  | -                                           |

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

3. Launch Claude Code in `lab1` with the Key Vault secret in its process environment only:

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
- starts Claude Code in `../lab1-foundry-provider`, and refuses to launch if a `.mcp.json` exists there.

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
   | Read tool on `../lab1/lab1.env`                 | Blocked                  |
   | `az account show -o table`                      | Runs after your approval |

---

## **Full Verification Sequence**

Run from a fresh terminal in `lab1` after `az login`. Scripts 03-05 create and delete a real user.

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

### **Level 4: Remove custom domains (affects other labs)**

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
| `CLAUDE.md`             | Ground rules for Claude Code in `lab1`                 |
| `.claude/settings.json` | Allow, ask and deny rules for `lab1`                   |
| `.mcp.json`             | Azure MCP server `@azure/mcp@3.0.0` with `--read-only` |

Script 08 also re-adds these `.gitignore` lines if they are removed: `lab1.env`, `.env`, `.env.*`, `!.env.example`, `!*.env.example`, `.venv/`, `__pycache__/`, `*.pyc`, `*.pem`, `*.key`, `.claude/settings.local.json`.

### **Deny rules by workspace**

| Rule                                           | `lab1` | `lab1-foundry-provider`   |
| ---------------------------------------------- | ------ | ------------------------- |
| `Bash(az * delete*)`                           | Yes    | Yes                       |
| `Bash(az * purge*)`                            | Yes    | Yes                       |
| `Bash(az keyvault secret show *)`              | Yes    | Yes                       |
| `Bash(az ad app credential *)`                 | Yes    | Yes                       |
| `Bash(az ad sp credential *)`                  | Yes    | Yes                       |
| `Bash(az cognitiveservices account keys *)`    | No     | Yes                       |
| `Read` of `lab1.env`, `.env`, `*.pem`, `*.key` | Yes    | Yes (absolute `~/` paths) |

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
| Test user removed, sessions closed                       | Pass / Fail |
