# CLAUDE.md

Guidance for Claude Code when working in this repository.

## What this repo is

A lab-course repository for **SEIR-1 — AWS Connectivity: Module 1** ("Balerica Bank"). It is documentation and verification tooling, not application code. It teaches a cross-cloud workforce identity design:

- **Microsoft Entra ID** — human identity authority (SAML for authentication, SCIM for provisioning users/groups).
- **AWS IAM Identity Center** (organization instance) — AWS workforce access broker, Permission Sets, account assignments.
- **AWS Managed Microsoft AD** (`corp.balericabank.com`, NetBIOS `BALBANK`) — Windows/Kerberos identity for the host `BALBANK-APP01`.
- **EC2 IAM role** (`BalericaLegacyBankEC2Role`) — workload identity for `BALBANK-APP01` calling AWS APIs.

These are three separate identity planes. Do not conflate them when editing docs or checker logic.

## Repository layout

```
cross-cloud-iam-azure-to-aws-lab/
├── gates/
│   ├── readme-lab-instructions.md   # Lab overview (SEIR-1), gate summaries (the only overview; gates/readme.md was removed)
│   └── gate01.md … gate12.md        # One lab gate each (objective, steps, verification)
├── python/
│   ├── Final_All_Gates_Checker.py   # Master verifier for Gates 01–12 (~2.6k lines)
│   ├── 1-5GatesChecker.py           # Earlier checker covering Gates 1–5 only
│   └── tests/test_checker_logic.py  # Offline unit tests for checker logic (make test)
├── scripts/                         # deploy.sh, cleanup.sh (cleanup and teardown), iam_role.sh (make deploy/cleanup/teardown/role)
├── evidence/gate01/ … gate12/       # Student evidence: screenshots, checker transcripts, gateNN-verification.json (complete for every gate doc's screenshot list; text records masked)
├── policies/                        # balerica_operator_policy.json, trust.json, Identity Center SAML .cer
├── reports/                         # Checker JSON reports (generated; hold account/tenant IDs, not for publishing)
├── docs/                            # Project documents
│   ├── EXECUTIVE_SUMMARY.md         # One-page, non-technical summary of results, risks, and next steps
│   ├── RUNBOOK.md                   # Build, test, revocation, evidence, teardown procedure
│   └── images/                      # Images for the documents
│       ├── diagram.png              # Still version of the architecture diagram
│       └── diagram.svg              # Animated version shown in README.md (CSS only, no scripts); change both together
├── terraform/                       # Terraform version of the lab (infrastructure)
│   ├── 0-authentication.tf          # Terraform and provider versions; AWS account check
│   ├── 1-backend.tf                 # Local state for the infrastructure
│   ├── 2-variables.tf               # Account, region, network, directory, and role inputs
│   ├── 3-locals.tf                  # Canonical and control tags; subnet layout
│   ├── 4-vpc.tf                     # VPC and internet gateway
│   ├── 5-subnets.tf                 # Nine subnets, three route tables, and the public route
│   ├── 6-nat.tf                     # Regional NAT gateway and private routes
│   ├── 7-security-group.tf          # Security group and its rules
│   ├── 8-iam.tf                     # EC2 role, SSM policies, and instance profile
│   ├── 9-directory.tf               # AWS Managed Microsoft AD (Gate 01)
│   ├── 10-compute.tf                # BALBANK-APP01 and NOT-BALERICA-TEST01 (Gates 02 and 08)
│   ├── 11-domain-join.tf            # Domain join through SSM (Gate 02)
│   ├── 12-outputs.tf                # Resource IDs and next steps
│   ├── README.md                    # How to run it, what stays manual, and troubleshooting
│   ├── terraform.tfvars.example     # Example inputs for the infrastructure
│   ├── identity/                    # Identity side, with its own state
│   │   ├── 0-authentication.tf      # AWS and Entra provider versions; account and tenant checks
│   │   ├── 1-backend.tf             # Local state for the identity side
│   │   ├── 2-variables.tf           # Account, tenant, app name, and stage switches
│   │   ├── 3-entra-groups.tf        # Entra groups and their app assignment (Gate 07)
│   │   ├── 4-operator-access.tf     # Operator permission set, policy, and assignment (Gate 09)
│   │   ├── 5-outputs.tf             # Group IDs and permission set ARN
│   │   └── terraform.tfvars.example # Example inputs for the identity side
│   └── scripts/                     # Helper scripts
│       ├── preflight.sh             # Read-only checks before apply
│       └── post_apply.sh            # Sets the directory password and confirms the domain join
├── Makefile                         # deploy, role, cleanup, teardown, check, check-foundations, check-revoked, test
├── balerica-network.env             # Network state from deploy.sh; after teardown only AWS_REGION and VPC_CIDR
├── .gitattributes                   # LF line endings for scripts and the Makefile
├── .gitignore                       # Secrets, reports/, local state, caches
├── RECRUITER.md                     # Plain-language guide: use case, executive, technical, and recruiter sections
├── README.md                        # Project overview, results, evidence index
└── CLAUDE.md                        # This file
```

