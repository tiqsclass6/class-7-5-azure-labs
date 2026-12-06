#!/usr/bin/env bash
# Stop billing. Deletes only the lab resources printed before the confirmation.
#
#   cleanup.sh          Billing teardown: instances, volumes, Managed AD, NAT, Elastic IPs.
#                       Keeps the network and the EC2 workload role so a rebuild is quick.
#   cleanup.sh --full   Also removes the lab VPC with its subnets, route tables, internet
#                       gateway and security groups, plus the EC2 workload role and instance
#                       profile, then clears the network keys from the state file.
#
# Neither mode touches Entra groups, IAM Identity Center, the Entra app, SAML, or SCIM.
set -Eeuo pipefail
export AWS_PAGER=""
export MSYS_NO_PATHCONV=1
export MSYS2_ARG_CONV_EXCL='*'
umask 077

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REGION="${AWS_REGION:-us-east-1}"
export AWS_REGION="$REGION" AWS_DEFAULT_REGION="$REGION"
PROJECT="${PROJECT:-balerica}"
STATE="$ROOT/${PROJECT}-network.env"
DOMAIN_NAME="corp.balericabank.com"
LAB_NAMES="BALBANK-APP01,NOT-BALERICA-TEST01"
PROJECT_TAGS="BalericaBank,OtherProject"
LAB_APPLICATIONS="BalericaLegacyBank,ControlResource"

ROLE_NAME="${ROLE_NAME:-BalericaLegacyBankEC2Role}"
PROFILE_NAME="${PROFILE_NAME:-$ROLE_NAME}"
FULL=0

LAB_VPC=""
INSTANCE_IDS=""
VOLUME_IDS=""
DIRECTORY_IDS=""
NAT_IDS=""
# Full mode only, filled by inventory().
SUBNET_IDS=""
RT_IDS=""
IGW_IDS=""
SG_IDS=""
ROLE_PRESENT=""
PROFILE_PRESENT=""

log() { printf '\n==> %s\n' "$*"; }
die() { echo "STOP: $*" >&2; exit 1; }
trap 'echo "cleanup.sh stopped at line $LINENO. Nothing further was deleted. Re-run to resume, or inspect AWS." >&2' ERR

get_state() {
  [[ -f "$STATE" ]] || return 0
  grep -E "^$1=" "$STATE" | tail -1 | cut -d= -f2- || true
}
drop_state() {
  [[ -f "$STATE" ]] || return 0
  local tmp="$STATE.tmp"
  grep -v -E "^$1=" "$STATE" > "$tmp" || true
  mv "$tmp" "$STATE"
}
words() { tr '\t\n' '  ' | tr -s ' ' '\n' | { grep -v -x -E 'None|' || true; } | sort -u | tr '\n' ' ' | sed 's/ $//'; }

preflight() {
  log "Preflight"
  command -v aws >/dev/null || die "AWS CLI required"
  command -v az >/dev/null || die "Azure CLI required"
  : "${EXPECTED_ACCOUNT_ID:?Set EXPECTED_ACCOUNT_ID to the 12-digit lab account}"
  : "${EXPECTED_TENANT_ID:?Set EXPECTED_TENANT_ID to the Entra tenant ID}"
  local acct tenant
  acct=$(aws sts get-caller-identity --query Account --output text 2>/dev/null) \
    || die "AWS credentials not valid. Run: aws sso login --profile <your profile>"
  [[ "$acct" == "$EXPECTED_ACCOUNT_ID" ]] || die "AWS account $acct does not match EXPECTED_ACCOUNT_ID"
  tenant=$(az account show --query tenantId -o tsv 2>/dev/null) || die "Azure CLI not logged in. Run: az login"
  [[ "$tenant" == "$EXPECTED_TENANT_ID" ]] || die "Entra tenant $tenant does not match EXPECTED_TENANT_ID"
  echo "Account $acct, tenant $tenant, region $REGION"
}

directory_stage() {
  local out
  if out=$(aws ds describe-directories --directory-ids "$1" \
           --query 'DirectoryDescriptions[0].Stage' --output text 2>&1); then
    # A finished delete leaves the query empty. --output text prints the sentinel None.
    if [[ -z "$out" || "$out" == None ]]; then
      echo gone
    else
      printf '%s\n' "$out"
    fi
  elif [[ "$out" == *EntityDoesNotExist* ]]; then
    echo gone
  else
    echo unknown
  fi
}

