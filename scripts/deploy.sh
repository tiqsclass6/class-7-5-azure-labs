#!/usr/bin/env bash
# Build or resume the lab. Identity Center, SAML, SCIM, and membership stay manual.
set -Eeuo pipefail
export AWS_PAGER=""

# Git Bash rewrites file:// and arguments that start with / before Windows aws.exe sees them.
export MSYS_NO_PATHCONV=1
export MSYS2_ARG_CONV_EXCL='*'
umask 077

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REGION="${AWS_REGION:-us-east-1}"
export AWS_REGION="$REGION" AWS_DEFAULT_REGION="$REGION"
PROJECT="${PROJECT:-balerica}"
NETWORK_PREFIX="${NETWORK_PREFIX:-10.20}"
STATE="$ROOT/${PROJECT}-network.env"
DOMAIN_NAME="corp.balericabank.com"
DOMAIN_SHORT="BALBANK"
DIRECTORY_SECRET_ID="${DIRECTORY_SECRET_ID:-balerica/directory-admin-password}"
ROLE_NAME="${ROLE_NAME:-BalericaLegacyBankEC2Role}"
TAG_PROJECT="BalericaBank"
TAG_ENVIRONMENT="SEIR"
TAG_APPLICATION="BalericaLegacyBank"
ALLOWED_CIDR="${ALLOWED_CIDR:-}"

# GROUPS is reserved in bash and holds numeric group IDs.
ENTRA_GROUPS=(AWS_Balerica_ReadOnly AWS_Balerica_Operators AWS_Balerica_Admins)

log() { printf '\n==> %s\n' "$*"; }
die() { echo "STOP: $*" >&2; exit 1; }
trap 'echo "deploy.sh stopped at line $LINENO. Re-run to resume; existing resources are skipped. Inspect $STATE and AWS first." >&2' ERR

get_state() {
  [[ -f "$STATE" ]] || return 0
  grep -E "^$1=" "$STATE" | tail -1 | cut -d= -f2- || true
}
set_state() {
  touch "$STATE"
  local tmp="$STATE.tmp"
  grep -v -E "^$1=" "$STATE" > "$tmp" || true
  printf '%s=%s\n' "$1" "$2" >> "$tmp"
  mv "$tmp" "$STATE"
}
drop_state() {
  [[ -f "$STATE" ]] || return 0
  local tmp="$STATE.tmp"
  grep -v -E "^$1=" "$STATE" > "$tmp" || true
  mv "$tmp" "$STATE"
}

preflight() {
  log "Preflight"
  command -v aws >/dev/null || die "AWS CLI required"
  command -v az >/dev/null || die "Azure CLI required for the Entra groups"
  command -v python >/dev/null || die "python required to build the directory request"
  : "${EXPECTED_ACCOUNT_ID:?Set EXPECTED_ACCOUNT_ID to the 12-digit lab account}"
  : "${EXPECTED_TENANT_ID:?Set EXPECTED_TENANT_ID to the Entra tenant ID}"
  if [[ -n "$ALLOWED_CIDR" ]]; then
    [[ "$ALLOWED_CIDR" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}/([0-9]|[12][0-9]|3[0-2])$ ]] || die "ALLOWED_CIDR is not a valid IPv4 CIDR: $ALLOWED_CIDR"
    [[ "$ALLOWED_CIDR" != 0.0.0.0/0 ]] || die "Refusing ALLOWED_CIDR=0.0.0.0/0; choose a specific range."
  fi
  local acct tenant
  acct=$(aws sts get-caller-identity --query Account --output text 2>/dev/null) \
    || die "AWS credentials not valid. Run: aws sso login --profile <your profile>"
  [[ "$acct" == "$EXPECTED_ACCOUNT_ID" ]] || die "AWS account $acct does not match EXPECTED_ACCOUNT_ID"
  tenant=$(az account show --query tenantId -o tsv 2>/dev/null) || die "Azure CLI not logged in. Run: az login"
  [[ "$tenant" == "$EXPECTED_TENANT_ID" ]] || die "Entra tenant $tenant does not match EXPECTED_TENANT_ID"
  echo "Account $acct, tenant $tenant, region $REGION"
}

