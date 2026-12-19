#!/usr/bin/env bash
# shellcheck disable=SC2034  # variables are consumed by the scripts that source this file
# Shared settings and helpers, sourced by create.sh, update.sh and delete.sh.
# Override any of these by exporting the variable before running a script, e.g.
#   AWS_REGION=eu-west-1 ./create.sh

REGION="${AWS_REGION:-${AWS_DEFAULT_REGION:-us-east-1}}"
NETWORK_STACK="${NETWORK_STACK:-udagram-network}"
APP_STACK="${APP_STACK:-udagram-app}"
KEY_NAME="${KEY_NAME:-udagram-key}"

NETWORK_TEMPLATE="network.yml"
NETWORK_PARAMS="network-parameters.json"
APP_TEMPLATE="udagram.yml"
APP_PARAMS="udagram-parameters.json"

# Value shipped in udagram-parameters.json. If it is still there, the scripts
# replace it with your current public IP so you are not locked out of the bastion.
PLACEHOLDER_IP="203.0.113.10/32"

require_aws() {
  command -v aws >/dev/null 2>&1 || { echo "ERROR: AWS CLI not found. Install AWS CLI v2 first." >&2; exit 1; }
  if ! aws sts get-caller-identity --region "$REGION" >/dev/null 2>&1; then
    echo "ERROR: AWS credentials are missing or have EXPIRED." >&2
    echo "  Temporary (federated) credentials need AWS_ACCESS_KEY_ID, AWS_SECRET_ACCESS_KEY and AWS_SESSION_TOKEN." >&2
    echo "  Get fresh ones from your AWS access portal and export them again (see RUNBOOK.md, step 2)." >&2
    exit 1
  fi
}

stack_status() {
  aws cloudformation describe-stacks --stack-name "$1" --region "$REGION" \
    --query "Stacks[0].StackStatus" --output text 2>/dev/null || true
}

stack_output() { # <stack> <OutputKey>
  aws cloudformation describe-stacks --stack-name "$1" --region "$REGION" \
    --query "Stacks[0].Outputs[?OutputKey=='$2'].OutputValue" --output text
}

# Writes a copy of the app parameters file to $1. If SSHLocation still holds the
# placeholder, it is replaced with this machine's public IP (/32).
prepare_app_params() {
  local out="$1" my_ip
  cp "$APP_PARAMS" "$out"
  if grep -q "$PLACEHOLDER_IP" "$out"; then
    my_ip="$(curl -s --max-time 10 https://checkip.amazonaws.com | tr -d '[:space:]')"
    if [ -z "$my_ip" ]; then
      echo "ERROR: could not detect your public IP. Edit SSHLocation in $APP_PARAMS (e.g. 1.2.3.4/32)." >&2
      exit 1
    fi
    echo "SSHLocation is still the placeholder - using your current public IP: $my_ip/32"
    awk -v ip="$my_ip/32" '
      /"SSHLocation"/ { found = 1 }
      found && /"ParameterValue"/ { sub(/"ParameterValue": *"[^"]*"/, "\"ParameterValue\": \"" ip "\""); found = 0 }
      { print }' "$APP_PARAMS" > "$out"
  fi
}

upload_static_content() {
  local bucket
  bucket="$(stack_output "$APP_STACK" StaticBucketName)"
  echo "Uploading static content to s3://$bucket ..."
  aws s3 cp index.html "s3://$bucket/index.html" --content-type "text/html" --region "$REGION"
}