find_lab_vpc() {
  local recorded found rec_name
  recorded=$(get_state VPC_ID)
  found=$(aws ec2 describe-vpcs --filters "Name=tag:Name,Values=$PROJECT-vpc" \
          --query 'Vpcs[].VpcId' --output text | words)
  [[ "$found" != *" "* ]] || die "More than one $PROJECT-vpc found ($found). Remove the duplicate, then re-run."
  if [[ -z "$recorded" ]]; then
    printf '%s\n' "$found"
    return
  fi
  if rec_name=$(aws ec2 describe-vpcs --vpc-ids "$recorded" \
                --query 'Vpcs[0].Tags[?Key==`Name`].Value | [0]' --output text 2>/dev/null); then
    [[ "$rec_name" == None ]] && rec_name=""
  else
    rec_name=""
  fi
  if [[ -z "$rec_name" ]]; then
    echo "Recorded VPC $recorded is not a live $PROJECT-vpc. Using the VPC named $PROJECT-vpc." >&2
    printf '%s\n' "$found"
    return
  fi
  if [[ "$rec_name" != "$PROJECT-vpc" || ( -n "$found" && "$recorded" != "$found" ) ]]; then
    die "State records VPC_ID=$recorded (Name=$rec_name), but the lab VPC is ${found:-not found}. Fix $STATE before cleanup."
  fi
  printf '%s\n' "$recorded"
}

find_lab_instances() {
  [[ -n "$LAB_VPC" ]] || return 0
  aws ec2 describe-instances \
    --filters "Name=vpc-id,Values=$LAB_VPC" "Name=tag:Name,Values=$LAB_NAMES" \
              "Name=instance-state-name,Values=pending,running,stopping,stopped" \
    --query 'Reservations[].Instances[].InstanceId' --output text | words
}

find_lab_nats() {
  [[ -n "$LAB_VPC" ]] || return 0
  aws ec2 describe-nat-gateways --filter "Name=vpc-id,Values=$LAB_VPC" "Name=state,Values=pending,available" \
    --query 'NatGateways[].NatGatewayId' --output text | words
}

find_lab_directories() {
  local recorded st found
  found=$(aws ds describe-directories \
          --query "DirectoryDescriptions[?Name=='$DOMAIN_NAME' && Stage!='Deleted'].DirectoryId" --output text)
  recorded=$(get_state DIRECTORY_ID)
  if [[ -n "$recorded" ]]; then
    st=$(directory_stage "$recorded")
    [[ "$st" == gone || "$st" == Deleted ]] || found="$found $recorded"
  fi
  printf '%s\n' "$found" | words
}

inventory() {
  log "What this run will remove"
  LAB_VPC=$(find_lab_vpc)
  echo "Lab VPC: ${LAB_VPC:-none found (no instances or NAT gateways will be targeted)}"

  INSTANCE_IDS=$(find_lab_instances)
  echo "Instances (lab names, inside the lab VPC):"
  if [[ -n "$INSTANCE_IDS" ]]; then
    # shellcheck disable=SC2086
    aws ec2 describe-instances --instance-ids $INSTANCE_IDS \
      --query 'Reservations[].Instances[].[InstanceId,Tags[?Key==`Name`]|[0].Value,State.Name]' --output text | sed 's/^/  /'
  else
    echo "  none"
  fi

  local attached detached=""
  attached=""
  if [[ -n "$INSTANCE_IDS" ]]; then
    attached=$(aws ec2 describe-volumes --filters "Name=attachment.instance-id,Values=${INSTANCE_IDS// /,}" \
               --query 'Volumes[].VolumeId' --output text)
  fi
  detached=$(aws ec2 describe-volumes \
             --filters "Name=status,Values=available" "Name=tag:Name,Values=$LAB_NAMES" \
                       "Name=tag:Project,Values=$PROJECT_TAGS" "Name=tag:Application,Values=$LAB_APPLICATIONS" \
             --query 'Volumes[].VolumeId' --output text)
  VOLUME_IDS=$(printf '%s %s\n' "$attached" "$detached" | words)
  echo "EBS volumes (deleted only if left 'available' after termination): ${VOLUME_IDS:-none}"

  DIRECTORY_IDS=$(find_lab_directories)
  echo "Managed AD ($DOMAIN_NAME): ${DIRECTORY_IDS:-none}"
  NAT_IDS=$(find_lab_nats)
  echo "NAT gateways:     ${NAT_IDS:-none}"

  local phrase="DELETE BILLING"
  if (( FULL )); then
    inventory_full
    phrase="DELETE LAB"
    echo "What stays: Entra groups, Identity Center, Entra app, SAML, SCIM."
  else
    echo "What stays: VPC, subnets, route tables, IGW, security group, IAM role/profile, Entra groups, Identity Center, Entra app, SAML, SCIM."
    echo "(Run with --full, or 'make teardown', to remove the network and IAM role too.)"
  fi
  echo
  read -r -p "Type $phrase to proceed in account $EXPECTED_ACCOUNT_ID: " confirmation
  [[ "$confirmation" == "$phrase" ]] || die "Cancelled. Nothing was deleted."
}

