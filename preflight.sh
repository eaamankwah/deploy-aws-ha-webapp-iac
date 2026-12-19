#!/usr/bin/env bash
# Read-only checks to run BEFORE deploying, useful with temporary / limited
# (federated) credentials. It never creates or changes anything.
# Only the identity check is fatal; everything else prints OK / WARN / INFO.
set -uo pipefail
cd "$(dirname "$0")" || exit 1
source ./config.sh
require_aws

ok()   { echo "  [ OK ]  $*"; }
warn() { echo "  [WARN]  $*"; }
info() { echo "  [INFO]  $*"; }

echo "Preflight checks (region: $REGION)"
ARN="$(aws sts get-caller-identity --query Arn --output text)"
ACCOUNT="$(aws sts get-caller-identity --query Account --output text)"
ok "Authenticated as $ARN (account $ACCOUNT)"
[ -n "${AWS_SESSION_TOKEN:-}" ] && info "Using temporary credentials: they expire, re-export them if a command says ExpiredToken."

# Availability zones
AZS="$(aws ec2 describe-availability-zones --region "$REGION" --query "AvailabilityZones[?State=='available'].ZoneName" --output text 2>/dev/null)"
if [ "$(wc -w <<<"$AZS")" -ge 2 ]; then ok "At least 2 Availability Zones available: $AZS"; else warn "Could not confirm 2 AZs in $REGION (output: '$AZS')."; fi

# t2.micro offered
OFFER="$(aws ec2 describe-instance-type-offerings --region "$REGION" --location-type availability-zone \
          --filters Name=instance-type,Values=t2.micro --query "InstanceTypeOfferings[].Location" --output text 2>/dev/null)"
if [ "$(wc -w <<<"$OFFER")" -ge 2 ]; then ok "t2.micro is offered in: $OFFER"; else warn "t2.micro not confirmed in 2+ AZs here. Try another region or set InstanceType to t3.micro."; fi

# Quotas that commonly bite: Elastic IPs (2 needed for the NAT gateways) and VPCs
EIPS="$(aws ec2 describe-addresses --region "$REGION" --query "length(Addresses)" --output text 2>/dev/null)"
[[ "$EIPS" =~ ^[0-9]+$ ]] || EIPS="?"
if [ "$EIPS" = "?" ]; then info "Could not read Elastic IPs (no permission)."; elif [ "$EIPS" -ge 4 ]; then warn "$EIPS Elastic IPs already used; the default limit is 5 and this needs 2."; else ok "Elastic IPs in use: $EIPS (need 2, default limit 5)"; fi
VPCS="$(aws ec2 describe-vpcs --region "$REGION" --query "length(Vpcs)" --output text 2>/dev/null)"
[[ "$VPCS" =~ ^[0-9]+$ ]] || VPCS="?"
if [ "$VPCS" = "?" ]; then info "Could not read VPCs (no permission)."; elif [ "$VPCS" -ge 5 ]; then warn "$VPCS VPCs already exist; the default limit is 5."; else ok "VPCs in use: $VPCS (default limit 5)"; fi

# Account-level S3 Block Public Access (breaks the public-read bucket policy)
BPA="$(aws s3control get-public-access-block --account-id "$ACCOUNT" --region "$REGION" --query "PublicAccessBlockConfiguration.BlockPublicPolicy" --output text 2>/dev/null || echo unknown)"
case "$BPA" in
  True)  warn "Account-level S3 Block Public Access is ON: the public-read bucket policy will fail. See RUNBOOK.md, troubleshooting." ;;
  False|None) ok "Account-level S3 Block Public Access does not block public bucket policies." ;;
  *)     info "Could not read account-level S3 Block Public Access (no permission). If the app stack fails on StaticBucketPolicy, this is why." ;;
esac

# IAM instance profiles you may be allowed to reuse if creating roles is denied
PROFILES="$(aws iam list-instance-profiles --query "InstanceProfiles[].InstanceProfileName" --output text 2>/dev/null || echo "")"
if [ -n "$PROFILES" ]; then
  info "Existing instance profiles you could use as ExistingInstanceProfileName: $PROFILES"
else
  info "No instance profiles listed (or no permission). If stack creation fails on WebServerRole, ask for one and set ExistingInstanceProfileName."
fi

# Key pair access
if aws ec2 describe-key-pairs --region "$REGION" >/dev/null 2>&1; then ok "Can read EC2 key pairs."; else warn "Cannot list key pairs; creating one may fail too."; fi

echo "Preflight finished. WARN lines are things to fix first; INFO lines are FYI."
