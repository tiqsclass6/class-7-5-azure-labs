#!/usr/bin/env bash
# Run after terraform apply. Sets the directory Admin password to the value in Secrets Manager,
# then confirms the domain join. Safe to run again.
set -Eeuo pipefail
export AWS_PAGER="" MSYS_NO_PATHCONV=1 MSYS2_ARG_CONV_EXCL='*'
umask 077

TF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIRECTORY_SECRET_ID="${DIRECTORY_SECRET_ID:-balerica/directory-admin-password}"

die() { echo "STOP: $*" >&2; exit 1; }
native_path() { cygpath -m "$1" 2>/dev/null || printf '%s\n' "$1"; }

for tool in terraform aws python; do
  command -v "$tool" >/dev/null || die "$tool is not installed or not on PATH"
done
: "${EXPECTED_ACCOUNT_ID:?Set EXPECTED_ACCOUNT_ID to the 12-digit lab account}"
acct=$(aws sts get-caller-identity --query Account --output text 2>/dev/null | tr -d '\r') || die "AWS credentials are not valid."
[[ "$acct" == "$EXPECTED_ACCOUNT_ID" ]] || die "The AWS login is for a different account than EXPECTED_ACCOUNT_ID."

dir=$(terraform -chdir="$TF_DIR" output -raw directory_id 2>/dev/null | tr -d '\r') || die "No directory_id output. Run terraform apply first."
region=$(terraform -chdir="$TF_DIR" output -raw region | tr -d '\r')
[[ "$dir" == d-* ]] || die "No directory_id output. Run terraform apply first."
export AWS_DEFAULT_REGION="$region"

# The password stays in a private temp file outside the repo, never on the command line.
tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT
trap 'exit 130' INT TERM
pw=$(aws secretsmanager get-secret-value --secret-id "$DIRECTORY_SECRET_ID" --query SecretString --output text 2>/dev/null) \
  || die "Could not read secret $DIRECTORY_SECRET_ID."
PW="${pw%$'\r'}" DIR="$dir" python -c '
import json, os
print(json.dumps({"DirectoryId": os.environ["DIR"], "UserName": "Admin", "NewPassword": os.environ["PW"]}))' > "$tmp"
unset pw
aws ds reset-user-password --cli-input-json "file://$(native_path "$tmp")" >/dev/null || die "Could not set the directory Admin password."
echo "Directory $dir: Admin password now matches $DIRECTORY_SECRET_ID."

joined=$(aws ssm list-associations --association-filter-list "key=AssociationName,value=balerica-domain-join" \
         --query 'Associations[0].Overview.Status' --output text | tr -d '\r')
echo "Domain join association: $joined"
[[ "$joined" == Success ]] || die "The domain join has not succeeded. See Troubleshooting in terraform/README.md."

cat <<'EOF'

Infrastructure is ready. Next:
  1. Finish the manual identity steps if this is a new account (terraform/README.md, step 4).
  2. From the repo root:
       aws sso login --profile balerica-operator
       make check USER_UPN=<test-user-upn> OPERATOR_PROFILE=balerica-operator
EOF