# ---------------------------------------------------------------- full teardown (--full)
inventory_full() {
  local all main others endpoints
  if [[ -n "$LAB_VPC" ]]; then
    # Anything else running in the lab VPC would block the VPC delete. Stop now, before any deletion.
    others=$(aws ec2 describe-instances \
             --filters "Name=vpc-id,Values=$LAB_VPC" "Name=instance-state-name,Values=pending,running,stopping,stopped" \
             --query 'Reservations[].Instances[].InstanceId' --output text | words)
    others=$(comm -23 <(tr ' ' '\n' <<< "$others" | sed '/^$/d' | sort) \
                      <(tr ' ' '\n' <<< "$INSTANCE_IDS" | sed '/^$/d' | sort) | tr '\n' ' ' | sed 's/ $//')
    [[ -z "$others" ]] || die "The lab VPC $LAB_VPC also holds non-lab instances ($others). Full teardown stopped; nothing was deleted."
    endpoints=$(aws ec2 describe-vpc-endpoints --filters "Name=vpc-id,Values=$LAB_VPC" \
                --query "VpcEndpoints[?State!='deleted'].VpcEndpointId" --output text | words)
    [[ -z "$endpoints" ]] || die "The lab VPC $LAB_VPC has VPC endpoints ($endpoints) this script did not create. Full teardown stopped; nothing was deleted."

    SUBNET_IDS=$(aws ec2 describe-subnets --filters "Name=vpc-id,Values=$LAB_VPC" \
                 --query 'Subnets[].SubnetId' --output text | words)
    all=$(aws ec2 describe-route-tables --filters "Name=vpc-id,Values=$LAB_VPC" \
          --query 'RouteTables[].RouteTableId' --output text | words)
    main=$(aws ec2 describe-route-tables --filters "Name=vpc-id,Values=$LAB_VPC" "Name=association.main,Values=true" \
           --query 'RouteTables[].RouteTableId' --output text | words)
    RT_IDS=$(comm -23 <(tr ' ' '\n' <<< "$all" | sed '/^$/d' | sort) \
                      <(tr ' ' '\n' <<< "$main" | sed '/^$/d' | sort) | tr '\n' ' ' | sed 's/ $//')
    IGW_IDS=$(aws ec2 describe-internet-gateways --filters "Name=attachment.vpc-id,Values=$LAB_VPC" \
              --query 'InternetGateways[].InternetGatewayId' --output text | words)
    SG_IDS=$(aws ec2 describe-security-groups --filters "Name=vpc-id,Values=$LAB_VPC" \
             --query "SecurityGroups[?GroupName!='default'].GroupId" --output text | words)
  fi
  echo "Subnets:          ${SUBNET_IDS:-none}"
  echo "Route tables:     ${RT_IDS:-none} (the main route table goes with the VPC)"
  echo "Internet gateway: ${IGW_IDS:-none}"
  echo "Security groups:  ${SG_IDS:-none} (the default group goes with the VPC)"
  echo "VPC:              ${LAB_VPC:-none}"
  aws iam get-role --role-name "$ROLE_NAME" >/dev/null 2>&1 && ROLE_PRESENT=1
  aws iam get-instance-profile --instance-profile-name "$PROFILE_NAME" >/dev/null 2>&1 && PROFILE_PRESENT=1
  echo "IAM role:         $([[ -n "$ROLE_PRESENT" ]] && echo "$ROLE_NAME" || echo none)"
  echo "Instance profile: $([[ -n "$PROFILE_PRESENT" ]] && echo "$PROFILE_NAME" || echo none)"
}

