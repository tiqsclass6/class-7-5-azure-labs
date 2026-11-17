# **Troubleshooting Report — Minor Issues (Gates 1–2)**

**Lab:** SEIR-1 Cross-Cloud IAM
**Date:** 2026-11-09
**VM:** `seir-crosscloud-01`

Three small issues that looked like failures but were not. Each is recorded
in the required format.

---

## **Issue 1 — Metadata Response Shown as Numbers (Gate 1.19)**

### **Symptom (Issue 1)**

Inside the VM:

```powershell
Invoke-WebRequest `
    -Headers @{"Metadata-Flavor"="Google"} `
    -Uri "http://metadata.google.internal/computeMetadata/v1/instance/name"
```

```text
StatusCode        : 200
StatusDescription : OK
Content           : {115, 101, 105, 114…}
RawContentLength  : 18
```

The VM name was expected; a list of numbers was returned.

### **Suspected Layer (Issue 1)**

```text
POWERSHELL OUTPUT FORMATTING  (not the metadata service)
```

`200 OK` and the `Metadata-Flavor: Google` response header showed the service
answered correctly.

### **Diagnosis (Issue 1)**

The metadata server labels the response with a content type PowerShell 7 does
not treat as text, so `Content` is shown as raw bytes. `115 101 105 114` are
the ASCII codes for `s e i r`, and `RawContentLength : 18` equals the length of
`seir-crosscloud-01`.

### **Remediation (Issue 1)**

Decode the bytes as UTF-8:

```powershell
$r = Invoke-WebRequest `
    -Headers @{"Metadata-Flavor"="Google"} `
    -Uri "http://metadata.google.internal/computeMetadata/v1/instance/name"
[System.Text.Encoding]::UTF8.GetString($r.Content)
```

### **Verification (Issue 1)**

```text
seir-crosscloud-01
```

---

## **Issue 2 — `PermissionDenied` While Listing Services (Gate 2.16)**

### **Symptom (Issue 2)**

Inside the VM (Administrator PowerShell):

```powershell
Get-Service | Where-Object { $_.Name -match "himds|gc" }
```

```text
Running  GCArcService       Guest Configuration Arc Service
Running  himds              Azure Hybrid Instance Metadata Service
...
Get-Service: Service 'WaaSMedicSvc (WaaSMedicSvc)' cannot be queried due to the following error: PermissionDenied
```

### **Suspected Layer (Issue 2)**

```text
WINDOWS SERVICE PERMISSIONS  (unrelated to Azure Arc)
```

### **Diagnosis (Issue 2)**

`Get-Service` with no name enumerates **every** service before the filter runs.
`WaaSMedicSvc` (Windows Update Medic Service) is a protected service that even
administrators cannot query, so PowerShell reports an error for it. The Arc
services in the same output were `Running`.

The regex filter also matched unrelated services (`GCEAgent*`, `NgcSvc`), and
did not match `ExtensionService`, which Gate 3 depends on.

### **Remediation (Issue 2)**

Query the Arc services by name:

```powershell
Get-Service himds, GCArcService, ExtensionService
```

### **Verification (Issue 2)**

```text
Status   Name               DisplayName
------   ----               -----------
Running  ExtensionService   Guest Configuration Extension Service
Running  GCArcService       Guest Configuration Arc Service
Running  himds              Azure Hybrid Instance Metadata Service
```

---

## **Issue 3 — Commands Run in the Wrong Place (Gates 1.20, 2.17)**

### **Symptom (Issue 3)**

From the workstation terminal:

```text
/usr/bin/bash: line 1: Get-Service: command not found
/usr/bin/bash: line 2: Get-Command: command not found
```

```text
/usr/bin/bash: line 1: azcmagent: command not found
```

### **Suspected Layer (Issue 3)**

```text
EXECUTION CONTEXT  (workstation bash vs. VM PowerShell)
```

### **Diagnosis (Issue 3)**

`Get-Service` and `Get-Command` are PowerShell cmdlets, and `azcmagent` is
installed only on the VM. These steps were run in the workstation's MSYS2 bash
shell instead of PowerShell inside the RDP session.

| **Where**                       | **What runs there**                                       |
|---------------------------------|-----------------------------------------------------------|
| **Workstation bash**            | `az ...`, `gcloud ...`, `python verify_*.py`              |
| **Workstation PowerShell**      | `Test-NetConnection`, `Resolve-DnsName`, hosts file edits |
| **VM PowerShell (RDP session)** | `azcmagent ...`, `Get-Service`, `dsregcmd`, `whoami`      |

### **Remediation (Issue 3)**

Re-ran the commands in PowerShell inside the VM.

### **Verification (Issue 3)**

- Gate 1.20 inside the VM: both `Get-Service himds` and `Get-Command azcmagent`
  returned nothing — the expected pre-Arc state.
- Gate 2: `azcmagent show` inside the VM reported `Agent Status : Connected`.

---

## **Lesson**

```text
Confirm what the output actually means before treating it as a failure:
the format (bytes vs. text), the scope (all services vs. the ones you need),
and the context (which machine and which shell).
```