# Recorded ID, else the Name tag, else create. A recorded ID AWS no longer has stops the run.
resolve() {
  local key=$1 label=$2 lookup=$3 create=$4; shift 4
  local recorded found id
  recorded=$(get_state "$key")
  found=$("$lookup" "$@")
  [[ "$found" == None ]] && found=""
  [[ "$found" != *[[:space:]]* ]] || die "More than one $label found ($found). Remove the duplicate, then re-run."
  if [[ -n "$recorded" ]]; then
    [[ "$found" == "$recorded" ]] || die "$STATE records $key=$recorded, but AWS has '${found:-nothing}' for $label. If the network was torn down, clear the network keys (RUNBOOK 9.3); otherwise fix the state file."
    id=$recorded
  elif [[ -n "$found" ]]; then
    echo "Found existing $label $found; recording it." >&2
    id=$found
  else
    id=$("$create" "$@")
    echo "Created $label $id." >&2
  fi
  set_state "$key" "$id"
  printf '%s\n' "$id"
}

find_vpc()    { aws ec2 describe-vpcs --filters "Name=tag:Name,Values=$PROJECT-vpc" --query 'Vpcs[].VpcId' --output text; }
create_vpc()  { aws ec2 create-vpc --cidr-block "$NETWORK_PREFIX.0.0/16" \
                  --tag-specifications "ResourceType=vpc,Tags=[{Key=Name,Value=$PROJECT-vpc}]" \
                  --query Vpc.VpcId --output text; }
find_igw()    { aws ec2 describe-internet-gateways --filters "Name=tag:Name,Values=$PROJECT-igw" \
                  --query 'InternetGateways[].InternetGatewayId' --output text; }
create_igw()  { aws ec2 create-internet-gateway \
                  --tag-specifications "ResourceType=internet-gateway,Tags=[{Key=Name,Value=$PROJECT-igw}]" \
                  --query InternetGateway.InternetGatewayId --output text; }
find_rt()     { aws ec2 describe-route-tables --filters "Name=vpc-id,Values=$1" "Name=tag:Name,Values=$PROJECT-$2-rt" \
                  --query 'RouteTables[].RouteTableId' --output text; }
create_rt()   { aws ec2 create-route-table --vpc-id "$1" \
                  --tag-specifications "ResourceType=route-table,Tags=[{Key=Name,Value=$PROJECT-$2-rt}]" \
                  --query RouteTable.RouteTableId --output text; }
find_subnet() { aws ec2 describe-subnets --filters "Name=vpc-id,Values=$1" "Name=tag:Name,Values=$PROJECT-$2-$3" \
                  --query 'Subnets[].SubnetId' --output text; }
create_subnet() {
  aws ec2 create-subnet --vpc-id "$1" --cidr-block "$4" --availability-zone "$REGION$3" \
    --tag-specifications "ResourceType=subnet,Tags=[{Key=Name,Value=$PROJECT-$2-$3}]" \
    --query Subnet.SubnetId --output text
}
find_sg()     { aws ec2 describe-security-groups --filters "Name=vpc-id,Values=$1" "Name=group-name,Values=$PROJECT-web-sg" \
                  --query 'SecurityGroups[].GroupId' --output text; }
create_sg()   { aws ec2 create-security-group --group-name "$PROJECT-web-sg" \
                  --description "Restricted SSH, HTTP, and mybank access" --vpc-id "$1" \
                  --tag-specifications "ResourceType=security-group,Tags=[{Key=Name,Value=$PROJECT-web-sg}]" \
                  --query GroupId --output text; }

aws_once() {
  local ok_code=$1 out; shift
  out=$(aws "$@" 2>&1) && return 0
  [[ "$out" == *"$ok_code"* ]] && return 0
  echo "$out" >&2
  return 1
}

