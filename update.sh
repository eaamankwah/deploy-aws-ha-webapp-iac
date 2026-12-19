#!/usr/bin/env bash
# Updates already-deployed stacks after you change a template or parameters file.
# Usage: ./update.sh [network|app|all]      (default: all)
# A change to the Launch Template (AMI, user data, instance type...) triggers a
# rolling replacement of the web servers, defined by the ASG UpdatePolicy.
set -euo pipefail
cd "$(dirname "$0")"
source ./config.sh
require_aws

update_stack() { # <stack-name> <template> <parameters-file>
  local out
  echo "Updating stack $1 ..."
  if ! out="$(aws cloudformation update-stack \
        --stack-name "$1" \
        --template-body "file://$2" \
        --parameters "file://$3" \
        --capabilities CAPABILITY_IAM \
        --region "$REGION" 2>&1)"; then
    if grep -q "No updates are to be performed" <<<"$out"; then
      echo "No changes to apply to $1."
      return
    fi
    echo "$out" >&2
    exit 1
  fi
  aws cloudformation wait stack-update-complete --stack-name "$1" --region "$REGION"
  echo "Stack $1 updated."
}

TARGET="${1:-all}"
case "$TARGET" in
  network|app|all) ;;
  *) echo "Usage: $0 [network|app|all]" >&2; exit 1 ;;
esac
TMP_PARAMS="$(mktemp)"
trap 'rm -f "$TMP_PARAMS"' EXIT

case "$TARGET" in
  network|all) update_stack "$NETWORK_STACK" "$NETWORK_TEMPLATE" "$NETWORK_PARAMS" ;;
esac
case "$TARGET" in
  app|all)
    prepare_app_params "$TMP_PARAMS"
    update_stack "$APP_STACK" "$APP_TEMPLATE" "$TMP_PARAMS"
    upload_static_content
    ;;
esac
echo "Done."
