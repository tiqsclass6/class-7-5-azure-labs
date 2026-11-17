# **SEIR-1 Cross-Cloud IAM Lab — Student Deliverable**

## **GCP + Azure Arc + Microsoft Entra ID + Azure RBAC**

**Submitted by:** TIQS-DevSecOps
**Completed:** 2026-11-09 / 2026-11-10
**Lab instructions:** [**`gates/readme-lab-instructions.md`**](gates/readme-lab-instructions.md)

---

## **Summary**

A Windows Server 2025 VM running in Google Cloud was brought under Microsoft
Azure management with Azure Arc, joined to Microsoft Entra ID as a device, and
made reachable over RDP by an Entra user through Azure RBAC.

Access was then proven to be **caused** by RBAC — first through a direct user
role assignment (Gate 5), then through a security group (Gate 6) — and finally
**revoked** without deleting or breaking anything (Gate 7).

All seven gates were completed. Both verifiers passed with no failures.

```text
GCP   = COMPUTER     seir-crosscloud-01 runs in GCP
ARC   = BRIDGE       Azure manages it through the Connected Machine agent
ENTRA = IDENTITY     the server is an Entra device; the user is an Entra member
RBAC  = PERMISSION   Virtual Machine User Login decides who may sign in
```

---

## **Final Architecture**

```text
                         MICROSOFT ENTRA ID
                                |
                    +-----------+-----------+
                    |                       |
                    v                       v
               User Identity          Device Identity
          tiqs-devsecops@tiqs.net    seir-crosscloud-01
                    |                       |
                    v                       |
             SEIR_ARC_Users                 |
                    |                       |
                    v                       |
       Azure RBAC (role REMOVED, Gate 7)    |
                    |                       |
                    +-----------+-----------+
                                |
                                v
                     AZURE ARC  (SEIR-ARC-RG, eastus)
                                |
                                v
                       AADLoginForWindows
                                |
                                v
                      Windows Server 2025
                                |
                                v
                 GOOGLE CLOUD (class-6-5-tiqs, us-central1-a)
```

---

## **Environment**

| **Component**            | **Value**                                                       |
|--------------------------|-----------------------------------------------------------------|
| **GCP project**          | `class-6-5-tiqs`                                                |
| **VM**                   | `seir-crosscloud-01` (`e2-standard-2`, `us-central1-a`)         |
| **Image**                | `windows-server-2025-dc` (Desktop Experience)                   |
| **RDP firewall rule**    | `seir-allow-rdp` — TCP/3389 from one `/32`, tag `seir-rdp`      |
| **Azure subscription**   | `tiqs-az-subscription`                                          |
| **Tenant**               | `<TENANT_ID>`                                                   |
| **Arc resource group**   | `SEIR-ARC-RG` (`eastus`)                                        |
| **Arc managed identity** | `ff572c0b-ad36-4207-8740-0ea5c964117f` (system-assigned)        |
| **Entra device ID**      | `fc0c20fd-6a96-4d02-a430-49baef6db27c` (`trustType: AzureAd`)   |
| **Entra user**           | `tiqs-devsecops@tiqs.net` (Member, enabled)                     |
| **Security group**       | `SEIR_ARC_Users` (`4effd135-e7d9-48da-9eb8-5024365ef87b`)       |
| **Login role**           | `Virtual Machine User Login` at the Arc machine scope (removed) |

---

## **Gate Results**