build_network() {
  local vpc igw rt tier base n zone cidr subnet current assoc sg attached
  for zone in a b c; do
    [[ "$(aws ec2 describe-availability-zones --zone-names "$REGION$zone" \
          --query 'AvailabilityZones[0].State' --output text)" == available ]] \
      || die "AZ $REGION$zone unavailable"
  done
  set_state AWS_REGION "$REGION"
  set_state VPC_CIDR "$NETWORK_PREFIX.0.0/16"

  vpc=$(resolve VPC_ID "VPC $PROJECT-vpc" find_vpc create_vpc)
  aws ec2 wait vpc-available --vpc-ids "$vpc" >/dev/null
  aws ec2 modify-vpc-attribute --vpc-id "$vpc" --enable-dns-support '{"Value":true}' >/dev/null
  aws ec2 modify-vpc-attribute --vpc-id "$vpc" --enable-dns-hostnames '{"Value":true}' >/dev/null

  igw=$(resolve IGW_ID "internet gateway $PROJECT-igw" find_igw create_igw)
  attached=$(aws ec2 describe-internet-gateways --internet-gateway-ids "$igw" \
             --query "InternetGateways[0].Attachments[?VpcId=='$vpc'] | length(@)" --output text)
  [[ "$attached" != 0 ]] || aws ec2 attach-internet-gateway --internet-gateway-id "$igw" --vpc-id "$vpc" >/dev/null

  for tier in public private1 private2; do
    case "$tier" in public) base=0;; private1) base=10;; private2) base=20;; esac
    rt=$(resolve "${tier^^}_RT_ID" "route table $PROJECT-$tier-rt" find_rt create_rt "$vpc" "$tier")
    if [[ "$tier" == public ]]; then
      aws_once RouteAlreadyExists ec2 create-route --route-table-id "$rt" \
        --destination-cidr-block 0.0.0.0/0 --gateway-id "$igw"
    fi
    n=0
    for zone in a b c; do
      n=$((n+1)); cidr="$NETWORK_PREFIX.$((base+n)).0/24"
      subnet=$(resolve "${tier^^}_${zone^^}_ID" "subnet $PROJECT-$tier-$zone" find_subnet create_subnet "$vpc" "$tier" "$zone" "$cidr")
      aws ec2 wait subnet-available --subnet-ids "$subnet" >/dev/null
      if [[ "$tier" == public ]]; then
        aws ec2 modify-subnet-attribute --subnet-id "$subnet" --map-public-ip-on-launch >/dev/null
      else
        aws ec2 modify-subnet-attribute --subnet-id "$subnet" --no-map-public-ip-on-launch >/dev/null
      fi
      # This filter sees an explicit association only. The main-table association does not appear.
      current=$(aws ec2 describe-route-tables --filters "Name=association.subnet-id,Values=$subnet" \
                --query 'RouteTables[0].RouteTableId' --output text)
      if [[ "$current" == None || -z "$current" ]]; then
        aws ec2 associate-route-table --route-table-id "$rt" --subnet-id "$subnet" >/dev/null
      elif [[ "$current" != "$rt" ]]; then
        die "Subnet $subnet is associated with $current, not $rt. Inspect it before re-running."
      fi
      assoc=$(aws ec2 describe-route-tables --route-table-ids "$rt" \
              --query "RouteTables[0].Associations[?SubnetId=='$subnet'].RouteTableAssociationId | [0]" --output text)
      set_state "${tier^^}_${zone^^}_ASSOC_ID" "$assoc"
      echo "$tier-$zone: $cidr ($subnet)"
    done
  done

  sg=$(resolve SG_ID "security group $PROJECT-web-sg" find_sg create_sg "$vpc")
  if [[ -n "$ALLOWED_CIDR" ]]; then
    local rule port desc
    for rule in "22 22-SSH" "80 80-HTTP" "8000 8000-mybank"; do
      port=${rule%% *}; desc=${rule#* }
      aws_once InvalidPermission.Duplicate ec2 authorize-security-group-ingress --group-id "$sg" \
        --ip-permissions "IpProtocol=tcp,FromPort=$port,ToPort=$port,IpRanges=[{CidrIp=$ALLOWED_CIDR,Description=$desc}]"
    done
    echo "Security group $sg allows 22, 80, 8000 from $ALLOWED_CIDR only."
  else
    echo "Security group $sg has no ingress rules added (set ALLOWED_CIDR to open 22, 80, 8000)."
  fi
}