## Gate progression

Gates must be completed in order; each is validated before moving on.

| Gate | Topic                                                                                                                                                     |
|------|-----------------------------------------------------------------------------------------------------------------------------------------------------------|
| 01   | Build AWS Managed Microsoft AD                                                                                                                            |
| 02   | Join BALBANK-APP01 to the domain (SSM, EC2 role)                                                                                                          |
| 03   | Enable IAM Identity Center as an **organization** instance                                                                                                |
| 04   | Create Entra gallery app "AWS IAM Identity Center" (SAML selected, federation not completed)                                                              |
| 05   | Complete SAML federation                                                                                                                                  |
| 06   | Enable SCIM provisioning (assigned users/groups only)                                                                                                     |
| 07   | Create `AWS_Balerica_ReadOnly`, `_Operators`, `_Admins` groups                                                                                            |
| 08   | Tag resources `Project=BalericaBank`, `Environment=SEIR`, `Application=BalericaLegacyBank`; create control `NOT-BALERICA-TEST01` (`Project=OtherProject`) |
| 09   | Create `BalericaBank-Operator` Permission Set (EC2 Describe/Start/Stop/Reboot, tag-conditioned)                                                           |
| 10   | Positive authorization test (expect allow on BALBANK-APP01)                                                                                               |
| 11   | Negative authorization test (expect deny on NOT-BALERICA-TEST01)                                                                                          |
| 12   | Remove user from Entra group, SCIM sync, verify revocation with a fresh session                                                                           |

## Key domain rules (keep consistent in all edits)

- **SAML = authentication. SCIM = provisioning/lifecycle. Permission Set = authorization. Resource tag = classification.** Do not use these interchangeably.
- Authorization-boundary tags (`Project`, `Environment`, `Application`) must not be modifiable by Operators; the Operator permission set must not grant `ec2:TerminateInstances`, `ec2:CreateTags`, `ec2:DeleteTags`, or AdministratorAccess.
- Gate 12 revocation tests must use a **fresh** browser session, fresh AWS session, and fresh CLI SSO session. Cached sessions are not valid revocation evidence.
- Evidence screenshots/output must never contain passwords, SCIM tokens, access keys, session tokens, cookies, or private keys.
- Troubleshooting follows layers: observe → collect evidence → identify layer → verify → repair. Don't "delete everything and start over." Don't troubleshoot AD when the problem is SAML, and vice versa.

## Checker (`python/Final_All_Gates_Checker.py`)

