# **Troubleshooting Report — AADSTS293004: Target Device Not Found**

**Lab:** SEIR-1 Cross-Cloud IAM — Gate 5 (step 5.15)
**Date:** 2026-11-10 (03:50 UTC / 2026-11-09 7:50 PM PST)
**User:** `tiqs-devsecops@tiqs.net`
**Target server:** `seir-crosscloud-01` (GCP `<VM_PUBLIC_IP>`, Azure Arc, Entra joined)
**Tenant:** `<TENANT_ID>`

---

## **Symptom**

Using Remote Desktop with **"Use a web account to sign in to the remote
computer"** enabled, the Microsoft sign-in page accepted the user and then
failed with:

```text
Something went wrong.

Error Code:     -895352830
Request Id:     ba7f0579-d476-4d29-b8b8-095839685600
Correlation Id: aabbbd00-9f59-4d98-8768-b3acb1fe0200
Timestamp:      2026-11-10T03:50:16.901Z
Message:        AADSTS293004: The target-device identifier in the request
                SEIR-CROSSCLD01 was not found in the tenant
                <TENANT_ID>.
```

No Windows session was created.

---

## **Suspected Layer**

```text
ENTRA DEVICE IDENTITY  ->  name of the target device in the sign-in request
```

Layers ruled out before investigating:

| **Layer**             | **Status at time of error** | **Evidence**                                                        |
|-----------------------|-----------------------------|---------------------------------------------------------------------|
| **GCP network / RDP** | Healthy                     | `Test-NetConnection <VM_PUBLIC_IP> -Port 3389` → `True` (Gates 1–4) |
| **Azure Arc**         | Healthy                     | `azcmagent show` → `Connected`                                      |
| **Entra device join** | Healthy                     | `dsregcmd /status` → `AzureAdJoined : YES`                          |
| **Entra user**        | Healthy                     | Sign-in page accepted `tiqs-devsecops@tiqs.net`; `Member`, enabled  |
| **Azure RBAC**        | Present                     | `Virtual Machine User Login` assigned at the Arc machine scope      |

The error message itself names the problem: Entra could not find a **device**
called `SEIR-CROSSCLD01`. That points at the device name in the request, not at
the network, the user's password, or authorization.

---

## **Commands Used**

Check what name the workstation's hosts file maps to the VM (workstation):

```bash
grep -inE "seir|<VM_PUBLIC_IP>" /c/Windows/System32/drivers/etc/hosts
```

List the device names Entra actually knows (Microsoft Graph):

```bash
az rest --method get \
    --url "https://graph.microsoft.com/v1.0/devices?\$select=displayName,deviceId,trustType" \
    --query "value[].{name:displayName,deviceId:deviceId,trust:trustType}" -o table
```

Cross-reference with the VM's own view of its identity (inside the VM, from
Gate 3):

```powershell
dsregcmd /status
```

---

## **Relevant Output**

Hosts file:

```text
29:<VM_PUBLIC_IP> SEIR-CROSSCLD01
```

Devices in the tenant:

```text
Name                DeviceId                              Trust
------------------  ------------------------------------  ---------
<WORKSTATION>         7225cc62-0050-4523-ae8f-850828729375  Workplace
seir-crosscloud-01  fc0c20fd-6a96-4d02-a430-49baef6db27c  AzureAd
```

VM device state (Gate 3):

```text
AzureAdJoined : YES
  Device Name : seir-crosscloud-01
     DeviceId : fc0c20fd-6a96-4d02-a430-49baef6db27c
```

Entra sign-in log for the user (times in PST):

| **Time**       | **Application**          | **Status** | **Error code** |
|----------------|--------------------------|------------|----------------|
| **7:10:15 PM** | Microsoft Remote Desktop | Failure    | 293004         |
| **7:11:08 PM** | Microsoft Remote Desktop | Failure    | 293004         |
| **7:50:15 PM** | Microsoft Remote Desktop | Failure    | 293004         |

The 7:50:15 PM PST entry matches the error screen timestamp
(`2026-11-10T03:50:16Z`).

---

## **Diagnosis**

The name `SEIR-CROSSCLD01` was the **example hostname from `gate5.md`**
(step 5.10), copied into both the hosts file and the RDP "Computer" field
instead of the server's real device name.

With web-account RDP sign-in, the name typed into `mstsc` has two separate jobs:

```text
1. NETWORK    "SEIR-CROSSCLD01"  -> hosts file -> <VM_PUBLIC_IP>   (worked)
2. IDENTITY   "SEIR-CROSSCLD01"  -> Entra device lookup            (FAILED)
```