nat_state() {
  local out
  if out=$(aws ec2 describe-nat-gateways --nat-gateway-ids "$1" --query 'NatGateways[0].State' --output text 2>&1); then
    printf '%s\n' "$out"
  elif [[ "$out" == *NatGatewayNotFound* ]]; then
    echo gone
  else
    die "Could not read NAT gateway $1: $out"
  fi
}

ensure_nat() {
  local nat state vpc
  vpc=$(get_state VPC_ID)
  nat=$(get_state NAT_ID)
  if [[ -n "$nat" ]]; then
    state=$(nat_state "$nat")
    case "$state" in
      available) ;;
      pending)
        echo "NAT gateway $nat is pending; waiting for it."
        aws ec2 wait nat-gateway-available --nat-gateway-ids "$nat" ;;
      deleting|deleted|failed|gone)
        echo "Recorded NAT $nat is $state; it will be replaced."
        drop_state NAT_ID
        nat="" ;;
      *) die "Recorded NAT $nat is in state '$state'. Inspect it before re-running." ;;
    esac
  fi
  if [[ -z "$nat" ]]; then
    nat=$(aws ec2 describe-nat-gateways \
          --filter "Name=vpc-id,Values=$vpc" "Name=tag:Name,Values=$PROJECT-nat-regional" "Name=state,Values=pending,available" \
          --query 'NatGateways[].NatGatewayId' --output text)
    [[ "$nat" != *[[:space:]]* ]] || die "More than one live $PROJECT NAT gateway in $vpc ($nat). Delete the extra one first."
    if [[ -n "$nat" && "$nat" != None ]]; then
      echo "Found live NAT gateway $nat; recording it."
    else
      nat=$(aws ec2 create-nat-gateway --availability-mode regional --vpc-id "$vpc" \
            --tag-specifications "ResourceType=natgateway,Tags=[{Key=Name,Value=$PROJECT-nat-regional}]" \
            --query NatGateway.NatGatewayId --output text)
      echo "Created NAT gateway $nat."
    fi
    set_state NAT_ID "$nat"
    aws ec2 wait nat-gateway-available --nat-gateway-ids "$nat"
  fi
  echo "NAT gateway $nat is available."
  ensure_private_default_routes "$nat"
}

ensure_private_default_routes() {
  local nat=$1 tier rt existing
  for tier in PRIVATE1 PRIVATE2; do
    rt=$(get_state "${tier}_RT_ID")
    existing=$(aws ec2 describe-route-tables --route-table-ids "$rt" \
               --query "RouteTables[0].Routes[?DestinationCidrBlock=='0.0.0.0/0'] | [0].State" --output text)
    if [[ "$existing" == None || -z "$existing" ]]; then
      aws ec2 create-route --route-table-id "$rt" --destination-cidr-block 0.0.0.0/0 --nat-gateway-id "$nat" >/dev/null
    else
      aws ec2 replace-route --route-table-id "$rt" --destination-cidr-block 0.0.0.0/0 --nat-gateway-id "$nat" >/dev/null
    fi
  done
}

ensure_network() {
  log "Network"
  build_network
  ensure_nat
}

ensure_iam() {
  log "EC2 workload role (Gate 02 prerequisite)"
  ROLE_NAME="$ROLE_NAME" bash "$ROOT/scripts/iam_role.sh"
}

native_path() { cygpath -m "$1" 2>/dev/null || printf '%s\n' "$1"; }

