#!/usr/bin/env bash
# Creates the EC2 key pair used for SSH to the bastion host and the web servers.
# The private key is saved to ./<KEY_NAME>.pem (it is NOT committed: see .gitignore).
set -euo pipefail
cd "$(dirname "$0")"
source ./config.sh
require_aws

if aws ec2 describe-key-pairs --key-names "$KEY_NAME" --region "$REGION" >/dev/null 2>&1; then
  echo "Key pair '$KEY_NAME' already exists in $REGION - nothing to do."
  [ -f "$KEY_NAME.pem" ] || echo "WARNING: $KEY_NAME.pem not found locally. If you lost it, delete the key pair and re-run."
  exit 0
fi

aws ec2 create-key-pair --key-name "$KEY_NAME" --region "$REGION" \
  --query KeyMaterial --output text > "$KEY_NAME.pem"
chmod 400 "$KEY_NAME.pem"
echo "Created key pair '$KEY_NAME' in $REGION. Private key saved to ./$KEY_NAME.pem"