# Run an aws command. "Already gone" errors count as success. A DependencyViolation is retried
# for up to 10 minutes, because ENIs from the NAT and the directory take time to release.
aws_delete() {
  local out i
  for i in $(seq 1 20); do
    if out=$(aws "$@" 2>&1); then return 0; fi
    case "$out" in
      *NotFound*|*NoSuchEntity*|*Gateway.NotAttached*) return 0 ;;
      *DependencyViolation*) echo "  waiting for dependencies to release ($i of 20): ${out##*: }" >&2; sleep 30 ;;
      *) echo "$out" >&2; return 1 ;;
    esac
  done
  echo "$out" >&2
  return 1
}

wait_for_vpc_enis() {
  local i left
  for i in $(seq 1 20); do
    left=$(aws ec2 describe-network-interfaces --filters "Name=vpc-id,Values=$LAB_VPC" \
           --query 'NetworkInterfaces[].[NetworkInterfaceId,Status,Description]' --output text)
    [[ -z "$left" ]] && return 0
    echo "  network interfaces still in $LAB_VPC ($i of 20):"
    printf '%s\n' "$left" | sed 's/^/    /'
    sleep 30
  done
  die "Network interfaces remain in $LAB_VPC after 10 minutes. Inspect them; this script does not delete interfaces it did not create."
}

delete_network() {
  log "Delete the lab network"
  local id
  if [[ -z "$LAB_VPC" ]]; then
    echo "No lab VPC found."
    return
  fi
  wait_for_vpc_enis
  for id in $SG_IDS; do
    aws_delete ec2 delete-security-group --group-id "$id"; echo "Deleted security group $id"
  done
  for id in $SUBNET_IDS; do
    aws_delete ec2 delete-subnet --subnet-id "$id"; echo "Deleted subnet $id"
  done
  for id in $RT_IDS; do
    aws_delete ec2 delete-route-table --route-table-id "$id"; echo "Deleted route table $id"
  done
  for id in $IGW_IDS; do
    aws_delete ec2 detach-internet-gateway --internet-gateway-id "$id" --vpc-id "$LAB_VPC"
    aws_delete ec2 delete-internet-gateway --internet-gateway-id "$id"; echo "Deleted internet gateway $id"
  done
  aws_delete ec2 delete-vpc --vpc-id "$LAB_VPC"
  echo "Deleted VPC $LAB_VPC"
}

delete_iam() {
  log "Delete the EC2 workload role and instance profile"
  local r arn name
  if [[ -n "$PROFILE_PRESENT" ]]; then
    for r in $(aws iam get-instance-profile --instance-profile-name "$PROFILE_NAME" \
               --query 'InstanceProfile.Roles[].RoleName' --output text | words); do
      aws_delete iam remove-role-from-instance-profile --instance-profile-name "$PROFILE_NAME" --role-name "$r"
    done
    aws_delete iam delete-instance-profile --instance-profile-name "$PROFILE_NAME"
    echo "Deleted instance profile $PROFILE_NAME"
  fi
  if [[ -n "$ROLE_PRESENT" ]]; then
    for arn in $(aws iam list-attached-role-policies --role-name "$ROLE_NAME" \
                 --query 'AttachedPolicies[].PolicyArn' --output text | words); do
      aws_delete iam detach-role-policy --role-name "$ROLE_NAME" --policy-arn "$arn"
    done
    for name in $(aws iam list-role-policies --role-name "$ROLE_NAME" \
                  --query 'PolicyNames[]' --output text | words); do
      aws_delete iam delete-role-policy --role-name "$ROLE_NAME" --policy-name "$name"
    done
    aws_delete iam delete-role --role-name "$ROLE_NAME"
    echo "Deleted role $ROLE_NAME"
  fi
}