# Called in a subshell, so this trap does not cover the rest of the script.
create_directory() {
  local pw vpc sa sb dir
  vpc=$(get_state VPC_ID); sa=$(get_state PRIVATE1_A_ID); sb=$(get_state PRIVATE1_B_ID)
  pw=$(aws secretsmanager get-secret-value --secret-id "$DIRECTORY_SECRET_ID" \
       --query SecretString --output text 2>/dev/null) \
    || die "Create Secrets Manager secret $DIRECTORY_SECRET_ID with the directory admin password first."
  # Password stays in a private temp file outside the repo, never on the command line.
  DS_TMP=$(mktemp)
  trap 'rm -f "$DS_TMP"' EXIT
  trap 'rm -f "$DS_TMP"; exit 130' INT TERM
  PW="$pw" VPC="$vpc" SA="$sa" SB="$sb" DN="$DOMAIN_NAME" SN="$DOMAIN_SHORT" python -c '
import json, os
e = os.environ
print(json.dumps({
    "Name": e["DN"], "ShortName": e["SN"], "Password": e["PW"],
    "Description": "SEIR Foundations Balerica Bank Managed AD", "Edition": "Standard",
    "VpcSettings": {"VpcId": e["VPC"], "SubnetIds": [e["SA"], e["SB"]]}}))' > "$DS_TMP"
  unset pw
  dir=$(aws ds create-microsoft-ad --cli-input-json "file://$(native_path "$DS_TMP")" \
        --query DirectoryId --output text) || die "create-microsoft-ad failed. The password file was removed."
  echo "$dir"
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
    die "Could not read directory $1: $out"
  fi
}

wait_directory_active() {
  local dir=$1 stage i
  for i in $(seq 1 90); do
    stage=$(directory_stage "$dir")
    case "$stage" in
      Active) echo "Directory $dir is Active."; return ;;
      Requested|Creating) echo "  $dir: $stage (check $i of 90)"; sleep 60 ;;
      *) die "Directory $dir is $stage" ;;
    esac
  done
  die "Directory $dir not Active after 90 minutes"
}

ensure_directory() {
  log "Managed AD $DOMAIN_NAME (Gate 01)"
  local dir stage
  dir=$(get_state DIRECTORY_ID)
  if [[ -n "$dir" ]]; then
    stage=$(directory_stage "$dir")
    case "$stage" in
      gone|Deleted) echo "Recorded directory $dir is $stage."; drop_state DIRECTORY_ID; dir="" ;;
      Deleting) die "Recorded directory $dir is still Deleting. Wait for it to finish, then re-run." ;;
    esac
  fi
  if [[ -z "$dir" ]]; then
    dir=$(aws ds describe-directories \
          --query "DirectoryDescriptions[?Name=='$DOMAIN_NAME' && Stage!='Deleted' && Stage!='Deleting'].DirectoryId" \
          --output text)
    [[ "$dir" != *[[:space:]]* ]] || die "More than one $DOMAIN_NAME directory exists ($dir). Inspect them before re-running."
    if [[ -n "$dir" && "$dir" != None ]]; then
      echo "Found existing directory $dir for $DOMAIN_NAME; recording it."
    else
      dir=$(create_directory)
      echo "Requested directory $dir."
    fi
    set_state DIRECTORY_ID "$dir"
  fi
  wait_directory_active "$dir"
}

ensure_groups() {
  log "Entra access groups (Gate 07 groups only)"
  local g n
  for g in "${ENTRA_GROUPS[@]}"; do
    n=$(az ad group list --filter "displayName eq '$g'" --query 'length(@)' -o tsv)
    if [[ "$n" -eq 0 ]]; then
      az ad group create --display-name "$g" --mail-nickname "$g" >/dev/null
      echo "Created $g"
    else
      echo "Exists  $g"
    fi
  done
}