- **Standard library only.** Shells out to `aws` and `az` CLIs. Do not add third-party dependencies.
- **Read-only by design.** It must not create, update, tag, start, stop, reboot, or delete cloud resources. Gate 10/11 authorization checks use EC2 `--dry-run` (`DryRunOperation` = allowed, `UnauthorizedOperation` = denied). Gate 02 may use SSM `SendCommand` **only** for read-only PowerShell.
- **Never print or persist the SCIM access token.**
- Result vocabulary: `PASS`, `FAIL`, `ERROR`, `MANUAL`. `MANUAL` is deliberate for things that cannot be verified read-only; never convert it into a false `PASS`.
- Exit codes: `0` = no FAIL/ERROR; `2` = one or more FAIL/ERROR.
- Writes a JSON report (`balerica_all_gates_report.json`).
- All resource names and tags are CLI arguments with defaults matching the lab (see `parse_args()`, ~line 2476). Keep those defaults in sync with the gate docs when either changes.
- Common invocations are Make targets. `USER_UPN` is required. Reports go to `reports/`.
  ```bash
  make check USER_UPN=<test-user-upn> OPERATOR_PROFILE=balerica-operator
  make check-foundations USER_UPN=<test-user-upn>
  make check-revoked USER_UPN=<test-user-upn> OPERATOR_PROFILE=balerica-operator
  make test
  ```
  Infrastructure: `make deploy`, `make role`, `make cleanup` (billing only; keeps the network and EC2 role), `make teardown` (also removes the VPC, subnets, route tables, IGW, security groups, and EC2 role/profile, then clears the state file). Those require `EXPECTED_ACCOUNT_ID` and `EXPECTED_TENANT_ID` (`make role` does not).

## Editing conventions

- Gate docs follow a consistent structure: Objective → Architecture diagram (ASCII) → Steps → Verification → Expected results. Preserve that structure when editing.
- Architecture diagrams are plain-text ASCII in fenced `text` blocks. Keep them that way.
- When changing a default name, tag, or group in the checker, update the matching gate doc (and vice versa).
- Result counts in README section 4 ("N of N criteria") come from the gate doc's Success Criteria checklist and the matching `gateNN-verification.json`; Gate 09 is 24 of 24. Checker `PASS` counts (README section 5.1; Gate 09 has 21) measure something else, so do not mix the two. Verify a count against the checklist before writing it.
- `gates/readme-lab-instructions.md` is the only lab overview (`gates/readme.md` was removed). Keep it consistent with the gate docs and README section 4 when either changes.
- Do not add files under `evidence/` or `reports/` on the user's behalf; those are student output folders.

## Evidence

- **Naming.** `gateNN-screenshot-<N><letter>-<short-description>.<ext>`, where `N` is the "Screenshot N" number in the gate doc. Files from the original build have no prefix; captures from rebuilt labs use `gateNN-rebuild-…` (first rebuild) and `gateNN-rebuild2-…` (second rebuild, 2026-12-05 UTC). Checker transcripts are `.txt`. Do not rename existing files.
- **Workflow.** Capture to the scratchpad, mask, stage under `evidence-staging/gateNN/` in the scratchpad, then give the user a `cp` command. Never copy into `evidence/` yourself.
- **Masking.** Before staging, mask the AWS account ID (console badge, instance ARNs; `############` in text transcripts), the Entra tenant ID (certificate and metadata pages; `<tenant-id>` in text, including the Gate 04 line of checker transcripts, but `TENANT-ID-REDACTED` in XML, where angle brackets break the file; check that JSON and XML still parse), the Azure admin sign-in name (`<AZURE_ADMIN_UPN>` in text), the account name and email, personal emails (`<PERSONAL_EMAIL>` in text; for example the Entra provisioning notification email), role IDs that start with `AROA` (they decode to the account ID), the Windows username and PC name in terminal prompts and paths (`<user>` in text), and the browser bookmarks bar and profile picture, including the photo in the Entra admin center's top-right corner. The tenant ID can also appear in a sign-in page's address bar and, without dashes, in a provisioning Job ID. Lab identities (test UPNs, group names, the Identity Store ID) stay visible. Look at the image again after masking.
- **Masking state (2026-12-12).** Every text record in `evidence/` (JSON verification records, Gate 12 transcripts, the Gate 05 SAML `.xml`) has the account ID and tenant ID replaced with the placeholders above; a search found neither ID, and all JSON and the XML parse. On 2026-12-12 the Azure admin sign-in name was masked in the five records that held it. On 2026-12-13 a personal email was masked in the Gate 06 record and the Windows username in three Gate 12 transcripts, and 20 screenshots were masked again. Keep it that way: after adding or editing a text record, `grep -rlE` for both IDs, the admin sign-in name, personal emails, and the Windows username, then re-parse. README section 3 (design rules) records the masking rules, so update it if they change. `reports/` is not masked (generated, not for publishing). The backup the masking command made (`../balerica-evidence-backup`, unmasked originals) was deleted on 2026-12-05 once the checks passed; a later masking run creates it again, and the user deletes it after the checks. Never copy from it into the repo. Once it is gone, `reports/` is the only place in the lab folder where the real values remain.
- **Commands that edit evidence.** Changes to files already in `evidence/` are the user's to run; give the command with a backup step first. Write it for Git Bash and tell the user to run it in their Git Bash window: the `!` prefix in this session runs PowerShell, where `grep`, `sed -i`, and `while read` fail without changing anything. Use the bulk mask and check commands in RUNBOOK section 8.1 rather than writing new ones: they back up first, treat `.xml` separately, and end with an ID search plus JSON and XML parsing. RUNBOOK section 10.3 lists both known failures (ran in PowerShell; `<tenant-id>` broke the XML).
- **Browser captures** are read-only console views. Anything beyond reading, such as opening a Session Manager shell, needs the user's explicit approval for that action.
- **Gate 12 #11 and #12** (workload and domain health after revocation) need the lab running and the user revoked. `make check-revoked` passes `--skip-remote-windows`, so run the checker directly with `--expect-revoked` and without that flag. Log out the Operator CLI profile first; a cached session makes Gate 10 `FAIL`.
- **Gate 06 names differ from the doc.** The doc says `scimtest@TheoWAFUniversity…` and `AWS_SCIM_Gate06_Test`; the lab used `scimtest-gate06@theinternationalquietstorm.com` and `AWS_SCIM_Gate06`.
- **README sync.** When evidence files are added, update README section 3 (tree), 5.2 (embedded screenshots), and 5.3 (file table). Every `evidence/…` link must resolve. Masking rules live in three places, so change them together: this file (Evidence), RUNBOOK section 8.1, and README section 3 (design rules).

