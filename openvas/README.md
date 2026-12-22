# OpenVAS on Google Cloud

Greenbone Community Edition (OpenVAS) as an on-demand vulnerability scanner on Google Cloud, deployed from your own computer. It is the Google Cloud part of the class's `openvas-ecs-Multi` project. The AWS parts and the GitHub Actions pipeline are left out.

This folder is its own Terraform root with its own state (`gs://class-7-5-assignments/cross-cloud-iam-entra-id-user-deployment-openvas`). It shares nothing with `../terraform`, so applying or destroying it cannot change the Entra user, the AWS connection, or Workforce Identity Federation.

## How it works

![OpenVAS scan flow](../docs/images/openvas-scan-flow.svg)

```text
 Claude Code users --HTTPS + bearer token--> MCP server (Cloud Run, scales to zero)
                                               | creates a VM from the template
 Cloud Scheduler (paused in the lab) ----------+
                                               v
               +---- scan VM (Ubuntu 24.04, internal IP only, one per scan) ------+
               | startup script: install Docker, pull Greenbone + runner          |
               | feeds -> redis, pg-gvm, gvmd, openvasd, ospd-openvas             |
               | runner: wait for feeds -> scan -> export -> upload to the bucket |
               | runner exits -> the VM deletes itself (hard cap: max run time)   |
               +------------------------------------------------------------------+
                                               v
   gs://<project>-openvas-scans/reports/YYYY/MM/<run_id>/{report.xml,csv,txt,summary.json}
```

## Folder contents

| Path                                                                                                                   | What                                                                                                                                             |
|------------------------------------------------------------------------------------------------------------------------|--------------------------------------------------------------------------------------------------------------------------------------------------|
| `terraform/apis.tf`                                                                                                    | Enables the APIs and creates the Artifact Registry repository (replaces the GitHub bootstrap)                                                    |
| `terraform/network.tf`                                                                                                 | Dedicated VPC, scanner subnet and Cloud NAT (`create_network = true`), optional IAP SSH rule                                                     |
| `terraform/iam.tf`                                                                                                     | Service accounts for the scan VM, MCP server and scheduler, with their roles                                                                     |
| `terraform/agents.tf`                                                                                                  | AI agents for the MCP server: one token and role each, from `mcp_agents`                                                                         |
| `terraform/scan_vm.tf`                                                                                                 | Instance template for the self-deleting scan VM                                                                                                  |
| `terraform/storage.tf`                                                                                                 | Scans bucket, the compose and defaults files, the token-hash secret                                                                              |
| `terraform/mcp.tf`                                                                                                     | Cloud Run MCP server (second stage), optional load balancer + Cloud Armor                                                                        |
| `terraform/schedule.tf`                                                                                                | Monthly Cloud Scheduler job (paused by default)                                                                                                  |
| `terraform/test_target.tf`                                                                                             | Optional lab scan target: e2-micro Ubuntu + nginx at `10.60.0.10`, no external IP, reachable only from the scanner (`create_test_target = true`) |
| `terraform/tests/plan.tftest.hcl`                                                                                      | Offline plan tests with a mock Google provider: both stages, the test target, the scan VM's bucket access                                        |
| `terraform/files/`                                                                                                     | `compose.yaml.tftpl` (Greenbone stack), `defaults.env.tftpl`, `startup.sh`                                                                       |
| `terraform/backend.tf`, `versions.tf`, `variables.tf`, `outputs.tf`, `terraform.tfvars.example`, `.terraform.lock.hcl` | Settings, provider versions, inputs, outputs                                                                                                     |
| `runner/`                                                                                                              | Drives a scan through gvmd and uploads the reports (`scan.py`, `storage.py`, `Dockerfile`, `requirements.txt`)                                   |
| `mcp_server/`                                                                                                          | Remote MCP server with its tests (`openvas_mcp/`, `tests/`, `Dockerfile`, `pyproject.toml`, `requirements*.txt`)                                 |
| `build-images.sh`                                                                                                      | Builds and pushes both images, writes `terraform/images.auto.tfvars`                                                                             |
| `scanctl`                                                                                                              | Admin CLI: connect Claude Code, run/stop scans, status, logs, fetch reports                                                                      |

The shared `runner/` and `mcp_server/` code still contains its dormant AWS branch (`backends/aws.py`); with `CLOUD=gcp` it is never loaded.

## Changes from the upstream GCP version