# --output text prints None when the query matches nothing.
instance_by_name() {
  local name=$1 ids
  ids=$(aws ec2 describe-instances \
    --filters "Name=tag:Name,Values=$name" \
              "Name=instance-state-name,Values=pending,running,stopping,stopped" \
    --query 'Reservations[].Instances[].InstanceId' --output text)
  ids=$(printf '%s' "$ids" | tr '\t' ' ' | tr -s '[:space:]' ' ' | sed 's/^ //;s/ $//')
  [[ "$ids" == None ]] && ids=""
  if [[ "$ids" == *" "* ]]; then
    die "More than one non-terminated instance is tagged Name=$name ($ids). Terminate or rename the extra instance, then re-run."
  fi
  printf '%s\n' "$ids"
}

launch_instance() {
  local name=$1 ami=$2 type=$3 subnet_key=$4 project=$5 env=$6 app=$7 id tags
  tags="{Key=Name,Value=$name},{Key=Project,Value=$project},{Key=Environment,Value=$env},{Key=Application,Value=$app}"
  id=$(aws ec2 run-instances --image-id "$ami" --instance-type "$type" \
       --subnet-id "$(get_state "${subnet_key}_ID")" --security-group-ids "$(get_state SG_ID)" \
       --iam-instance-profile Name="$ROLE_NAME" --no-associate-public-ip-address \
       --metadata-options HttpTokens=required,HttpEndpoint=enabled \
       --tag-specifications "ResourceType=instance,Tags=[$tags]" "ResourceType=volume,Tags=[$tags]" \
       --query 'Instances[0].InstanceId' --output text)
  aws ec2 wait instance-running --instance-ids "$id"
  echo "$id"
}

ensure_app_instance() {
  log "BALBANK-APP01 (Gate 02)"
  local id ami
  id=$(instance_by_name BALBANK-APP01)
  if [[ -n "$id" ]]; then
    echo "Exists: $id"
    return
  fi
  ami=$(aws ssm get-parameter --name /aws/service/ami-windows-latest/Windows_Server-2025-English-Full-Base \
        --query Parameter.Value --output text)
  id=$(launch_instance BALBANK-APP01 "$ami" t3.medium PRIVATE1_A "$TAG_PROJECT" "$TAG_ENVIRONMENT" "$TAG_APPLICATION")
  echo "Launched BALBANK-APP01 as $id (private, no public IP)."
}

# aws ssm wait command-executed gives up after about 100 seconds.
wait_command() {
  local cmd=$1 id=$2 limit=$3 status waited=0
  while :; do
    status=$(aws ssm get-command-invocation --command-id "$cmd" --instance-id "$id" \
             --query Status --output text 2>/dev/null || echo Pending)
    case "$status" in
      Success|Failed|Cancelled|TimedOut) echo "$status"; return ;;
    esac
    if (( waited >= limit )); then echo "$status"; return; fi
    sleep 15; waited=$((waited + 15))
  done
}

run_ps() {
  local id=$1 script=$2 cmd
  cmd=$(aws ssm send-command --instance-ids "$id" --document-name AWS-RunPowerShellScript \
        --parameters "{\"commands\":[\"$script\"]}" --query Command.CommandId --output text)
  wait_command "$cmd" "$id" 600 >/dev/null
  aws ssm get-command-invocation --command-id "$cmd" --instance-id "$id" \
    --query '[Status,StandardOutputContent]' --output text
}

wait_ssm_online() {
  local id=$1 ping i
  for i in $(seq 1 40); do
    ping=$(aws ssm describe-instance-information \
           --filters "Key=InstanceIds,Values=$id" \
           --query 'InstanceInformationList[0].PingStatus' --output text 2>/dev/null || echo None)
    [[ "$ping" == Online ]] && return 0
    echo "  waiting for SSM agent ($i of 40)"; sleep 30
  done
  die "BALBANK-APP01 is not Online in SSM"
}