# Keep only the region and CIDR, so deploy.sh rebuilds the network instead of reusing deleted IDs.
clear_network_state() {
  [[ -f "$STATE" ]] || return 0
  local tmp="$STATE.tmp"
  grep -E '^(AWS_REGION|VPC_CIDR)=' "$STATE" > "$tmp" || true
  mv "$tmp" "$STATE"
  echo "Cleared network IDs from $STATE (kept AWS_REGION and VPC_CIDR)."
}

verify_full() {
  log "Verify the network and IAM role are gone"
  local left=0 out
  out=$(aws ec2 describe-vpcs --filters "Name=tag:Name,Values=$PROJECT-vpc" --query 'Vpcs[].VpcId' --output text | words)
  if [[ -n "$out" ]]; then echo "VPC still present: $out"; left=1; fi
  if aws iam get-role --role-name "$ROLE_NAME" >/dev/null 2>&1; then echo "Role still present: $ROLE_NAME"; left=1; fi
  if aws iam get-instance-profile --instance-profile-name "$PROFILE_NAME" >/dev/null 2>&1; then
    echo "Instance profile still present: $PROFILE_NAME"; left=1
  fi
  (( left == 0 )) || die "Lab resources remain; inspect the lines above."
  echo "The lab network and EC2 workload role are gone."
}

terminate_instances() {
  log "Terminate Balerica instances"
  if [[ -z "$INSTANCE_IDS" ]]; then
    echo "No instances to terminate."
    return
  fi
  # shellcheck disable=SC2086
  aws ec2 terminate-instances --instance-ids $INSTANCE_IDS >/dev/null
  # shellcheck disable=SC2086
  aws ec2 wait instance-terminated --instance-ids $INSTANCE_IDS
  echo "Terminated: $INSTANCE_IDS"
}

delete_volumes() {
  log "Delete lab EBS volumes left after termination"
  local vol st
  for vol in $VOLUME_IDS; do
    st=$(aws ec2 describe-volumes --volume-ids "$vol" --query 'Volumes[0].State' --output text 2>/dev/null || echo gone)
    case "$st" in
      available) aws ec2 delete-volume --volume-id "$vol"; echo "Deleted $vol" ;;
      gone|deleting|deleted) echo "$vol already removed (deleted with its instance)." ;;
      *) echo "$vol is $st; not deleted." ;;
    esac
  done
}

delete_directory() {
  log "Delete Managed AD directory"
  local dir stage i out
  if [[ -z "$DIRECTORY_IDS" ]]; then
    echo "No directory found."
    drop_state DIRECTORY_ID
    return
  fi
  for dir in $DIRECTORY_IDS; do
    stage=$(directory_stage "$dir")
    case "$stage" in
      gone|Deleted|Deleting) ;;
      *)
        if ! out=$(aws ds delete-directory --directory-id "$dir" 2>&1); then
          [[ "$out" == *EntityDoesNotExist* ]] || die "Could not delete directory $dir: $out"
        fi
        ;;
    esac
  done
  for dir in $DIRECTORY_IDS; do
    for i in $(seq 1 60); do
      stage=$(directory_stage "$dir")
      case "$stage" in
        gone|Deleted) break ;;
      esac
      echo "  $dir: $stage (check $i of 60)"
      sleep 60
    done
    case "$stage" in
      gone|Deleted) echo "Directory $dir deleted." ;;
      *) die "Directory $dir still $stage after 60 minutes" ;;
    esac
  done
  drop_state DIRECTORY_ID
}

