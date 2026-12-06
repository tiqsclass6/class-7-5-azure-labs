#!/usr/bin/env bash
# EC2 workload role and instance profile. Re-running fills gaps and does not touch instances.
set -Eeuo pipefail
export AWS_PAGER=""
export MSYS_NO_PATHCONV=1
export MSYS2_ARG_CONV_EXCL='*'
ROLE_NAME="${ROLE_NAME:-BalericaLegacyBankEC2Role}"
PROFILE_NAME="${PROFILE_NAME:-$ROLE_NAME}"
POLICIES=(
  "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
  "arn:aws:iam::aws:policy/AmazonSSMDirectoryServiceAccess"
)
TRUST='{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"Service":"ec2.amazonaws.com"},"Action":"sts:AssumeRole"}]}'

die() { echo "STOP: $*" >&2; exit 1; }
trap 'echo "IAM setup stopped at line $LINENO. Re-run to resume; existing resources are skipped." >&2' ERR

# --output text separates multiple values with tabs, not spaces.
has_word() {
  local haystack
  haystack=$(printf '%s' "$1" | tr '\t' ' ')
  [[ " $haystack " == *" $2 "* ]]
}

ensure_role() {
  if aws iam get-role --role-name "$ROLE_NAME" >/dev/null 2>&1; then
    echo "Role $ROLE_NAME exists."
  else
    aws iam create-role --role-name "$ROLE_NAME" \
      --assume-role-policy-document "$TRUST" \
      --query 'Role.Arn' --output text
  fi
}

ensure_policies() {
  local attached arn
  attached=$(aws iam list-attached-role-policies --role-name "$ROLE_NAME" \
             --query 'AttachedPolicies[].PolicyArn' --output text)
  for arn in "${POLICIES[@]}"; do
    if has_word "$attached" "$arn"; then
      echo "Already attached: ${arn##*/}"
    else
      aws iam attach-role-policy --role-name "$ROLE_NAME" --policy-arn "$arn"
      echo "Attached: ${arn##*/}"
    fi
  done
}

ensure_profile() {
  if ! aws iam get-instance-profile --instance-profile-name "$PROFILE_NAME" >/dev/null 2>&1; then
    aws iam create-instance-profile --instance-profile-name "$PROFILE_NAME" >/dev/null
    echo "Created instance profile $PROFILE_NAME."
  fi
  local roles
  roles=$(aws iam get-instance-profile --instance-profile-name "$PROFILE_NAME" \
          --query 'InstanceProfile.Roles[].RoleName' --output text)
  if has_word "$roles" "$ROLE_NAME"; then
    echo "Role already in instance profile."
  else
    aws iam add-role-to-instance-profile --instance-profile-name "$PROFILE_NAME" --role-name "$ROLE_NAME"
    echo "Added $ROLE_NAME to instance profile $PROFILE_NAME."
  fi
}

verify() {
  local attached roles arn i missing
  for i in $(seq 1 15); do
    attached=$(aws iam list-attached-role-policies --role-name "$ROLE_NAME" \
               --query 'AttachedPolicies[].PolicyArn' --output text)
    roles=$(aws iam get-instance-profile --instance-profile-name "$PROFILE_NAME" \
            --query 'InstanceProfile.Roles[].RoleName' --output text)
    missing=0
    for arn in "${POLICIES[@]}"; do
      has_word "$attached" "$arn" || missing=1
    done
    has_word "$roles" "$ROLE_NAME" || missing=1
    if (( missing == 0 )); then
      echo "Verified: $ROLE_NAME has both SSM policies and is in instance profile $PROFILE_NAME."
      return 0
    fi
    echo "IAM has not caught up yet ($i of 15)."
    sleep 2
  done
  die "VERIFY FAILED: expected both SSM policies on $ROLE_NAME and the role in $PROFILE_NAME. Attached: ${attached:-none}. Profile roles: ${roles:-none}."
}

main() {
  command -v aws >/dev/null || die "AWS CLI required"
  echo "Caller identity: $(aws sts get-caller-identity --query Arn --output text)"
  ensure_role
  ensure_policies
  ensure_profile
  verify
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  main "$@"
fi