Because the hosts entry pointed to the correct IP, the network side worked and
the problem looked like an authentication failure. But Entra issues the RDP
sign-in token **for a specific device**, looked up by name. No device named
`SEIR-CROSSCLD01` exists in the tenant — the device is `seir-crosscloud-01` —
so token issuance failed with `AADSTS293004` before Azure RBAC was ever
evaluated.

Note: the VM's 15-character NetBIOS name, `SEIR-CROSSCLOUD` (visible as
`SEIR-CROSSCLOUD\seir-local-admin` in `dsregcmd`), would not match either. The
name to use is the **Entra device display name**, `seir-crosscloud-01`.

```text
NETWORK DESTINATION   is not the same thing as   DEVICE IDENTITY
```

---

## **Remediation**

Replace the hosts entry so the real device name resolves to the VM
(PowerShell as Administrator, workstation):

```powershell
$hosts = "C:\Windows\System32\drivers\etc\hosts"
(Get-Content $hosts) -replace '^<VM_PUBLIC_IP>\s+SEIR-CROSSCLD01$', "<VM_PUBLIC_IP>`tseir-crosscloud-01" |
    Set-Content $hosts
```

Then connect with `mstsc` to **`seir-crosscloud-01`** (web-account sign-in
still enabled).

No Azure, Entra, Arc, RBAC, or GCP configuration was changed.

---

## **Verification**

Hosts entry and name resolution:

```powershell
Get-Content $hosts | Select-String "<VM_PUBLIC_IP>"
Resolve-DnsName seir-crosscloud-01
```

```text
<VM_PUBLIC_IP>   seir-crosscloud-01

Name       : seir-crosscloud-01
QueryType  : A
IP4Address : <VM_PUBLIC_IP>
```

Login succeeded and produced an Entra user session (inside the VM):

```powershell
whoami
net session
```

```text
azuread\tiqs-devsecops

System error 5 has occurred.
Access is denied.
```

Entra sign-in log after the fix (times in PST):

| **Time**       | **Application**          | **Status** | **Error code** | **Source IP**  |
|----------------|--------------------------|------------|----------------|----------------|
| **7:53:34 PM** | Microsoft Remote Desktop | Success    | 0              | Workstation    |
| **7:56:51 PM** | Windows Sign In          | Success    | 0              | <VM_PUBLIC_IP> |
| **7:57:00 PM** | Windows Sign In          | Success    | 0              | <VM_PUBLIC_IP> |

The successful login shows both halves of the flow: the workstation obtained a
token for the device (`Microsoft Remote Desktop`), and the VM itself completed
the Windows sign-in (`Windows Sign In`, from the VM's own IP).

An entry at 7:53:29 PM (`Microsoft Remote Desktop`, Failure, error `50206`)
occurred five seconds before the first success. Its failure reason, retrieved
from the sign-in log on 2026-11-16:

```text
50206: The user or administrator has not consented connecting to the
target-device: '{identifier}'. Send an interactive authorization request for
this user and target-machine.
```

This is the expected **first-connection consent** step, not a fault. The first
web-account RDP connection to a new device requires the user to approve it
("Allow remote desktop connection?"). Once consent was given, the next request
(7:53:34 PM) succeeded.

---

## **Side Issues Encountered**

| **Issue**                                        | **Cause**                                                | **Resolution**                                         |
|--------------------------------------------------|----------------------------------------------------------|--------------------------------------------------------|
| **Error looked like a sign-in/password failure** | The Microsoft sign-in page displays device-lookup errors | Read the AADSTS code instead of resetting the password |
| **`az ad device list` not recognized**           | Azure CLI has no `az ad device` command group            | Queried Microsoft Graph `/devices` with `az rest`      |

---

## **Residual Notes**

- The hosts entry is lab-only. Remove it when the lab ends, or update it if the
  VM's external IP changes.
- **To report to instructor:** the example name `SEIR-CROSSCLD01` in
  `gate5.md` resembles a real hostname and is easy to copy. Telling students to
  use the device name shown by `dsregcmd /status` or Entra **Devices** would
  prevent this error.

---

## **Lesson**

```text
With Entra web-account RDP, the computer name is an IDENTITY, not just an ADDRESS.
It must match the device name Entra knows.
```

Read the AADSTS code before changing anything: `293004` said *exactly* which
object Entra could not find, which ruled out the password, RBAC, Arc, and the
network in one step.
