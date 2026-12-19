#!/usr/bin/env bash
# Tears down the whole environment: empties the S3 bucket, deletes the app
# stack, then deletes the network stack (order matters: the app stack imports
# the network stack's exports).
# Usage: ./delete.sh [-y]      (-y skips the confirmation prompt)
set -euo pipefail
cd "$(dirname "$0")"
source ./config.sh
require_aws

if [ "${1:-}" != "-y" ]; then
  read -r -p "Delete stacks '$APP_STACK' and '$NETWORK_STACK' in $REGION? Type 'yes' to continue: " answer
  [ "$answer" = "yes" ] || { echo "Aborted."; exit 1; }
fi

if [ -n "$(stack_status "$APP_STACK")" ]; then
  BUCKET="$(aws cloudformation describe-stack-resource --stack-name "$APP_STACK" \
              --logical-resource-id StaticBucket --region "$REGION" \
              --query StackResourceDetail.PhysicalResourceId --output text 2>/dev/null || true)"
  if [ -n "$BUCKET" ] && [ "$BUCKET" != "None" ] && aws s3api head-bucket --bucket "$BUCKET" --region "$REGION" 2>/dev/null; then
    echo "Emptying s3://$BUCKET (CloudFormation cannot delete a non-empty bucket) ..."
    aws s3 rm "s3://$BUCKET" --recursive --region "$REGION"
  fi
  echo "Deleting stack $APP_STACK (CloudFront can take several minutes) ..."
  aws cloudformation delete-stack --stack-name "$APP_STACK" --region "$REGION"
  aws cloudformation wait stack-delete-complete --stack-name "$APP_STACK" --region "$REGION"
  echo "Stack $APP_STACK deleted."
else
  echo "Stack $APP_STACK not found - skipping."
fi

if [ -n "$(stack_status "$NETWORK_STACK")" ]; then
  echo "Deleting stack $NETWORK_STACK ..."
  aws cloudformation delete-stack --stack-name "$NETWORK_STACK" --region "$REGION"
  aws cloudformation wait stack-delete-complete --stack-name "$NETWORK_STACK" --region "$REGION"
  echo "Stack $NETWORK_STACK deleted."
else
  echo "Stack $NETWORK_STACK not found - skipping."
fi

echo "All stacks deleted. (The EC2 key pair is kept; remove it with:"
echo "  aws ec2 delete-key-pair --key-name $KEY_NAME --region $REGION && rm -f $KEY_NAME.pem )"