| Change                                                                                      | Why                                                                                         |
|---------------------------------------------------------------------------------------------|---------------------------------------------------------------------------------------------|
| No GitHub bootstrap or workflows; `apis.tf` + `build-images.sh` instead                     | Deployed from your computer; no deploy identity connected to the public repo                |
| `create_network = true` builds a VPC, subnet and NAT                                        | A new dedicated project has no network to attach to                                         |
| `images_pushed` stage switch                                                                | Cloud Run needs the image in the registry before it can be created                          |
| `schedule_enabled = false`, `max_scan_hours = 6`, `feed_wait_hours = 4`                     | Upstream defaults (monthly run, 168 h, 8 h) could keep a VM running for days                |
| `test_target.tf`                                                                            | A new project has nothing to scan; this gives the lab one authorized target                 |
| State in the class bucket under its own prefix                                              | Same bucket as the main deployment, separate state                                          |
| All files use LF line endings; a plan test checks the startup script and templates          | CRLF from a Windows copy broke the scan VM's startup script (`#!/bin/bash\r`)               |
| Cloud NAT with dynamic port allocation (1,024 to 8,192 ports per VM)                        | The default 64 ports ran out during the parallel image pulls                                |
| `startup.sh` pulls the images with up to 5 attempts before `docker compose up`              | One stalled download from Greenbone's registry ended the whole run                          |
| `runner/scan.py` sends `/32` (and `/128`) targets as plain IPs and a `/31` as two addresses | gvmd rejects IPv4 CIDR blocks narrower than /30 ("Error in host specification")             |
| MCP agents and their tokens come from Terraform (`agents.tf`), not `scanctl mcp-user`       | Every AI agent identity and role is in code, and removing a line revokes it                 |
| Custom roles instead of `roles/compute.instanceAdmin.v1`                                    | That role reached every VM in the project; the MCP server now reaches only `openvas-scan-*` |

## Prerequisites

- A **dedicated Google Cloud project** with billing. The MCP server and scheduler can create VMs in it.
- `gcloud auth login` and `gcloud auth application-default login`, Terraform 1.10+, Docker Desktop running, Git Bash.
- Targets you own and are authorized to scan. For the lab, `create_test_target = true` with `scan_targets = ["10.60.0.10/32"]`.

## Deploy

```bash
# first: create the dedicated project, link billing, enable Service Usage (../docs/RUNBOOK.md, 13.1)
cd openvas/terraform
cp terraform.tfvars.example terraform.tfvars     # set project_id; the lab scan_targets are already set
terraform init
terraform plan                                   # stage 1: everything except Cloud Run
terraform apply

../build-images.sh                               # builds, pushes, writes images.auto.tfvars
# set images_pushed = true in terraform.tfvars
terraform apply                                  # stage 2: Cloud Run MCP server
```

## Use

```bash
../scanctl mcp-connect claude-code-operator      # connects Claude Code; the token is not shown
../scanctl run 10.60.0.10/32                     # admin-only, bypasses the MCP allowlist
../scanctl status
../scanctl fetch <run_id>                        # to ~/Desktop/OpenVAS-Reports/
```

A scan takes about 5 minutes to start, then 1-3 hours to load the feeds, then the scan itself.

## Tests

```bash
cd openvas/terraform && terraform init -backend=false && terraform test   # 10 tests, mock Google provider
cd ../mcp_server && python -m pytest -q                                   # 27 tests (after pip install -r requirements*.txt)
```

## Cost (rough)

| Item                                           | Cost                                                                                    |
|------------------------------------------------|-----------------------------------------------------------------------------------------|
| Cloud Run MCP server                           | about $0 when idle                                                                      |
| Cloud NAT                                      | about $1/day while it exists                                                            |
| Test target (e2-micro, 10 GB disk)             | free tier for one e2-micro per billing account in us-central1; otherwise about $7/month |
| Scan VM (e2-standard-4, 100 GB disk)           | a few dollars per scan; only while scanning                                             |
| Bucket, registry, secret, paused scheduler job | cents per month                                                                         |

## Security notes

- The scan VM has no external IP and no inbound rules. It can delete only VMs named `openvas-scan-*` in its zone.
- The scan VM's bucket access is split by prefix: it reads `config/`, reads and clears `requests/`, and writes only `status/` and `reports/`. A compromised scan VM cannot change what later scans run.
- Scan IDs end in a random suffix, and scan requests are created only if they do not exist, so two scans started in the same second cannot overwrite each other.
- AI agents hold only an MCP token with a `viewer` or `operator` role, never a Google Cloud credential. Secret Manager stores hashes; the tokens are in the Terraform state.
- The MCP server's service account can create and delete only VMs named `openvas-scan-*`, and writes only `requests/` in the bucket. It cannot change scan settings or reports. Full list: [Runbook 13.6](../docs/RUNBOOK.md#136-ai-agents-mcp).
- The MCP server refuses targets outside `allowed_target_cidrs` and runs one scan at a time.
- The test target has no external IP and no Google Cloud access. Its only inbound firewall rule allows the scan VM's service account.
- Without `mcp_domain_name`, the Cloud Run URL is reachable from the internet and protected by bearer tokens alone.
- Reports describe vulnerabilities in real hosts. Treat them as confidential and keep them out of this public repo.

## Teardown

The bucket has `force_destroy = false`: empty it first, or the destroy stops there.

```bash
cd openvas/terraform && terraform destroy
```