| **Gate** | **Objective**                   | **Result**                                                               | **Evidence**                        |
|----------|---------------------------------|--------------------------------------------------------------------------|-------------------------------------|
| **1**    | Deploy the GCP Windows Server   | VM `RUNNING`; RDP restricted to one `/32`; outbound HTTPS to Azure works | [**Screenshots**](#gate-1-evidence) |
| **2**    | Connect the server to Azure Arc | `azcmagent show` → `Connected`; system-assigned managed identity         | [**Screenshots**](#gate-2-evidence) |
| **3**    | Add Entra device identity       | `AADLoginForWindows` → `Succeeded`; `dsregcmd` → `AzureAdJoined : YES`   | [**Screenshots**](#gate-3-evidence) |
| **4**    | Create the Entra user           | Member user on custom domain `tiqs.net`; no login role yet               | [**Screenshots**](#gate-4-evidence) |
| **5**    | Direct user authorization       | Role present → allowed; removed → denied; restored → allowed             | [**Screenshots**](#gate-5-evidence) |
| **6**    | Group-based authorization       | In group → allowed; out → denied; back in → allowed                      | [**Screenshots**](#gate-6-evidence) |
| **7**    | Revoke authorization            | Group role removed; fresh login denied; everything else healthy          | [**Screenshots**](#gate-7-evidence) |

Proof of identity inside the Entra session (Gate 5):

```text
PS C:\Users\TIQS-DevSecOps> whoami
azuread\tiqs-devsecops

PS C:\Users\TIQS-DevSecOps> net session
System error 5 has occurred.
Access is denied.
```

Login access was granted without administrator rights — least privilege.

---

## **Screenshot Evidence**

Sensitive values (home IP, subscription and tenant IDs, workstation name, admin account) are
covered with solid boxes.

### **Gate 1 evidence**

**Objective:** Deploy the GCP Windows Server

**Figure 1.1** — VM `seir-crosscloud-01` is `RUNNING` in `us-central1-a`

![gate01-gcp-vm-running](evidence/gate01/gate01-gcp-vm-running.png)

**Figure 1.2** — `seir-allow-rdp` allows TCP/3389 from one `/32`; the world-open `default-allow-rdp` is disabled

![gate01-firewall](evidence/gate01/gate01-firewall.png)

**Figure 1.3** — Windows Server 2025 Datacenter, signed in as the local administrator

![gate01-windows-login](evidence/gate01/gate01-windows-login.png)

---

### **Gate 2 evidence**

**Objective:** Connect the server to Azure Arc

**Figure 2.1** — `azcmagent show` inside the VM: `Agent Status : Connected`

![gate02-arc-connected](evidence/gate02/gate02-arc-connected.png)

**Figure 2.2** — Azure side: Arc resource `Connected` in `eastus` with a system-assigned identity

![gate02-arc-azure-resource](evidence/gate02/gate02-arc-azure-resource.png)

**Figure 2.3** — Azure portal: Azure Arc → Machines

![gate02-arc-azure-resource-alternative](evidence/gate02/gate02-arc-azure-resource-alternative.png)

**Figure 2.4** — `azcmagent check`: every required endpoint reachable over TLS 1.3

![gate02-azcmagent-check](evidence/gate02/gate02-azcmagent-check.png)

---

### **Gate 3 evidence**

**Objective:** Add Entra device identity

**Figure 3.1** — `dsregcmd /status`: `AzureAdJoined : YES`

![gate03-entra-joined](evidence/gate03/gate03-entra-joined.png)

**Figure 3.2** — `AADLoginForWindows` extension: `Succeeded`

![gate03-aad-extension](evidence/gate03/gate03-aad-extension.png)

**Figure 3.3** — Azure portal: machine → Extensions

![gate03-aad-extension-alternative](evidence/gate03/gate03-aad-extension-alternative.png)

---

### **Gate 4 evidence**

**Objective:** Create the Entra user

**Figure 4.1** — Microsoft Graph: `tiqs-devsecops@tiqs.net`, `Member`, enabled

![gate04-entra-user](evidence/gate04/gate04-entra-user.png)

**Figure 4.2** — Entra admin center: user properties on the custom domain `tiqs.net`

![gate04-entra-user-alternative](evidence/gate04/gate04-entra-user-alternative.png)

---

### **Gate 5 evidence**

**Objective:** Direct user authorization

**Figure 5.1** — Activity log: both Gate 5 role assignments were held by `PrincipalType = User`

![gate05-direct-rbac](evidence/gate05/gate05-direct-rbac.png)

**Figure 5.2** — VM Security log: successful logons (event 4624) by the Entra user — 03:53–04:03 UTC is Gate 5

![gate05-login-success](evidence/gate05/gate05-login-success.png)

---

### **Gate 6 evidence**

**Objective:** Group-based authorization

**Figure 6.1** — `SEIR_ARC_Users` exists and the user is a member

![gate06-security-group](evidence/gate06/gate06-security-group.png)

**Figure 6.2** — Entra admin center: group members

![gate06-security-group-alternative](evidence/gate06/gate06-security-group-alternative.png)

**Figure 6.3** — Activity log: the direct assignment was removed and the role was assigned to the group

![gate06-group-rbac](evidence/gate06/gate06-group-rbac.png)

**Figure 6.4** — VM Security log: logons at 04:11–04:21 UTC came through the group assignment

![gate06-group-login-success](evidence/gate06/gate06-group-login-success.png)

---

### **Gate 7 evidence**

**Objective:** Revoke authorization

**Figure 7.1** — No VM login role assignments remain (including inherited)

![gate07-rbac-removed](evidence/gate07/gate07-rbac-removed.png)

**Figure 7.2** — Activity log: the group's assignment was deleted at 8:22:59 PM PST (04:22:59 UTC)

![gate07-rbac-removed-alternative](evidence/gate07/gate07-rbac-removed-alternative.png)

**Figure 7.3** — Everything else stays healthy: VM `RUNNING`, Arc `Connected`, extension `Succeeded`, user enabled

![gate07-healthy-state](evidence/gate07/gate07-healthy-state.png)

**Figure 7.4** — Fresh Entra sign-in: the prompt returns instead of opening a session

![gate07-login-denied](evidence/gate07/gate07-login-denied.png)

**Figure 7.5** — VM Security log: no logon by the user after the revocation — the denial

![gate07-security-log-no-logon](evidence/gate07/gate07-security-log-no-logon.png)

**Figure 7.6** — Entra sign-in logs (interactive): authentication still succeeds

![gate07-signin-logs-interactive](evidence/gate07/gate07-signin-logs-interactive.png)

**Figure 7.7** — Entra sign-in logs (non-interactive): tokens still issued — authorization, not authentication, was removed

![gate07-signin-logs-non-interactive](evidence/gate07/gate07-signin-logs-non-interactive.png)

---

## **Verification**

| **Verifier**                           | **When**     | **Result**                            | **Report**                                                                       |
|----------------------------------------|--------------|---------------------------------------|----------------------------------------------------------------------------------|
| **`python/1-4-verify_all_gates.py`**   | After Gate 4 | 37 PASS / 0 FAIL / 0 ERROR / 4 MANUAL | [**`reports/all_gates_verification.json`**](reports/all_gates_verification.json) |
| **`python/verify_final_all_gates.py`** | After Gate 7 | 49 PASS / 0 FAIL / 0 ERROR / 5 MANUAL | [**`reports/final_all_gates_report.json`**](reports/final_all_gates_report.json) |

Final verifier scoreboard:

![final-verification](evidence/final-verification.png)

```text
COMPUTE        PASS
NETWORK        PASS
AZURE ARC      PASS
DEVICE ID      PASS
USER ID        PASS
GROUP          PASS
REVOCATION     PASS

AUTOMATED FINAL-STATE VERIFICATION PASSED
```

Final state:

```text
GCP VM                        RUNNING (at verification)
Azure Arc                     CONNECTED
AADLoginForWindows            SUCCEEDED
Entra Device                  PRESENT
Entra User                    PRESENT / ENABLED / MEMBER
Entra Group                   PRESENT
Group Membership              PRESENT
VM Login Authorization        ABSENT
```

---

## **Troubleshooting**

Eight troubleshooting reports, each in the required format (Symptom, Suspected
Layer, Commands Used, Relevant Output, Diagnosis, Remediation, Verification).
Full list: [**`reports/troubleshooting-index.md`**](reports/troubleshooting-index.md).

| **Report**                                                                                               | **Layer**             | **Issue**                                                 |
|----------------------------------------------------------------------------------------------------------|-----------------------|-----------------------------------------------------------|
| [**RDP exposed by default firewall rule**](reports/troubleshooting-gate1-rdp-firewall.md)                | GCP network           | `default-allow-rdp` opened TCP/3389 to `0.0.0.0/0`        |
| [**`azcmagent check` requires `--location`**](reports/troubleshooting-gate2-azcmagent-check-location.md) | Tool usage            | `AZCM0023` before onboarding                              |
| [**AADSTS293004 target device not found**](reports/troubleshooting-gate5-aadsts293004.md)                | Entra device identity | Wrong hostname in web-account RDP                         |
| [**Gate 7 denial as repeating sign-in prompt**](reports/troubleshooting-gate7-revocation-login-loop.md)  | Azure RBAC            | Expected authorization denial                             |
| [**MSYS2 path conversion**](reports/troubleshooting-msys2-path-conversion.md)                            | Workstation shell     | `MissingSubscription`; broken `gcloud` wrapper            |
| [**Blank CLI query results**](reports/troubleshooting-cli-blank-query-results.md)                        | CLI query             | Blank `provisioningState` / `userType`; no `az ad device` |
| [**Verifier script failures**](reports/troubleshooting-verifier-script-failures.md)                      | Verifier script       | Windows `.CMD` launch and three query defects             |
| [**Minor issues**](reports/troubleshooting-minor-issues.md)                                              | Output / context      | Metadata bytes; protected service; wrong shell            |

---

## **Key Findings**

| **Finding**                                                                                                    | **Lesson**                                                            |
|----------------------------------------------------------------------------------------------------------------|-----------------------------------------------------------------------|
| **A world-open `default-allow-rdp` rule overrode the intended `/32` rule, and the verifier did not detect it** | An allow rule cannot restrict access; check every rule that applies   |
| **`AADSTS293004` failed before RBAC was evaluated**                                                            | With Entra RDP, the computer name is an identity, not just an address |
| **Removing the role denied a new login while every other layer stayed healthy**                                | Authentication and authorization are separate decisions               |
| **Group membership alone switched access on and off; the role assignment never changed**                       | Manage people through groups, not individual role assignments         |

---

## **Submission Checklist**

| **Item**                                     | **Status**                 | **Location**                                             |
|----------------------------------------------|----------------------------|----------------------------------------------------------|
| **Gates 1–7 completed**                      | Done                       | Gate Results above                                       |
| **Required screenshots captured**            | Done (26 images)           | `evidence/`                                              |
| **No secrets visible in screenshots**        | Done (redacted 2026-11-17) | Sensitive values covered with solid boxes                |
| **Troubleshooting exercise completed**       | Done                       | `reports/troubleshooting-*.md`                           |
| **Gates 1–4 verifier output**                | Done                       | `reports/all_gates_verification.json`                    |
| **Final verifier executed**                  | Done                       | `reports/final_all_gates_report.json`                    |
| **Final RDP authorization denial confirmed** | Done                       | `reports/troubleshooting-gate7-revocation-login-loop.md` |
| **GCP VM still RUNNING**                     | Done                       | Verified at final verification                           |
| **Azure Arc still Connected**                | Done                       | Verified at final verification                           |
| **Entra user still enabled**                 | Done                       | Verified at final verification                           |
| **Security group still exists**              | Done                       | Verified at final verification                           |
| **Final VM login authorization removed**     | Done                       | Verified at final verification                           |

Doc and script issues found during the lab, with suggested fixes:
[**`deliverables/instructor-feedback.md`**](deliverables/instructor-feedback.md).

Open evidence items are tracked in
[**`reports/troubleshooting-index.md`**](reports/troubleshooting-index.md#open-evidence-items).

---

## **Repository Structure**

```text
cross-cloud-iam-lab/
├── deliverables/
├── deliverables/
│   ├── discussion.md                            session log, restart checklist, open items
│   └── instructor-feedback.md                   12 doc/script issues found, with suggested fixes
├── evidence/                                    screenshots
│   ├── gate01/
│   ├── gate02/
│   ├── gate03/
│   ├── gate04/
│   ├── gate05/
│   ├── gate06/
│   └── gate07/
├── gates/
│   ├── gate1.md … gate7.md                      lab instructions per gate
│   └── readme-lab-instructions.md               original lab README
├── python/
│   ├── 1-4-verify_all_gates.py                  Gates 1–4 verifier
│   └── verify_final_all_gates.py                final Gates 1–7 verifier
├── reports/
│   ├── all_gates_verification.json
│   ├── final_all_gates_report.json
│   ├── troubleshooting-index.md
│   └── troubleshooting-*.md                     8 troubleshooting reports
├── .gitignore                                   files kept out of the repository
├── powershell_homework.md                       PowerShell troubleshooting reference
├── README.md                                    this deliverable
└── What Is Azure Arc.md                         background reading
```

Run the verifiers from the lab root:

```bash
python python/1-4-verify_all_gates.py --user-upn tiqs-devsecops@tiqs.net --report reports/all_gates_verification.json
python python/verify_final_all_gates.py --user-upn tiqs-devsecops@tiqs.net --report reports/final_all_gates_report.json
```

The verifier scripts were corrected to run on Windows and against the current
Azure CLI; see
[**`reports/troubleshooting-verifier-script-failures.md`**](reports/troubleshooting-verifier-script-failures.md).

---

## **Current State**

The GCP VM is **stopped** (not deleted) to avoid compute charges. Its
ephemeral external IP was released. Before any live re-verification, start the
VM and follow the restart checklist in
[**`deliverables/discussion.md`**](deliverables/discussion.md#restart-checklist).
