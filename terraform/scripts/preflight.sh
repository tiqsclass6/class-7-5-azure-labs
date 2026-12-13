#!/usr/bin/env bash
# Read-only checks before terraform apply. Creates and changes nothing.
set -Eeuo pipefail
export AWS_PAGER="" MSYS_NO_PATHCONV=1 MSYS2_ARG_CONV_EXCL='*'

TF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REGION="${AWS_REGION:-us-east-1}"
export AWS_DEFAULT_REGION="$REGION"
PROJECT="${PROJECT:-balerica}"
DOMAIN_NAME="${DOMAIN_NAME:-corp.balericabank.com}"
ROLE_NAME="${ROLE_NAME:-BalericaLegacyBankEC2Role}"
DIRECTORY_SECRET_ID="${DIRECTORY_SECRET_ID:-balerica/directory-admin-password}"
STATE="$TF_DIR/../${PROJECT}-network.env"

problems=0
ok()  { echo "OK    $*"; }
bad() { echo "STOP  $*"; problems=$((problems + 1)); }
die() { echo "STOP  $*" >&2; exit 1; }

for tool in terraform aws python; do
  command -v "$tool" >/dev/null || die "$tool is not installed or not on PATH"
done
: "${EXPECTED_ACCOUNT_ID:?Set EXPECTED_ACCOUNT_ID to the 12-digit lab account}"

acct=$(aws sts get-caller-identity --query Account --output text 2>/dev/null | tr -d '\r') \
  || die "AWS credentials are not valid. Sign in, then run this again."
[[ "$acct" == "$EXPECTED_ACCOUNT_ID" ]] || die "The AWS login is for a different account than EXPECTED_ACCOUNT_ID."
ok "AWS login is for the expected account"

if aws secretsmanager describe-secret --secret-id "$DIRECTORY_SECRET_ID" >/dev/null 2>&1; then
  ok "Secret $DIRECTORY_SECRET_ID exists"
else
  bad "Secret $DIRECTORY_SECRET_ID was not found. Create it first (RUNBOOK section 1)."
fi

# make deploy and Terraform use the same names. Only one of them can own the lab at a time.
managed=$(terraform -chdir="$TF_DIR" state list 2>/dev/null || true)
if [[ -n "$managed" ]]; then
  ok "Terraform already manages resources here. Skipping the leftover checks."
else
  if [[ -f "$STATE" ]] && grep -q '^VPC_ID=' "$STATE"; then
    bad "$(basename "$STATE") still records a network built by make deploy. Run make teardown first."
  else
    ok "No network recorded by make deploy"
  fi
  vpc=$(aws ec2 describe-vpcs --filters "Name=tag:Name,Values=$PROJECT-vpc" --query 'Vpcs[].VpcId' --output text | tr -d '\r')
  [[ -z "$vpc" || "$vpc" == None ]] && ok "No VPC named $PROJECT-vpc" || bad "VPC $PROJECT-vpc already exists ($vpc)."
  dir=$(aws ds describe-directories --query "DirectoryDescriptions[?Name=='$DOMAIN_NAME'].[DirectoryId,Stage]" --output text | tr -d '\r')
  [[ -z "$dir" || "$dir" == None ]] && ok "No $DOMAIN_NAME directory" || bad "Directory $DOMAIN_NAME already exists ($dir)."
  role=$(aws iam list-roles --query "Roles[?RoleName=='$ROLE_NAME'].RoleName" --output text | tr -d '\r')
  [[ -z "$role" || "$role" == None ]] && ok "No role named $ROLE_NAME" || bad "Role $ROLE_NAME already exists."
fi

if (( problems > 0 )); then
  echo
  echo "$problems problem(s) found. Fix them before terraform apply."
  exit 1
fi
echo
echo "Ready for terraform apply."
