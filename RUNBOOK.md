# Udagram – Reproducible Runbook (temporary / federated AWS credentials)

End-to-end guide to deploy, verify, evidence and destroy the Udagram stacks using a **federated user with temporary, limited credentials** (`AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, `AWS_SESSION_TOKEN`).

- **Default region:** `us-east-1` (N. Virginia)
- **Other regions you may use:** `us-east-2`, `us-west-1`, `us-west-2`
- Follow the steps in order. Every command can be copy/pasted.
- Companion docs: `README.md` (design, requirements checklist, parameter reference).

> ### Security rules for temporary credentials
> - **Never** paste your keys or session token into a chat, a ticket, a screenshot, or a file in this folder.
> - **Never** commit them to git. Export them as environment variables only (Step 2).
> - They **expire** (often after 1–12 hours). A deployment takes about 15–20 minutes; plan to **delete the stacks before they expire** (see "Credentials expired" in the troubleshooting table).

---

## Contents

0. [Overview of what you will run](#0-overview-of-what-you-will-run)
1. [Install the tools](#1-install-the-tools)
2. [Set your temporary credentials and region](#2-set-your-temporary-credentials-and-region)
3. [Get the project files](#3-get-the-project-files)
4. [Run the preflight checks](#4-run-the-preflight-checks)
5. [Choose your variant (only if preflight or permissions require it)](#5-choose-your-variant)
6. [Deploy](#6-deploy)
7. [Verify](#7-verify)
8. [SSH through the bastion host](#8-ssh-through-the-bastion-host)
9. [Collect the evidence](#9-collect-the-evidence)
10. [Tear everything down](#10-tear-everything-down)
11. [Using another region](#11-using-another-region)
12. [Troubleshooting](#12-troubleshooting)
13. [One-page cheat sheet](#13-one-page-cheat-sheet)

---

## 0. Overview of what you will run

| Step | Command | Result |
|---|---|---|
| Credentials | `export AWS_...` | Authenticated terminal |
| Preflight | `./preflight.sh` | Read-only report: OK / WARN / INFO |
| Deploy | `./create.sh` | Key pair → `udagram-network` stack → `udagram-app` stack → upload `index.html` → smoke test |
| Verify | `curl`, `aws ...` | Website, target health, S3, CloudFront |
| Teardown | `./delete.sh` | Empty bucket → delete `udagram-app` → delete `udagram-network` |

Everything is created in **one region**. CloudFormation stacks, key pairs and exports are regional, so always tear down in the same region you deployed to.

---

## 1. Install the tools

You need **AWS CLI v2**, `bash`, `curl`, `awk`, `ssh`.

```bash
aws --version          # must print aws-cli/2.x
```

| Your computer | How |
|---|---|
| macOS | Install the AWS CLI v2 package from the AWS documentation; Terminal has the rest |
| Linux | Install AWS CLI v2 from the AWS documentation; the rest is preinstalled |
| Windows | Use **WSL 2 (Ubuntu)** or Git Bash, then install AWS CLI v2 inside it |

**Alternative: AWS CloudShell.** If your federated account can open CloudShell (icon in the console's top bar; check that it is offered in your region), it already has the AWS CLI and is **already authenticated with your session**, so you can skip Step 2. Upload the project zip with *Actions → Upload file*, then `unzip solution.zip && cd solution`. If CloudShell is blocked for your account, use your own computer.

---

## 2. Set your temporary credentials and region

Get the three values from your organisation's AWS access portal (the "Command line or programmatic access" option usually shows them). Then, in the terminal you will use for **all** the steps:

**macOS / Linux / WSL / Git Bash**

```bash
export AWS_ACCESS_KEY_ID="<paste access key id>"
export AWS_SECRET_ACCESS_KEY="<paste secret access key>"
export AWS_SESSION_TOKEN="<paste session token>"
export AWS_DEFAULT_REGION="us-east-1"
export AWS_REGION="us-east-1"
```

**Windows PowerShell** (only if you run the AWS CLI natively; the scripts themselves need bash)

```powershell
$Env:AWS_ACCESS_KEY_ID="<paste access key id>"
$Env:AWS_SECRET_ACCESS_KEY="<paste secret access key>"
$Env:AWS_SESSION_TOKEN="<paste session token>"
$Env:AWS_DEFAULT_REGION="us-east-1"
```

**Verify they work** (this must print your account and a federated/assumed-role ARN):

```bash
aws sts get-caller-identity
aws configure get region || echo "region comes from AWS_DEFAULT_REGION=$AWS_DEFAULT_REGION"
```

If you see `ExpiredToken`, `InvalidClientTokenId` or `Unable to locate credentials`, get fresh values and export them again. Variables only live in the current terminal window, so re-export in every new window.

> Tip: environment variables override any profile in `~/.aws`. To avoid mixing credentials, do not run `aws configure` for this activity.

---

## 3. Get the project files

```bash
unzip solution.zip           # or: git clone <your-repo-url>
cd solution                  # the folder that contains network.yml
chmod +x *.sh
ls
```

You should see: `network.yml`, `udagram.yml`, the two `*-parameters.json`, `index.html`, `create.sh`, `update.sh`, `delete.sh`, `preflight.sh`, `create-keypair.sh`, `config.sh`, `infrastructure_diagram.png`, `README.md`, `RUNBOOK.md`.

Optional: confirm the templates are valid before touching AWS.

```bash
aws cloudformation validate-template --template-body file://network.yml
aws cloudformation validate-template --template-body file://udagram.yml
```

---

## 4. Run the preflight checks

```bash
./preflight.sh
```

It is **read-only** and tells you, before you spend time deploying:

| Check | Why it matters |
|---|---|
| Identity and credential type | Confirms you are authenticated |
| 2+ Availability Zones, `t2.micro` offered | The design needs 2 AZs and `t2.micro` |
| Elastic IPs in use (need 2) and VPC count | Common quota failures (default 5 each) |
| Account-level S3 *Block Public Access* | If ON, the required public-read bucket policy is rejected |
| Existing IAM instance profiles | Lets you reuse one if creating IAM roles is not allowed |
| EC2 key pair access | The key pair is needed for SSH |

How to read the output:

- `[ OK ]` fine. `[INFO]` FYI (often "no permission to check", not a failure).
- `[WARN]` fix or plan for it before Step 6.

Preflight cannot prove you are allowed to create IAM roles or CloudFront distributions. If those are denied you will find out in Step 6; Step 5 explains what to do.

---

## 5. Choose your variant

The default needs permission to create **IAM roles** and a **CloudFront distribution**. Limited accounts often deny one of them. Pick the row that applies; you can also just run Step 6 first and come back here if it fails.

| Situation | What to change in `udagram-parameters.json` | Requirement impact |
|---|---|---|
| **A. Everything allowed (default)** | Nothing | All requirements and both standouts met |
| **B. Creating IAM roles is denied** (error on `WebServerRole` / `iam:CreateRole`) | Set `ExistingInstanceProfileName` to an existing instance profile name that can read/write S3 (preflight lists the ones it can see, or ask your administrator) | Servers use the existing profile instead of the least-privilege role. You also need `iam:PassRole` for it |
| **C. CloudFront is denied** (error on `CloudFrontDistribution`) | Set `EnableCloudFront` to `"false"` | The CloudFront **standout** is not delivered. Say so in your README/submission |
| **D. Account blocks public S3 policies** (error on `StaticBucketPolicy`) | Ask an administrator to allow public bucket policies, or use a different sandbox account | The "public-read bucket" requirement cannot be met without it. Do not weaken it silently |

Example for variant B + C:

```json
{ "ParameterKey": "EnableCloudFront",            "ParameterValue": "false" },
{ "ParameterKey": "ExistingInstanceProfileName", "ParameterValue": "MyExistingInstanceProfile" }
```

Leave `SSHLocation` as the placeholder `203.0.113.10/32`; `create.sh` replaces it with your current public IP automatically (your file is not modified). If you prefer to pin it, use the form `"198.51.100.7/32"`. Note that a VPN or a changing IP will require updating it later (Step 12).

---

## 6. Deploy

```bash
./create.sh
```

What happens (each step waits for completion):

1. Preflight checks run again (credentials must be valid).
2. The key pair `udagram-key` is created if missing; the private key is saved to `./udagram-key.pem` (mode 400, git-ignored).
3. Stack **`udagram-network`**: VPC, 4 subnets, IGW, 2 NAT gateways, route tables (about 3–5 min).
4. Stack **`udagram-app`**: S3 bucket, ALB, Launch Template, ASG (4 × t2.micro, private subnets), security groups, IAM, bastion, CloudFront (about 5–10 min).
5. `index.html` is uploaded to the bucket.
6. The script polls the load balancer URL (up to 15 min) and prints:

```
================ Udagram deployed ================
Website (ALB)  : http://<alb-dns-name>
CloudFront URL : https://<id>.cloudfront.net
S3 bucket      : <bucket-name>
Bastion host IP: <ip>
```

**Re-running is safe.** If the script stops (closed terminal, expired token, network drop), export fresh credentials and run `./create.sh` again: finished stacks are skipped, in-progress stacks are waited on, and the upload and smoke test are repeated.

**If a stack fails**, find the exact reason, then delete and retry:

```bash
aws cloudformation describe-stack-events --stack-name udagram-app --region "$AWS_REGION" \
  --query "StackEvents[?contains(ResourceStatus,'FAILED')].[LogicalResourceId,ResourceStatusReason]" --output table
./delete.sh -y            # a failed create is left in ROLLBACK_COMPLETE and must be deleted first
```

Fix the cause (Step 5 or Step 12), then run `./create.sh` again.

---

## 7. Verify

Set helper variables once:

```bash
REGION=${AWS_REGION:-us-east-1}
out() { aws cloudformation describe-stacks --stack-name udagram-app --region "$REGION" \
        --query "Stacks[0].Outputs[?OutputKey=='$1'].OutputValue" --output text; }
URL=$(out Website); CF=$(out CloudFrontURL); BUCKET=$(out StaticBucketName); BASTION=$(out BastionPublicIP)
echo "$URL | $CF | $BUCKET | $BASTION"
```

| # | Check | Command | Expected |
|---|---|---|---|
| 1 | Website via ALB | `curl -s $URL` (and open it in a browser) | HTML containing **"It works! Udagram, Udacity"** |
| 2 | Load balancing | `for i in $(seq 1 8); do curl -s $URL/server.txt; done` | Different instance IDs, both AZs |
| 3 | Target health | see below | 4 targets `healthy` |
| 4 | Servers are private, 2 per AZ | see below | No public IPs, 2 per AZ |
| 5 | Static files in S3 | `aws s3 ls s3://$BUCKET/` | `index.html` listed |
| 6 | Bucket is public-read | `curl -I https://$BUCKET.s3.$REGION.amazonaws.com/index.html` | `200 OK` |
| 7 | CloudFront (if enabled) | `curl -I $CF` | `200` (may take a few minutes) |
| 8 | Stack outputs | see below | Both outputs tables populated |

```bash
# 3. target health
TG=$(aws cloudformation describe-stack-resource --stack-name udagram-app --region "$REGION" \
     --logical-resource-id WebAppTargetGroup --query StackResourceDetail.PhysicalResourceId --output text)
aws elbv2 describe-target-health --target-group-arn "$TG" --region "$REGION" \
     --query "TargetHealthDescriptions[].[Target.Id,TargetHealth.State]" --output table

# 4. servers
aws ec2 describe-instances --region "$REGION" \
  --filters "Name=tag:Name,Values=Udagram-web-server" "Name=instance-state-name,Values=running" \
  --query "Reservations[].Instances[].[InstanceId,PrivateIpAddress,PublicIpAddress,Placement.AvailabilityZone]" --output table

# 8. outputs
aws cloudformation describe-stacks --stack-name udagram-network --region "$REGION" --query "Stacks[0].Outputs" --output table
aws cloudformation describe-stacks --stack-name udagram-app     --region "$REGION" --query "Stacks[0].Outputs" --output table
```

Right after deployment a **502/503** for 3–5 minutes is normal: instances are still installing NGINX and syncing from S3.

---

## 8. SSH through the bastion host

Port 22 on the bastion is open **only to your IP**; the web servers accept SSH **only from the bastion**.

```bash
PRIV_IPS=$(aws ec2 describe-instances --region "$REGION" \
  --filters "Name=tag:Name,Values=Udagram-web-server" "Name=instance-state-name,Values=running" \
  --query "Reservations[].Instances[].PrivateIpAddress" --output text)
echo "$PRIV_IPS"
```

**Option A (recommended): the key stays on your computer**

```bash
ssh -i udagram-key.pem -J ubuntu@$BASTION ubuntu@<one-private-ip>
```

**Option B (what the activity text describes): the key is stored on the bastion**

```bash
scp -i udagram-key.pem udagram-key.pem ubuntu@$BASTION:~/.ssh/udagram-key.pem
ssh -i udagram-key.pem ubuntu@$BASTION
chmod 400 ~/.ssh/udagram-key.pem
ssh -i ~/.ssh/udagram-key.pem ubuntu@<one-private-ip>
```

On the web server:

```bash
sudo tail -n 50 /var/log/cloud-init-output.log
systemctl status nginx
ls /var/www/html
```

If the connection times out, your public IP probably changed (Step 12).

---

## 9. Collect the evidence

Choose **one** option for the submission (details also in `README.md`, section 8).

**Option 1 – working URL:** keep the stacks running and paste the `Website` (and `CloudFrontURL`) values into the README. The credentials will expire, but running resources keep running and keep costing money, so delete them as soon as grading is done.

**Option 2 – screenshots (then delete the stacks):**

| Screenshot | Where |
|---|---|
| Output sections of **both** stacks, date/time visible | CloudFormation console → each stack → **Outputs**; also capture **Stack info** (*Created time*), or take a full-screen shot showing the clock |
| Website via the Load Balancer URL | Browser at `$URL` showing "It works! Udagram, Udacity" |
| S3 bucket with the static files | S3 console → the bucket → **Objects** (`index.html`) |

Make sure the console region (top right) is the region you deployed to. Crop out or blur any credentials or the access portal page.

---

## 10. Tear everything down

Do this as soon as you have your evidence. It removes everything that bills hourly (NAT gateways, ALB, EC2).

**Check your credentials are still valid first:**

```bash
aws sts get-caller-identity       # if this fails, re-export fresh credentials (Step 2)
```

```bash
./delete.sh            # asks you to type 'yes'
# or non-interactive: ./delete.sh -y
```

Order performed: empty the S3 bucket → delete `udagram-app` (CloudFront can take several minutes) → delete `udagram-network`.

Remove the key pair and the local key:

```bash
aws ec2 delete-key-pair --key-name udagram-key --region "$AWS_REGION"
rm -f udagram-key.pem
```

**Confirm nothing is left** (each command should say the stack does not exist / return empty):

```bash
aws cloudformation describe-stacks --stack-name udagram-app     --region "$AWS_REGION"
aws cloudformation describe-stacks --stack-name udagram-network --region "$AWS_REGION"
aws ec2 describe-nat-gateways --region "$AWS_REGION" --filter Name=state,Values=available,pending --query "NatGateways[].NatGatewayId"
aws ec2 describe-addresses --region "$AWS_REGION" --query "Addresses[].PublicIp"
```

Also look at the CloudFormation console for any stack in `DELETE_FAILED`; retry with `./delete.sh -y`.

---

## 11. Using another region

Use this if your default region fails a preflight check (quota, `t2.micro` capacity) or you want to test elsewhere.

```bash
export AWS_REGION=us-west-2          # or us-east-2 / us-west-1
export AWS_DEFAULT_REGION=us-west-2
./preflight.sh && ./create.sh
```

- Nothing in the templates is region-specific (the Ubuntu AMI is resolved per region).
- The key pair is per region, so a new `udagram-key` is created automatically.
- **Tear down in the same region** you deployed to: set `AWS_REGION` again before `./delete.sh`.
- `us-west-1` has only two Availability Zones, which is exactly what this design needs.
- Never leave stacks running in two regions by accident: check each region's CloudFormation console.

---

## 12. Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `ExpiredToken`, `The security token included in the request is expired` | Session ended | Get new credentials, re-export (Step 2), run `./create.sh` again (it resumes) or `./delete.sh` |
| `Unable to locate credentials` / `InvalidClientTokenId` | Variables not set in this terminal, or a wrong value | Re-export all **three** values, including the session token |
| `AccessDenied` / `not authorized to perform: iam:CreateRole` (or `iam:PutRolePolicy`, `iam:CreateInstanceProfile`) | Limited account cannot create roles | Variant B (Step 5): set `ExistingInstanceProfileName`, delete the failed stack, retry |
| `not authorized to perform: iam:PassRole` | Account cannot attach that role to instances | Use a profile you are allowed to pass, or ask an administrator |
| `not authorized to perform: cloudfront:CreateDistribution` | CloudFront blocked | Variant C: `EnableCloudFront` = `"false"` |
| `StaticBucketPolicy` fails: *BlockPublicPolicy* / *AccessDenied* | Account-level S3 Block Public Access | Variant D. Do not bypass it unofficially |
| `AddressLimitExceeded` | Not enough Elastic IPs | Release unused ones, or switch region (Step 11) |
| `VpcLimitExceeded` | 5 VPCs already exist | Delete unused VPCs or switch region |
| `Unsupported` / `InsufficientInstanceCapacity` for `t2.micro` | No capacity in that AZ/region | Retry later, change region, or set `InstanceType` to `t3.micro` |
| `KeyName ... does not exist` | Key pair missing in this region | `./create-keypair.sh` |
| Stack `ROLLBACK_COMPLETE` | A resource failed | Show failed events (Step 6), `./delete.sh -y`, fix, retry |
| ALB returns 502/503 | Servers still bootstrapping | Wait 3–5 min |
| ALB returns 403 / targets unhealthy | `index.html` not in the bucket | `aws s3 ls s3://$BUCKET/`; fix with `./update.sh app` |
| SSH to bastion times out | Your public IP changed (or a VPN) | Edit `SSHLocation` to `<your new ip>/32` (or reset it to the placeholder), `./update.sh app` |
| `Permission denied (publickey)` | Wrong user or key permissions | User is `ubuntu`; `chmod 400 udagram-key.pem` |
| `delete.sh` stuck on the network stack | Something still uses the subnets | Make sure `udagram-app` is fully deleted; re-run `./delete.sh -y` |
| Windows: `bad interpreter` / `\r` errors | CRLF line endings | In WSL: `sed -i 's/\r$//' *.sh` |

---

## 13. One-page cheat sheet

```bash
# 1. credentials + region (new terminal each time)
export AWS_ACCESS_KEY_ID="..." AWS_SECRET_ACCESS_KEY="..." AWS_SESSION_TOKEN="..."
export AWS_DEFAULT_REGION=us-east-1 AWS_REGION=us-east-1
aws sts get-caller-identity

# 2. project
cd solution && chmod +x *.sh

# 3. checks, then deploy (add variant B/C edits to udagram-parameters.json first if needed)
./preflight.sh
./create.sh

# 4. verify
URL=$(aws cloudformation describe-stacks --stack-name udagram-app --query "Stacks[0].Outputs[?OutputKey=='Website'].OutputValue" --output text)
curl -s "$URL" | head -n 15
for i in $(seq 1 8); do curl -s "$URL/server.txt"; done

# 5. evidence (screenshots / URL), then destroy
aws sts get-caller-identity          # still valid? if not, re-export first
./delete.sh -y
aws ec2 delete-key-pair --key-name udagram-key && rm -f udagram-key.pem
```