## Git

- This folder is a git repository. Remote `origin` is `tiqsclass6/class-7-5-azure-labs` (one lab per branch, unrelated histories); this lab is the orphan branch `cross-cloud-iam-azure-to-aws-lab`. Do not merge it with the other branches.
- Commit or push only when the user asks. Before each commit, scan the staged files for the real account and tenant IDs and for secrets. `policies/balerica_operator_policy.json` keeps `<AWS_ACCOUNT_ID>` as a placeholder; never commit the real ID there.
- The repository has been **public** since 2026-12-13, so a push publishes at once. Before each push, also search text, binary files, and commit details for personal emails, the user's full name (they appear as `T.I.Q.S.`), the Windows username and PC name, and `AROA` role IDs, and look at every new image.
- A ruleset blocks force-pushes and deletion on all four branches, including for the owner. Do not turn it off unless the user asks. Secret scanning and push protection are on.
- `.gitattributes` keeps `*.sh` and the `Makefile` in LF, because CRLF breaks them under bash.

## Terraform (`terraform/`)

- Same names, tags, and defaults as `scripts/deploy.sh` and the checker. Change all three together.
- Never run it alongside a `make deploy` build, and never use `cleanup.sh` on a Terraform build.
- `terraform/` (billable) and `terraform/identity/` (Entra groups, permission set) have separate state, so a destroy keeps the identity connections. Do not merge them.
- Keep the real directory password and the SCIM token out of state. Do not manage group members in Terraform, because that would undo a Gate 12 revocation.
- `terraform plan` is read-only. Run `apply` or `destroy` only when the user asks for that specific run.

## Lab status

- `docs/RUNBOOK.md` "Current status" records whether the lab is running or torn down. Update it after every `make deploy` or `make teardown`.
- Every checker run overwrites `reports/balerica_all_gates_report.json`. README section 5.1 says which run it holds, so update that too.

## Environment

- Developed on Windows 11 with Git Bash and PowerShell available. Use forward slashes or quoted paths in Bash commands.
- Running the checker requires the AWS CLI (with SSO profiles configured) and the Azure CLI, authenticated against the relevant tenant and account.
