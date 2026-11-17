# **Troubleshooting Report — MSYS2 Path Conversion Breaks `az` and `gcloud`**

**Lab:** SEIR-1 Cross-Cloud IAM — Gates 4, 5, 6, 7 (workstation CLI)
**Date:** 2026-11-09 / 2026-11-10
**Workstation shell:** MSYS2 UCRT64 bash on Windows 11
**Tools:** Azure CLI (`az.CMD`), Google Cloud CLI (`gcloud`)

---

## **Symptom**

Two different failures, caused by the same shell feature.

### **Incident 1 — Azure rejects a valid resource ID (Gate 4.14)**

```bash
echo "$ARC_RESOURCE_ID"
az role assignment list \
    --assignee "$USER_OBJECT_ID" \
    --scope "$ARC_RESOURCE_ID" \
    --include-inherited \
    --output table
```

```text
/subscriptions/<SUBSCRIPTION_ID>/resourceGroups/SEIR-ARC-RG/providers/Microsoft.HybridCompute/machines/seir-crosscloud-01

(MissingSubscription) The request did not have a subscription or a valid tenant level resource provider.
Code: MissingSubscription
```

The variable printed correctly, yet Azure claimed there was no subscription in
the request. The same error recurred in Gate 5.19.

### **Incident 2 — `gcloud` stops working entirely (Gate 5.8)**

After setting `export MSYS_NO_PATHCONV=1` for the whole shell to fix
Incident 1:

```bash
gcloud compute instances describe seir-crosscloud-01 \
    --zone=us-central1-a --format="table(name,status)"
```

```text
c:\python314\python.exe: can't open file 'C:\\c\\Program Files (x86)\\Google\\Cloud SDK\\google-cloud-sdk\\lib\\gcloud.py': [Errno 2] No such file or directory
```

---

## **Suspected Layer**

```text
WORKSTATION SHELL  ->  MSYS2 argument translation
```

Not Azure RBAC and not GCP: the same Azure scope worked from other tools, and
`gcloud` had worked minutes earlier in the same terminal.

---

## **Commands Used**

```bash
echo "$ARC_RESOURCE_ID"
export MSYS_NO_PATHCONV=1
unset MSYS_NO_PATHCONV
MSYS_NO_PATHCONV=1 az role assignment list ... --scope "$ARC_RESOURCE_ID" ...
```

---

## **Relevant Output**

| **Incident** | **Command**                         | **Path conversion** | **Result**                               |
|--------------|-------------------------------------|---------------------|------------------------------------------|
| **1**        | `az ... --scope /subscriptions/...` | ON (default)        | `MissingSubscription`                    |
| **1 fixed**  | `az ... --scope /subscriptions/...` | OFF                 | Query succeeded                          |
| **2**        | `gcloud compute instances describe` | OFF (global)        | `C:\c\Program Files (x86)\...` not found |
| **2 fixed**  | `gcloud compute instances describe` | ON                  | `RUNNING`                                |

---

## **Diagnosis**

MSYS2 automatically rewrites command-line arguments that **look like Unix
paths** when it launches a native Windows program, so `/c/Users/...` becomes
`C:/Users/...`.

**Incident 1:** Azure resource IDs begin with `/`. MSYS2 treated
`/subscriptions/1a59.../machines/seir-crosscloud-01` as a file path and
rewrote it before `az.exe` received it. Azure received a value that did not
start with `/subscriptions/...` and returned `MissingSubscription`.
`echo` showed the correct value because bash builtins are not converted —
only arguments passed to native Windows executables are.

**Incident 2:** in MSYS2, `gcloud` is a bash wrapper script that locates its own
install directory as `/c/Program Files (x86)/Google/...` and passes that path
to Windows Python. It **depends** on path conversion to turn that into
`C:\Program Files (x86)\...`. With conversion disabled globally, Python
received the raw `/c/Program Files...` and interpreted it as
`C:\c\Program Files...`.

```text
az      needs path conversion OFF   (Azure IDs start with "/")
gcloud  needs path conversion ON    (its wrapper passes "/c/..." paths)
```

A single global setting cannot satisfy both.

---

## **Remediation**

Restore default behavior for the shell, and disable conversion **only for
`az`**:

```bash
unset MSYS_NO_PATHCONV
az() { MSYS_NO_PATHCONV=1 command az "$@"; }
```

Equivalent per-command form:

```bash
MSYS_NO_PATHCONV=1 az role assignment list --scope "$ARC_RESOURCE_ID" ...
```

No Azure or GCP configuration was changed.

---

## **Verification**

`gcloud` works again:

```text
NAME: seir-crosscloud-01
STATUS: RUNNING
```

`az` with a `/subscriptions/...` scope works (Gate 6.10):

```text
Role                        Scope
--------------------------  ------------------------------------------------------------------------
Virtual Machine User Login  /subscriptions/<SUBSCRIPTION_ID>/resourceGroups/SEIR-ARC-RG/providers/Microsoft.HybridCompute/machines/seir-crosscloud-01
```

Gates 6 and 7 (`az role assignment create`, `delete --ids`, `list --scope`) all
ran successfully with the `az()` wrapper in place.

---

## **Residual Notes**

- To make the fix permanent, add the `az()` function line to `~/.bashrc`.
  Do **not** put `export MSYS_NO_PATHCONV=1` there.
- PowerShell and Git Bash users are affected differently: PowerShell does no
  path conversion; Git Bash uses the same MSYS2 runtime and behaves like this
  report.

---

## **Lesson**

```text
If a value prints correctly but the tool receives something else,
look at what sits between them — here, the shell.
```
