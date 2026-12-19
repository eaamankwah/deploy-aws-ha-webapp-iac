#!/usr/bin/env bash
# Spins up the whole Udagram environment:
#   1. network stack  2. application stack  3. static content upload  4. smoke test
# Usage: ./create.sh
set -euo pipefail
cd "$(dirname "$0")"
source ./config.sh
require_aws
./preflight.sh

deploy_stack() { # <stack-name> <template> <parameters-file>
  local status
  status="$(stack_status "$1")"
  if [ "$status" = "ROLLBACK_COMPLETE" ]; then
    echo "ERROR: stack $1 is in ROLLBACK_COMPLETE (a previous create failed). Run ./delete.sh first." >&2
    exit 1
  elif [ "$status" = "CREATE_IN_PROGRESS" ]; then
    echo "Stack $1 is still being created (resuming) - waiting ..."
    aws cloudformation wait stack-create-complete --stack-name "$1" --region "$REGION" \
      || { echo "ERROR: stack $1 failed to create." >&2; exit 1; }
    return
  elif [ -n "$status" ] && [ "$status" != "None" ]; then
    echo "Stack $1 already exists ($status) - skipping. Use ./update.sh to change it."
    return
  fi
  echo "Creating stack $1 in $REGION ..."
  aws cloudformation create-stack \
    --stack-name "$1" \
    --template-body "file://$2" \
    --parameters "file://$3" \
    --capabilities CAPABILITY_IAM \
    --region "$REGION" >/dev/null
  echo "Waiting for $1 (this can take several minutes) ..."
  if ! aws cloudformation wait stack-create-complete --stack-name "$1" --region "$REGION"; then
    echo "ERROR: stack $1 failed. Check the Events tab or run:" >&2
    echo "  aws cloudformation describe-stack-events --stack-name $1 --region $REGION --query \"StackEvents[?contains(ResourceStatus,'FAILED')].[LogicalResourceId,ResourceStatusReason]\" --output table" >&2
    exit 1
  fi
  echo "Stack $1 created."
}

# The bastion/web servers need the key pair to exist before the app stack is created
if ! aws ec2 describe-key-pairs --key-names "$KEY_NAME" --region "$REGION" >/dev/null 2>&1; then
  echo "Key pair '$KEY_NAME' not found - creating it ..."
  ./create-keypair.sh
fi

TMP_PARAMS="$(mktemp)"
trap 'rm -f "$TMP_PARAMS"' EXIT
prepare_app_params "$TMP_PARAMS"

deploy_stack "$NETWORK_STACK" "$NETWORK_TEMPLATE" "$NETWORK_PARAMS"
deploy_stack "$APP_STACK" "$APP_TEMPLATE" "$TMP_PARAMS"

upload_static_content

URL="$(stack_output "$APP_STACK" Website)"
echo
echo "Waiting for the web servers to pass the load balancer health check (user data takes a few minutes) ..."
ok=""
for i in $(seq 1 60); do
  code="$(curl -s -o /dev/null -w '%{http_code}' --max-time 5 "$URL" || true)"
  if [ "$code" = "200" ]; then ok=yes; break; fi
  echo "  attempt $i/60: HTTP $code"
  sleep 15
done

echo
echo "================ Udagram deployed ================"
echo "Website (ALB)  : $URL"
echo "CloudFront URL : $(stack_output "$APP_STACK" CloudFrontURL 2>/dev/null | sed "s/^None$/(disabled: EnableCloudFront=false)/")"
echo "S3 bucket      : $(stack_output "$APP_STACK" StaticBucketName)"
echo "Bastion host IP: $(stack_output "$APP_STACK" BastionPublicIP)"
if [ -z "$ok" ]; then
  echo "NOTE: the site did not return HTTP 200 yet. Wait a couple of minutes and open the URL again."
fi