delete_nat() {
  log "Delete NAT gateways and unassociated Elastic IPs"
  local nat alloc="" assoc a
  if [[ -z "$NAT_IDS" ]]; then
    echo "No live NAT gateway found."
    drop_state NAT_ID
    return
  fi
  for nat in $NAT_IDS; do
    alloc="$alloc $(aws ec2 describe-nat-gateways --nat-gateway-ids "$nat" \
                    --query 'NatGateways[0].NatGatewayAddresses[].AllocationId' --output text)"
    aws ec2 delete-nat-gateway --nat-gateway-id "$nat" >/dev/null
  done
  # shellcheck disable=SC2086
  aws ec2 wait nat-gateway-deleted --nat-gateway-ids $NAT_IDS
  drop_state NAT_ID
  echo "NAT deleted: $NAT_IDS"
  for a in $(printf '%s\n' "$alloc" | words); do
    assoc=$(aws ec2 describe-addresses --allocation-ids "$a" \
            --query 'Addresses[0].AssociationId' --output text 2>/dev/null || echo gone)
    case "$assoc" in
      gone)
        echo "Elastic IP $a is already gone."
        ;;
      None)
        if out=$(aws ec2 release-address --allocation-id "$a" 2>&1); then
          echo "Released Elastic IP $a."
        elif [[ "$out" == *NotFound* ]]; then
          echo "Elastic IP $a is already gone."
        else
          die "Could not release Elastic IP $a: $out"
        fi
        ;;
      *)
        echo "Elastic IP $a is ${assoc}; not released."
        ;;
    esac
  done
}

remove_blackhole_routes() {
  log "Remove default routes left pointing at the deleted NAT"
  local tier rt st
  for tier in PRIVATE1 PRIVATE2; do
    rt=$(get_state "${tier}_RT_ID")
    [[ -n "$rt" ]] || continue
    st=$(aws ec2 describe-route-tables --route-table-ids "$rt" \
         --query "RouteTables[0].Routes[?DestinationCidrBlock=='0.0.0.0/0'] | [0].State" --output text)
    if [[ "$st" == blackhole ]]; then
      aws ec2 delete-route --route-table-id "$rt" --destination-cidr-block 0.0.0.0/0
      echo "Removed blackhole default route from $rt."
    else
      echo "$rt: default route state '${st}'; nothing to remove."
    fi
  done
}

verify() {
  log "Verify no billing resources from this lab remain"
  local left=0 out vol st
  out=$(find_lab_instances)
  if [[ -n "$out" ]]; then echo "Instances still present: $out"; left=1; fi
  for vol in $VOLUME_IDS; do
    st=$(aws ec2 describe-volumes --volume-ids "$vol" --query 'Volumes[0].State' --output text 2>/dev/null || echo gone)
    if [[ "$st" != gone && "$st" != deleted ]]; then echo "Volume still present: $vol ($st)"; left=1; fi
  done
  if [[ -n "$LAB_VPC" ]]; then
    out=$(aws ec2 describe-nat-gateways --filter "Name=vpc-id,Values=$LAB_VPC" "Name=state,Values=pending,available,deleting" \
          --query 'NatGateways[].NatGatewayId' --output text | words)
    if [[ -n "$out" ]]; then echo "NAT gateways still present in $LAB_VPC: $out"; left=1; fi
  fi
  out=$(find_lab_directories)
  if [[ -n "$out" ]]; then echo "Directory still present: $out"; left=1; fi
  out=$(aws ec2 describe-addresses --query 'Addresses[?AssociationId==null].PublicIp' --output text | words)
  if [[ -n "$out" ]]; then echo "Unassociated Elastic IPs in the account (not released automatically; check whether they are yours): $out"; fi
  if (( left == 0 )); then
    echo "No billing resources from this lab remain."
  else
    die "Billing resources remain; inspect the lines above."
  fi
}

main() {
  case "${1:-}" in
    --full) FULL=1 ;;
    "") ;;
    *) die "Unknown option '$1'. Use --full to also remove the network and the EC2 workload role." ;;
  esac
  preflight
  inventory
  terminate_instances
  delete_volumes
  delete_directory
  delete_nat
  remove_blackhole_routes
  verify
  if (( FULL )); then
    delete_network
    delete_iam
    clear_network_state
    verify_full
    log "Kept (connections)"
    echo "Entra groups, Identity Center, Entra app, SAML, SCIM. Run deploy.sh to rebuild."
  else
    log "Kept (connections)"
    echo "VPC, subnets, route tables, IGW, security group, IAM role/profile, Entra groups, Identity Center, Entra app, SAML, SCIM."
  fi
}

main "$@"
