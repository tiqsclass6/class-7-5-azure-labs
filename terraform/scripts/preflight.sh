#!/usr/bin/env bash
# Read-only checks before terraform apply. Creates and changes nothing.
#   bash scripts/preflight.sh            before building the VM
#   bash scripts/preflight.sh identity   before building identity/
# Run terraform init and select the workspace in that folder first. Values come from terraform.tfvars or TF_VAR_ variables.
set -Eeuo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MODE="${1:-vm}"
case "$MODE" in
  vm) TF_DIR="$ROOT"; WORKSPACE=root ;;
  identity) TF_DIR="$ROOT/identity"; WORKSPACE=identity ;;
  *) echo "Usage: bash scripts/preflight.sh [identity]" >&2; exit 1 ;;
esac

problems=0
ok()  { echo "OK    $*"; }
bad() { echo "STOP  $*"; problems=$((problems + 1)); }
die() { echo "STOP  $*" >&2; exit 1; }

# Git Bash rewrites /subscriptions/... arguments. Turning that off for gcloud too would break gcloud.
az() { MSYS_NO_PATHCONV=1 command az "$@" | tr -d '\r'; }
gc() { gcloud "$@" --project="$PROJECT_ID" | tr -d '\r'; }

tfvar() {
  local value
  value=$(echo "var.$1" | terraform -chdir="$TF_DIR" console 2>/dev/null | tr -d '\r"') || true
  [[ -n "$value" && "$value" != *"known after apply"* && "$value" != null ]] \
    || die "No valid value for $1. Run terraform init, then set it in terraform.tfvars."
  printf '%s' "$value"
}

graph_count() {  # collection, displayName
  az rest --method get --url "https://graph.microsoft.com/v1.0/$1?\$filter=displayName eq '$2'&\$select=id" \
    --query 'length(value)' -o tsv
}

for tool in terraform gcloud az python; do
  command -v "$tool" >/dev/null || die "$tool is not installed or not on PATH"
done

# The state file is named after the workspace. The wrong one looks like an empty lab.
current=$(terraform -chdir="$TF_DIR" workspace show 2>/dev/null | tr -d '\r') || true
[[ "$current" == "$WORKSPACE" ]] \
  || die "Terraform is on workspace ${current:-none}. In that folder, run terraform init, then terraform workspace select -or-create $WORKSPACE."
ok "Terraform is on workspace $WORKSPACE"

SUBSCRIPTION_ID=$(tfvar subscription_id)
TENANT_ID=$(tfvar tenant_id)
RG=$(tfvar resource_group_name)

login=$(az account show --query "join(' ', [id, tenantId])" -o tsv 2>/dev/null) || die "Azure CLI is not signed in. Run az login."
[[ "${login,,}" == "${SUBSCRIPTION_ID,,} ${TENANT_ID,,}" ]] \
  || die "The Azure CLI is on a different subscription or tenant than terraform.tfvars. Run az account set."
ok "Azure login is on the expected subscription and tenant"

managed=$(terraform -chdir="$TF_DIR" state list 2>/dev/null || true)
importing=$(tfvar import_existing)

leftover() {  # name, what was found. A new build needs it absent, an import needs it present.
  if [[ "$importing" == true ]]; then
    [[ -n "$2" ]] && ok "$1 exists and will be imported" || bad "$1 was not found, so it cannot be imported."
  else
    [[ -z "$2" ]] && ok "$1 does not exist yet" || bad "$1 already exists ($2)."
  fi
}