join_domain() {
  log "Domain join (Gate 02)"
  local id dir ps dns dns1 dns2 params cmd status
  id=$(instance_by_name BALBANK-APP01)
  [[ -n "$id" ]] || die "BALBANK-APP01 was not found, so the domain join cannot run."
  dir=$(get_state DIRECTORY_ID)
  [[ -n "$dir" ]] || die "DIRECTORY_ID is not recorded, so the domain join cannot run."
  wait_ssm_online "$id"

  ps=$(run_ps "$id" '(Get-CimInstance Win32_ComputerSystem).PartOfDomain')
  if [[ "$ps" == *True* ]]; then
    echo "BALBANK-APP01 is already domain joined."
    return
  fi

  dns=$(aws ds describe-directories --directory-ids "$dir" \
        --query 'DirectoryDescriptions[0].DnsIpAddrs' --output text)
  read -r dns1 dns2 <<< "$dns"
  params=$(printf '{"directoryId":["%s"],"directoryName":["%s"],"dnsIpAddresses":["%s","%s"]}' \
           "$dir" "$DOMAIN_NAME" "$dns1" "$dns2")
  cmd=$(aws ssm send-command --instance-ids "$id" --document-name AWS-JoinDirectoryServiceDomain \
        --parameters "$params" --query Command.CommandId --output text)
  echo "Join command $cmd sent; waiting up to 30 minutes (the instance restarts during the join)."
  status=$(wait_command "$cmd" "$id" 1800)
  [[ "$status" == Success ]] || die "Domain join returned $status. Inspect: aws ssm get-command-invocation --command-id $cmd --instance-id $id"
  echo "Domain join succeeded. Restart BALBANK-APP01 if Gate 02 requires it, then verify with Gate 02."
}

ensure_control() {
  log "NOT-BALERICA-TEST01 control (Gate 08; left stopped)"
  local id ami state
  id=$(instance_by_name NOT-BALERICA-TEST01)
  if [[ -z "$id" ]]; then
    ami=$(aws ssm get-parameter --name /aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64 \
          --query Parameter.Value --output text)
    id=$(launch_instance NOT-BALERICA-TEST01 "$ami" t3.micro PRIVATE1_A OtherProject "$TAG_ENVIRONMENT" ControlResource)
    echo "Launched NOT-BALERICA-TEST01 as $id."
  fi
  state=$(aws ec2 describe-instances --instance-ids "$id" --query 'Reservations[0].Instances[0].State.Name' --output text)
  if [[ "$state" != stopped ]]; then
    aws ec2 stop-instances --instance-ids "$id" >/dev/null
    aws ec2 wait instance-stopped --instance-ids "$id"
  fi
  echo "NOT-BALERICA-TEST01 is $id, stopped."
}

tag_dedicated() {
  log "Canonical tags on dedicated network resources (Gate 08)"
  local ids=() k
  for k in VPC_ID SG_ID PRIVATE1_A_ID PRIVATE1_B_ID PUBLIC_A_ID; do
    ids+=("$(get_state "$k")")
  done
  aws ec2 create-tags --resources "${ids[@]}" \
    --tags "Key=Project,Value=$TAG_PROJECT" "Key=Environment,Value=$TAG_ENVIRONMENT" "Key=Application,Value=$TAG_APPLICATION"
  echo "Tagged ${#ids[@]} dedicated resources."
}

summary() {
  log "Deployed"
  echo "VPC:        $(get_state VPC_ID)"
  echo "NAT:        $(get_state NAT_ID)"
  echo "Directory:  $(get_state DIRECTORY_ID)"
  echo "BALBANK-APP01:       $(instance_by_name BALBANK-APP01)"
  echo "NOT-BALERICA-TEST01: $(instance_by_name NOT-BALERICA-TEST01)"
  cat <<'EOF'

Still manual (see the gates):
  Gate 03  Enable IAM Identity Center as an organization instance
  Gate 04  Entra gallery app "AWS IAM Identity Center" (SAML selected)
  Gate 05  SAML federation
  Gate 06  SCIM provisioning (assigned users and groups only)
  Gate 07  Add test users to the AWS_Balerica_* groups
  Gate 09  Permission set BalericaBank-Operator, its inline policy, and the group assignment
EOF
}

main() {
  preflight
  ensure_network
  ensure_iam
  ensure_directory
  ensure_groups
  ensure_app_instance
  join_domain
  ensure_control
  tag_dedicated
  summary
}

main "$@"
