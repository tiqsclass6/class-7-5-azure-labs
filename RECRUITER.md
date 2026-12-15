# **Cross-Cloud Server Sign-In: Google Cloud Server, Microsoft Identity**

## **A project guide for recruiters, engineers, and business leaders**

![Google Cloud](https://img.shields.io/badge/Google%20Cloud-Compute%20Engine-4285F4?style=for-the-badge&logo=googlecloud&logoColor=white)
![Azure Arc](https://img.shields.io/badge/Azure%20Arc-Connected%20Server-0078D4?style=for-the-badge)
![Microsoft Entra ID](https://img.shields.io/badge/Microsoft%20Entra%20ID-Identity-0078D4?style=for-the-badge)
![Terraform](https://img.shields.io/badge/Terraform-IaC-7B42BC?style=for-the-badge&logo=terraform&logoColor=white)
![Status](https://img.shields.io/badge/RESULT-7%20OF%207%20GATES%20PASSED-2EA44F?style=for-the-badge)

This page explains one project at three levels, so you can stop reading at the level you need.

| **If you are a...**              | **Read**                                                            | **Time**  |
|----------------------------------|---------------------------------------------------------------------|-----------|
| **Executive or business leader** | [**Executive Overview**](#executive-overview)                       | 3 minutes |
| **Hiring manager or engineer**   | [**Technical Overview**](#technical-overview)                       | 7 minutes |
| **Recruiter or talent partner**  | [**Use Case**](#use-case) and [**For Recruiters**](#for-recruiters) | 3 minutes |

---

## **Use Case**

**The situation.** A company runs a Windows server in Google Cloud, but its staff accounts live in Microsoft Entra ID, the identity service behind Microsoft 365. Without a link between the two, each server needs its own local accounts and passwords, managed separately from everything else.

**The need.** Staff should sign in to that server with their normal company account. Who may sign in should be decided in one central place, and taking that permission away should work immediately for new sign-ins, without deleting the server, the person's account, or anything else.

**The question this project answers:**

> Can a server running in Google Cloud be managed by Microsoft Azure, accept company sign-ins, and have its sign-in access granted and removed by one central permission?

**The answer: yes.** All seven lab gates passed, and the final automated check returned 49 passes and 0 failures.

---

## **Executive Overview**

### **Bottom line**

A server in Google Cloud now follows the same sign-in rules as the company's Microsoft systems. One permission decides who may sign in. Adding a person to a group gave them access; removing the group's permission took it away. The server, the person's account, and the connection to Azure all stayed healthy throughout.

### **Why it matters**

- **One front door for every cloud.** Companies rarely run everything in one cloud. This approach lets a Microsoft-based identity team control servers outside Azure without creating separate accounts on each one.
- **Fewer passwords to manage and leak.** Staff sign in with their company account, so the server does not need its own set of personal accounts.
- **Least privilege by default.** The test user could sign in but had no administrator rights on the server.
- **Clean removal.** Access was removed by changing one permission. Nothing had to be deleted or rebuilt.

### **Results**

| **Question**                                                  | **Answer** |
|---------------------------------------------------------------|------------|
| Can Azure manage a server that runs in Google Cloud?          | Yes        |
| Can staff sign in to it with their company account?           | Yes        |
| Does group membership alone switch access on and off?         | Yes        |
| Does removing the permission block new sign-ins?              | Yes        |
| Does removal break the server or the person's account?        | No         |

### **Risks and recommendations**

| **Risk**                                                                                                                                                                                                          | **Recommendation**                                                                                         |
|-------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|------------------------------------------------------------------------------------------------------------|
| **Cloud defaults can undo your rules.** A default firewall rule left the server's remote-desktop port open to the whole internet, even though a narrower rule had been added. The lab's own check tool missed it. | Check every rule that applies to a server, not only the one you created, and turn off broad default rules. |
| **A denied sign-in does not look like an error.** The user simply sees the sign-in prompt again, which can confuse a help desk.                                                                                   | Train support staff on this behavior, and use the server's security log as the record of the denial.       |
| **The server's name must match exactly.** A name mismatch stopped sign-in before permissions were even checked.                                                                                                   | Use one naming standard across cloud consoles, the identity system, and documentation.                     |

### **Cost**

The server is stopped, not deleted, and protected from accidental deletion while the lab waits for grading. Only its disk is billed in the meantime.

### **Limits of this result**

This was a lab with one server and one test user. It shows the design works; it was not tested at production scale.

---

## **Technical Overview**

### **Architecture**

```text
Entra user (tiqs-devsecops@tiqs.net) ─► Entra group SEIR_ARC_Users ─► Azure RBAC: Virtual Machine User Login
                                                                            │ (scope: the Arc machine)
                                                                            ▼
Entra device (seir-crosscloud-01) ◄── AADLoginForWindows extension ◄── Azure Arc (SEIR-ARC-RG, eastus)
                                                                            ▲
                                                Connected Machine agent ────┘
                                                                            │
                                Windows Server 2025 VM on Compute Engine (us-central1-a)
```

| **Layer**             | **Technology**                                    | **Responsibility**                                                     |
|-----------------------|---------------------------------------------------|------------------------------------------------------------------------|
| **Compute**           | Google Compute Engine, Windows Server 2025        | Runs the server; RDP allowed from one `/32` only                       |
| **Management bridge** | Azure Arc Connected Machine agent                 | Projects the server into Azure with a system-assigned managed identity |
| **Device identity**   | `AADLoginForWindows` extension, Entra device join | Lets Windows accept Entra sign-ins (`AzureAdJoined : YES`)             |
| **User identity**     | Entra member user on custom domain `tiqs.net`     | The person signing in                                                  |
| **Authorization**     | Azure RBAC `Virtual Machine User Login`           | Decides who may sign in, without administrator rights                  |

### **Test design**

| **Gate** | **Test**                                | **Result**                                                                                               |
|----------|-----------------------------------------|----------------------------------------------------------------------------------------------------------|
| **1–4**  | Build: VM, Arc, device join, Entra user | VM running; Arc `Connected`; extension `Succeeded`; user enabled                                         |
| **5**    | Direct user role assignment             | Sign-in allowed; `whoami` returned `azuread\tiqs-devsecops`; `net session` denied (not an administrator) |
| **6**    | Group-based authorization               | In group → allowed; removed → denied; added back → allowed. The role assignment itself never changed     |
| **7**    | Revocation                              | Group role removed; fresh sign-in denied; VM, Arc, device, user, and group all still healthy             |

### **Verification tooling**

- **Two Python verifiers** (`python/1-4-verify_all_gates.py` and `python/verify_final_all_gates.py`, about 4,100 lines together) check the lab through the Azure and Google Cloud CLIs, read-only.
- **Results:** 37 `PASS`, 0 `FAIL`, 4 `MANUAL` after Gate 4; 49 `PASS`, 0 `FAIL`, 0 `ERROR`, 5 `MANUAL` after Gate 7.
- **Seven read-only PowerShell 7 scripts**, one per gate, print reports that are safe to screenshot (no IPs, subscription or tenant IDs, or admin accounts).
- **33 screenshots** with sensitive values covered, reviewed again before the repository was made public.

### **Infrastructure as Code**

[**`terraform/`**](terraform/README.md) describes the same lab in two roots with separate remote state in Google Cloud Storage: the VM side (firewall rule, VM, Arc resource group) and the identity side (login extension, Entra user and group, role assignment). It took over the hand-built lab through `import` blocks: each apply reported 3 imported, 0 added, 1 changed, 0 destroyed, and the next plan showed no changes. A single `gate` variable moves the login role between the user, the group, or nobody, so Gates 5 to 7 can be replayed from code.

### **Engineering findings**

- **Allow rules add up.** GCP's `default-allow-rdp` (`0.0.0.0/0`) overrode the intended `/32` rule, and the supplied verifier checked only the named rule, so it reported a pass. The Gate 1 PowerShell check and the Terraform preflight script now check every rule that opens TCP 3389, and the same fix for the Python verifiers was reported to the instructor.
- **The computer name is an identity.** Using the wrong hostname for Entra RDP failed with `AADSTS293004` before RBAC was evaluated.
- **Entra logs show authentication, not authorization.** After revocation, Entra still logged successful sign-ins; the denial is visible only on the VM, as the absence of a Windows logon event (4624) for the user.
- **Tooling defects reported upstream.** Twelve documentation and script issues, including Windows `.cmd` launching and changed CLI output shapes, were written up with suggested fixes in [**`deliverables/instructor-feedback.md`**](deliverables/instructor-feedback.md). Eight troubleshooting reports follow a fixed format: symptom, layer, commands, output, diagnosis, fix, verification.

**Stack:** Google Compute Engine · VPC firewall · Azure Arc · Microsoft Entra ID · Azure RBAC · Windows Server 2025 · Terraform · Python · PowerShell 7 · Azure CLI · gcloud CLI

Full design, evidence, and troubleshooting: [**README.md**](README.md).

---

## **For Recruiters**

### **What this project is, in plain language**

Think of a building with a badge reader.

| **At an office building**                               | **In this project**                                                       |
|---------------------------------------------------------|---------------------------------------------------------------------------|
| The building is owned by a different landlord           | The server runs in Google Cloud, not Microsoft's cloud                    |
| Your company installs its own badge reader on the door  | Azure Arc connects the server to Microsoft's management tools             |
| Your company badge works on that reader                 | Staff sign in with their normal Microsoft work account                    |
| Security adds or removes your floor from your badge     | One permission, given to a group, decides who can sign in                 |

I built this connection between two cloud providers, Google Cloud and Microsoft Azure, proved who could and could not sign in, and then took access away cleanly. I also wrote automated checks, troubleshooting reports, and a Terraform version that now manages the lab.

### **What was proven**

- ✅ **Connected:** a Google Cloud server was brought under Microsoft Azure management.
- ✅ **Allowed:** a staff member signed in with their company account, with no administrator rights.
- ✅ **Group-controlled:** adding and removing the person from a group switched their access on and off.
- ✅ **Revoked:** after the permission was removed, new sign-ins were denied, and nothing else broke.
- ✅ **Verified:** the final automated check returned 49 passed and 0 failed.

One finding stood out: a default setting in Google Cloud left the server's remote-desktop port open to the whole internet, and the lab's own check tool missed it. I found it, closed it, and wrote new checks that catch it.

### **Skills this project shows**

| **Skill (common job-posting term)**               | **Where it shows up in this project**                                         |
|---------------------------------------------------|-------------------------------------------------------------------------------|
| **Hybrid and multi-cloud management (Azure Arc)** | Managed a Google Cloud server from Microsoft Azure                            |
| **Identity and Access Management (IAM)**          | Controlled server sign-in with Microsoft Entra ID                             |
| **Role-based access control (RBAC)**              | Granted sign-in through a role assigned to a group, then removed it           |
| **Zero Trust and least privilege**                | The user could sign in but was not an administrator                           |
| **Network security**                              | Limited remote desktop to one address and found a hidden world-open rule      |
| **Infrastructure as Code (Terraform)**            | Took over the hand-built lab with Terraform and manages it from code          |
| **Automation and scripting (Python, PowerShell)** | Fixed and ran two Python verifiers and wrote seven PowerShell check scripts   |
| **Troubleshooting**                               | Eight written reports across network, identity, and tooling layers            |
| **Quality feedback**                              | Reported twelve documentation and script issues to the instructor, with fixes |
| **Cloud cost control**                            | Stopped the server and protected it from deletion, so only storage is billed  |
| **Technical writing**                             | README, troubleshooting reports, and restart checklist                        |

**Roles this work relates to:** Cloud Engineer, Cloud Security Engineer, Identity and Access Management (IAM) Engineer, Hybrid Cloud Engineer, and DevSecOps Engineer.

**Scope, stated plainly:** this is a training lab with one server and one test user. It was not run at production scale.

---

## **About the Author**

| **Role**          | **Name**                                                                                                                        |
|-------------------|---------------------------------------------------------------------------------------------------------------------------------|
| **Author**        | T.I.Q.S.                                                                                                                        |
| **Program**       | SEIR-1 Cross-Cloud IAM Lab                                                                                                      |
| **Repository**    | [**tiqsclass6/class-7-5-azure-labs**](https://github.com/tiqsclass6/class-7-5-azure-labs/tree/cross-cloud-iam-azure-to-gcp-lab) |
| **LinkedIn Post** | [**Project write-up on LinkedIn**](https://www.linkedin.com/feed/update/urn:li:activity:7538497680776482816/)                   |
| **Last Updated**  | December 14, 2026                                                                                                               |