if [[ "$MODE" == vm ]]; then
  PROJECT_ID=$(tfvar project_id)
  VM=$(tfvar vm_name)
  ZONE=$(tfvar zone)
  NETWORK=$(tfvar network)

  gcloud auth application-default print-access-token >/dev/null 2>&1 \
    && ok "Terraform can sign in to GCP" \
    || bad "Terraform cannot sign in to GCP. Run gcloud auth application-default login."
  active=$(gcloud config get-value project 2>/dev/null | tr -d '\r')
  [[ "$active" == "$PROJECT_ID" ]] \
    && ok "gcloud is on project $PROJECT_ID" \
    || bad "gcloud is on project ${active:-none}, not $PROJECT_ID. Run gcloud config set project $PROJECT_ID."
  api=$(gc services list --enabled --filter="config.name=compute.googleapis.com" --format="value(config.name)" 2>/dev/null) \
    || die "Cannot read project $PROJECT_ID. Check project_id, or run gcloud auth login."
  [[ -n "$api" ]] && ok "Compute Engine API is enabled" \
    || die "Compute Engine API is off. Run gcloud services enable compute.googleapis.com."

  # Allow rules add up, so one broad rule makes the /32 rule pointless.
  open=$(gc compute firewall-rules list --filter="network~/$NETWORK\$" --format=json | python -c '
import json, sys
def covers(allowed):
    if allowed["IPProtocol"] not in ("tcp", "6", "all"):
        return False
    ranges = [p.split("-") for p in allowed.get("ports", [])]
    return not ranges or any(int(r[0]) <= 3389 <= int(r[-1]) for r in ranges)
for rule in json.load(sys.stdin):
    tags = rule.get("targetTags", [])
    if (rule["direction"] == "INGRESS" and not rule.get("disabled")
            and {"0.0.0.0/0", "::/0"} & set(rule.get("sourceRanges", []))
            and not rule.get("targetServiceAccounts")
            and (not tags or "seir-rdp" in tags)
            and any(covers(a) for a in rule.get("allowed", []))):
        print(rule["name"])
' | tr -d '\r' | paste -sd' ' -)
  [[ -z "$open" ]] && ok "No firewall rule opens RDP to the internet" \
    || bad "RDP is open to the internet through: $open. Run gcloud compute firewall-rules update <name> --disabled."

  for provider in HybridCompute GuestConfiguration HybridConnectivity Compute; do
    state=$(az provider show --namespace "Microsoft.$provider" --query registrationState -o tsv)
    [[ "$state" == Registered ]] && ok "Microsoft.$provider is registered" \
      || bad "Microsoft.$provider is $state. Run az provider register --namespace Microsoft.$provider."
  done

  if [[ -n "$managed" ]]; then
    ok "Terraform already manages resources here. Skipping the leftover checks."
  else
    found=$(gc compute instances list --filter="name=$VM AND zone~/$ZONE\$" --format="value(status)")
    leftover "VM $VM" "$found"
    found=$(gc compute firewall-rules list --filter="name=seir-allow-rdp" --format="value(name)")
    leftover "Firewall rule seir-allow-rdp" "$found"
    found=$(az group show -n "$RG" --query location -o tsv 2>/dev/null) || found=""
    leftover "Resource group $RG" "$found"
    # A leftover device with the same name makes the Gate 3 join fail in a new build.
    if [[ "$importing" != true ]]; then
      [[ "$(graph_count devices "$VM")" == 0 ]] && ok "No Entra device named $VM" \
        || bad "An Entra device named $VM already exists. Delete it only if the server it belonged to is gone."
    fi
  fi
else
  ARC=$(tfvar arc_machine_name)
  USER_UPN=$(tfvar user_upn)
  GROUP=$(tfvar group_name)

  state=$(az resource show -g "$RG" -n "$ARC" --resource-type Microsoft.HybridCompute/machines \
    --query "join(' ', [properties.status, identity.type])" -o tsv 2>/dev/null) || state=""
  case "$state" in
    "Connected SystemAssigned") ok "Arc machine $ARC is Connected and has its own identity" ;;
    "") bad "Arc machine $ARC was not found in $RG. Run connect_arc.ps1 inside the VM." ;;
    "Disconnected SystemAssigned")
      # Importing changes nothing on the server, so it can stay stopped.
      [[ "$importing" == true ]] && ok "Arc machine $ARC exists (offline, which is fine for an import)" \
        || bad "Arc machine $ARC is offline. Start the VM and wait a few minutes." ;;
    *) bad "Arc machine $ARC is not ready ($state). Start the VM and wait a few minutes." ;;
  esac

  domain="${USER_UPN#*@}"
  verified=$(az rest --method get --url "https://graph.microsoft.com/v1.0/domains/$domain" --query isVerified -o tsv 2>/dev/null) || verified=""
  [[ "$verified" == true ]] && ok "$domain is a verified domain" || bad "$domain is not a verified domain in this tenant."

  if [[ -n "$managed" ]]; then
    ok "Terraform already manages resources here. Skipping the leftover checks."
  else
    found=$(az rest --method get --url "https://graph.microsoft.com/v1.0/users?\$filter=userPrincipalName eq '$USER_UPN'&\$select=id" --query 'length(value)' -o tsv)
    if [[ "$(tfvar create_user)" == true ]]; then
      [[ "$found" == 0 ]] && ok "No user named $USER_UPN" || bad "User $USER_UPN already exists. Set create_user = false to use it."
    else
      [[ "$found" == 1 ]] && ok "User $USER_UPN exists" || bad "User $USER_UPN was not found. Set create_user = true to create it."
    fi
    found=$(graph_count groups "$GROUP")
    leftover "Group $GROUP" "${found#0}"
    found=$(az resource list -g "$RG" --resource-type Microsoft.HybridCompute/machines/extensions \
      --query "length([?name=='$ARC/AADLoginForWindows'])" -o tsv 2>/dev/null) || found=""
    leftover "Login extension on $ARC" "${found#0}"
    if [[ "$importing" == true && "$(tfvar gate)" != 7 ]]; then
      bad "Set gate = 7 for the first import, to match the finished lab and leave access revoked."
    fi
  fi
fi

if (( problems > 0 )); then
  echo
  echo "$problems problem(s) found. Fix them before terraform apply."
  exit 1
fi
echo
echo "Ready for terraform apply."
