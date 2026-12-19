# Udagram: Highly Available Web App on AWS with CloudFormation

[![Region](https://img.shields.io/badge/AWS%20region-us--east--1-FF9900?logo=amazonaws&logoColor=white)](#2-architecture)
[![IaC](https://img.shields.io/badge/IaC-CloudFormation-E7157B?logo=amazonaws&logoColor=white)](#8-configuration-reference)
[![OS](https://img.shields.io/badge/Ubuntu-22.04%20LTS-E95420?logo=ubuntu&logoColor=white)](#2-architecture)
[![Web server](https://img.shields.io/badge/NGINX-web%20server-009639?logo=nginx&logoColor=white)](#2-architecture)
[![Status](https://img.shields.io/badge/deployed%20twice%20and%20verified-2E7D32)](#7-verified-results-and-evidence)

A complete, scripted deployment of a highly available web application platform for **Udagram**, an Instagram-like app. Networking, servers, security, content delivery and automation are all written as code. Two CloudFormation stacks build the environment, three shell scripts create, update and delete it, and every claim in this repository is backed by command output or console screenshots.

> **Author:** Edward Amankwah  |  **Course activity:** Infrastructure as Code (Udacity)  |  **Evidence captured:** 15 and 18 December 2026 (two deployments), `us-east-1`

---

## Table of contents

1. [Overview](#1-overview)
2. [Architecture](#2-architecture)
3. [Repository structure](#3-repository-structure)
4. [Requirements traceability](#4-requirements-traceability)
5. [Getting started](#5-getting-started)
6. [Step-by-step guide](#6-step-by-step-guide)
7. [Verified results and evidence](#7-verified-results-and-evidence)
8. [Configuration reference](#8-configuration-reference)
9. [Testing and validation](#9-testing-and-validation)
10. [Design decisions](#10-design-decisions)
11. [Cost and cleanup](#11-cost-and-cleanup)
12. [Limitations and next steps](#12-limitations-and-next-steps)
13. [Troubleshooting](#13-troubleshooting)
14. [Documentation index](#14-documentation-index)

---

## 1. Overview

### Highlights

- **Two decoupled stacks.** `network.yml` builds the foundation and exports its identifiers; `udagram.yml` imports them with `Fn::ImportValue`.
- **High availability.** Two Availability Zones, one NAT gateway per zone, an Application Load Balancer, and an Auto Scaling Group of four servers with load balancer health checks.
- **Private by default.** The four web servers have no public IP addresses. They accept HTTP only from the load balancer and SSH only from the bastion host.
- **Least privilege.** Chained security groups and an IAM role that can reach exactly one bucket.
- **Content delivery.** A public-read S3 bucket pulled onto the servers at boot, plus a CloudFront distribution (standout feature).
- **Controlled administration.** A bastion host reachable over SSH only from the administrator's address (standout feature).
- **Fully scripted lifecycle.** Preflight checks, create, update and delete scripts that are safe to re-run when temporary credentials expire.

### Results at a glance

| Measure | Result |
|---|---|
| Stacks | `udagram-network` (21 resources) and `udagram-app` (17 resources), both `CREATE_COMPLETE` |
| Time to deploy | 6 min 41 s from first stack creation to uploaded content (6 min 42 s in a second, independent deployment) |
| Web servers | 4 x `t2.micro`, Ubuntu 22.04, 2 per Availability Zone, no public IP |
| Target group health | 4 of 4 healthy |
| Load balancing | 8 requests answered by 4 different instances, both zones served |
| Static content | S3 object `HTTP/1.1 200 OK`, CloudFront `HTTP/2 200` |
| Administration | SSH session to the bastion host, and a session on a private web server (`t2.micro`, Ubuntu 22.04.5 LTS, NGINX running) |
| Teardown | One script deleted the bucket content and both stacks |

---

## 2. Architecture

### 2.1 Infrastructure diagram

<p align="center">
  <img src="infrastructure_diagram.png" alt="Infrastructure diagram of the Udagram environment" width="900">
</p>

### 2.2 Data flow diagram

This project is infrastructure engineering, not a machine learning pipeline, so there is no model training or feature data. The diagram below traces the data that **does** move through the system, from end to end: source code and configuration, the static page, user and administrator requests, health and test telemetry, and the evidence that proves it all works. Each of the ten node groups has its own colour palette, and every arrow takes the colour of the group it starts from.

```mermaid
flowchart LR
  subgraph SRC["1. Source data (repository)"]
    T1["network.yml<br/>network-parameters.json"]
    T2["udagram.yml<br/>udagram-parameters.json"]
    T3["index.html<br/>static page, 1.6 KB"]
  end
  subgraph AUTO["2. Automation and provisioning"]
    PF["preflight.sh<br/>read-only checks"]
    CR["create.sh<br/>spin-up script"]
    CFN1["CloudFormation<br/>udagram-network<br/>21 resources"]
    CFN2["CloudFormation<br/>udagram-app<br/>17 resources"]
  end
  subgraph CLIENT["3. Clients"]
    U["Browser users"]
  end
  subgraph ADMIN["4. Administration"]
    A["Administrator<br/>own IP only"]
  end
  subgraph EDGE["5. Edge and delivery"]
    CF["CloudFront<br/>HTTPS and edge cache"]
    IGW["Internet Gateway"]
    ALB["Application Load Balancer<br/>HTTP 80"]
  end
  subgraph PUB["6. Public subnets (2 AZs)"]
    BAS["Bastion host<br/>SSH jump box"]
    NAT["NAT gateways x2<br/>one per AZ"]
  end
  subgraph PRIV["7. Private web tier (2 AZs)"]
    ASG["Auto Scaling Group<br/>4 x t2.micro, Ubuntu 22.04"]
    NGX["NGINX<br/>web root"]
  end
  subgraph STORE["8. Content storage"]
    S3["S3 bucket, public-read<br/>holds index.html"]
  end
  subgraph SEC["9. Security and identity"]
    SG["Security groups<br/>LB-SG, Web-SG, Bastion-SG"]
    IAM["IAM role<br/>one-bucket access"]
  end
  subgraph OBS["10. Verification and evidence"]
    TEST["curl tests and server.txt<br/>both AZs answered"]
    HC["Target health<br/>4 of 4 healthy"]
    SHOT["26 screenshots<br/>and project report"]
  end

  T1 --> CR
  T2 --> CR
  PF -->|"gates"| CR
  CR -->|"1 create"| CFN1
  CFN1 -->|"2 exports imported"| CFN2
  T3 -->|"3 upload"| S3
  CFN1 -.->|"provisions network"| IGW
  CFN2 -.->|"provisions app"| ALB
  U -->|"HTTPS"| CF
  CF -->|"origin fetch"| S3
  U -->|"HTTP 80"| IGW
  IGW --> ALB
  ALB -->|"HTTP 80"| ASG
  ASG -->|"serves"| NGX
  S3 -->|"sync at boot and every 5 min"| NGX
  ASG -.->|"outbound"| NAT
  A -->|"SSH 22"| BAS
  BAS -->|"SSH 22"| ASG
  SG -.->|"filters traffic"| ALB
  IAM -.->|"grants S3 access"| ASG
  TEST -->|"8 requests"| ALB
  ALB -->|"health checks"| HC
  HC --> SHOT
  TEST --> SHOT

  classDef cSRC fill:#C5CAE9,stroke:#3F51B5,stroke-width:2px,color:#1A237E
  classDef cAUTO fill:#FFCC80,stroke:#E65100,stroke-width:2px,color:#BF360C
  classDef cCLIENT fill:#80CBC4,stroke:#00897B,stroke-width:2px,color:#004D40
  classDef cADMIN fill:#BCAAA4,stroke:#6D4C41,stroke-width:2px,color:#3E2723
  classDef cEDGE fill:#CE93D8,stroke:#7B1FA2,stroke-width:2px,color:#4A148C
  classDef cPUB fill:#A5D6A7,stroke:#2E7D32,stroke-width:2px,color:#1B5E20
  classDef cPRIV fill:#90CAF9,stroke:#1565C0,stroke-width:2px,color:#0D47A1
  classDef cSTORE fill:#FFF176,stroke:#F9A825,stroke-width:2px,color:#795500
  classDef cSEC fill:#EF9A9A,stroke:#C62828,stroke-width:2px,color:#B71C1C
  classDef cOBS fill:#F48FB1,stroke:#AD1457,stroke-width:2px,color:#880E4F
  class T1,T2,T3 cSRC
  class PF,CR,CFN1,CFN2 cAUTO
  class U cCLIENT
  class A cADMIN
  class CF,IGW,ALB cEDGE
  class BAS,NAT cPUB
  class ASG,NGX cPRIV
  class S3 cSTORE
  class SG,IAM cSEC
  class TEST,HC,SHOT cOBS

  style SRC fill:#E8EAF6,stroke:#3F51B5,stroke-width:3px,color:#1A237E
  style AUTO fill:#FFF3E0,stroke:#E65100,stroke-width:3px,color:#BF360C
  style CLIENT fill:#E0F2F1,stroke:#00897B,stroke-width:3px,color:#004D40
  style ADMIN fill:#EFEBE9,stroke:#6D4C41,stroke-width:3px,color:#3E2723
  style EDGE fill:#F3E5F5,stroke:#7B1FA2,stroke-width:3px,color:#4A148C
  style PUB fill:#E8F5E9,stroke:#2E7D32,stroke-width:3px,color:#1B5E20
  style PRIV fill:#E3F2FD,stroke:#1565C0,stroke-width:3px,color:#0D47A1
  style STORE fill:#FFFDE7,stroke:#F9A825,stroke-width:3px,color:#795500
  style SEC fill:#FFEBEE,stroke:#C62828,stroke-width:3px,color:#B71C1C
  style OBS fill:#FCE4EC,stroke:#AD1457,stroke-width:3px,color:#880E4F

  linkStyle 0 stroke:#3F51B5,stroke-width:2.5px
  linkStyle 1 stroke:#3F51B5,stroke-width:2.5px
  linkStyle 2 stroke:#E65100,stroke-width:2.5px
  linkStyle 3 stroke:#E65100,stroke-width:2.5px
  linkStyle 4 stroke:#E65100,stroke-width:2.5px
  linkStyle 5 stroke:#3F51B5,stroke-width:2.5px
  linkStyle 6 stroke:#E65100,stroke-width:2.5px
  linkStyle 7 stroke:#E65100,stroke-width:2.5px
  linkStyle 8 stroke:#00897B,stroke-width:2.5px
  linkStyle 9 stroke:#7B1FA2,stroke-width:2.5px
  linkStyle 10 stroke:#00897B,stroke-width:2.5px
  linkStyle 11 stroke:#7B1FA2,stroke-width:2.5px
  linkStyle 12 stroke:#7B1FA2,stroke-width:2.5px
  linkStyle 13 stroke:#1565C0,stroke-width:2.5px
  linkStyle 14 stroke:#F9A825,stroke-width:2.5px
  linkStyle 15 stroke:#1565C0,stroke-width:2.5px
  linkStyle 16 stroke:#6D4C41,stroke-width:2.5px
  linkStyle 17 stroke:#2E7D32,stroke-width:2.5px
  linkStyle 18 stroke:#C62828,stroke-width:2.5px
  linkStyle 19 stroke:#C62828,stroke-width:2.5px
  linkStyle 20 stroke:#AD1457,stroke-width:2.5px
  linkStyle 21 stroke:#7B1FA2,stroke-width:2.5px
  linkStyle 22 stroke:#AD1457,stroke-width:2.5px
  linkStyle 23 stroke:#AD1457,stroke-width:2.5px
```

> A static PNG copy is in [`docs/data-flow-diagram.png`](docs/data-flow-diagram.png) and the Mermaid source is in [`docs/data-flow-diagram.mmd`](docs/data-flow-diagram.mmd) for viewers that do not render Mermaid.

| Group | Colour | Data that flows through it |
|---|---|---|
| 1. Source data | Indigo `#3F51B5` | Templates, parameter files and the static page held in the repository |
| 2. Automation and provisioning | Orange `#E65100` | Preflight results, stack creation requests, exported and imported identifiers |
| 3. Clients | Teal `#00897B` | Browser requests over HTTP and HTTPS |
| 4. Administration | Brown `#6D4C41` | SSH sessions from the administrator's address |
| 5. Edge and delivery | Purple `#7B1FA2` | Requests through CloudFront and the load balancer, cached static objects, health probes |
| 6. Public subnets | Green `#2E7D32` | SSH jump traffic and outbound NAT traffic |
| 7. Private web tier | Blue `#1565C0` | Application traffic, synchronised content, outbound requests |
| 8. Content storage | Amber `#F9A825` | The static page stored in S3 and its two consumers |
| 9. Security and identity | Red `#C62828` | Packet filtering rules and scoped S3 credentials |
| 10. Verification and evidence | Pink `#AD1457` | Test requests, target health, screenshots and the report |

### 2.3 Components

| Tier | Component | AWS service | Role |
|---|---|---|---|
| Network | VPC `10.0.0.0/16`, 4 subnets, route tables | Amazon VPC | Isolated address space split into two public and two private /24 subnets |
| Network | Internet Gateway, 2 NAT gateways | Amazon VPC | Inbound path for public subnets, outbound path for private subnets (one NAT per zone) |
| Edge | Application Load Balancer | Elastic Load Balancing | Internet-facing HTTP :80 listener, rule on `/*`, health-checked target group |
| Edge | Distribution | Amazon CloudFront | HTTPS delivery and edge caching of the static page |
| Compute | Launch Template, Auto Scaling Group | Amazon EC2 | Four self-healing `t2.micro` servers in the private subnets |
| Compute | Bastion host | Amazon EC2 | SSH jump box in public subnet 1 |
| Content | Static bucket | Amazon S3 | Origin for CloudFront and source for the servers' boot-time sync |
| Identity | Role and instance profile | AWS IAM | List one bucket, read, write and delete its objects |
| Security | Three security groups | Amazon VPC | `LB-SG`, `Web-SG`, `Bastion-SG`, referencing each other |
| Provisioning | Two stacks | AWS CloudFormation | Declarative, repeatable, deletable infrastructure |

### 2.4 Request paths

| Path | Route | Protocol |
|---|---|---|
| **Dynamic content** | Browser, Internet Gateway, load balancer, healthy web server (NGINX) | HTTP :80 |
| **Static content** | Browser, CloudFront edge, S3 bucket on a cache miss | HTTPS, HTTP redirected |
| **Boot-time content sync** | Web server, NAT gateway, S3 (`aws s3 sync`, then every 5 minutes by cron) | HTTPS |
| **Administration** | Administrator, bastion host, web server | SSH :22 |

### 2.5 Network and address plan

| Subnet | CIDR | Zone | Contains | Default route |
|---|---|---|---|---|
| Public subnet 1 | `10.0.0.0/24` | 1 | Load balancer node, NAT gateway 1, bastion host | Internet Gateway |
| Public subnet 2 | `10.0.1.0/24` | 2 | Load balancer node, NAT gateway 2 | Internet Gateway |
| Private subnet 1 | `10.0.2.0/24` | 1 | 2 web servers | NAT gateway 1 |
| Private subnet 2 | `10.0.3.0/24` | 2 | 2 web servers | NAT gateway 2 |

The live deployment matched this plan: the bastion received `10.0.0.193`, the servers in `us-east-1a` received `10.0.2.242` and `10.0.2.245`, and the servers in `us-east-1b` received `10.0.3.82` and `10.0.3.130`.

### 2.6 Security model

| Security group | Inbound | Outbound |
|---|---|---|
| `LB-SG` | TCP 80 from `0.0.0.0/0` | TCP 80 to `Web-SG` |
| `Web-SG` | TCP 80 from `LB-SG`; TCP 22 from `Bastion-SG` | All traffic (updates and S3 through NAT) |
| `Bastion-SG` | TCP 22 from the administrator's address `/32` | TCP 22 to `Web-SG` |

| IAM statement | Actions | Resource |
|---|---|---|
| `ListBucket` | `s3:ListBucket`, `s3:GetBucketLocation` | The static content bucket |
| `ReadWriteObjects` | `s3:GetObject`, `s3:PutObject`, `s3:DeleteObject` | Objects in the static content bucket |

Instance metadata version 2 (`HttpTokens: required`) is enforced on every instance. The inbound rules of `Web-SG` are separate resources to avoid a circular dependency between the groups.

### 2.7 High availability and failure behaviour

| Event | Designed behaviour | Tested in this project? |
|---|---|---|
| A web server fails its health check | Load balancer stops sending it traffic; Auto Scaling launches a replacement | No (design intent) |
| An Availability Zone becomes unavailable | The other zone keeps serving; the group can launch replacement capacity there | No (design intent) |
| One NAT gateway fails | Only the private subnet in that zone loses outbound access | No (design intent) |
| Launch Template changes | Rolling replacement in batches of 2 with a 5 minute pause | No |
| Traffic across zones | Requests spread over all healthy servers in both zones | **Yes**, 8 requests, 4 instances, both zones |

---

## 3. Repository structure

```
./
├── network.yml                  # CloudFormation: VPC, subnets, gateways, routes, 11 exports
├── network-parameters.json      # 6 parameters: environment name and CIDR blocks
├── udagram.yml                  # CloudFormation: app stack (17 resources, 6 outputs)
├── udagram-parameters.json      # 9 parameters: sizing, key, SSH source, optional switches
├── index.html                   # static page uploaded to S3 and served by NGINX
├── config.sh                    # shared settings and helpers (region, stack names)
├── preflight.sh                 # read-only checks before deploying
├── create-keypair.sh            # creates the EC2 key pair (key saved with mode 400)
├── create.sh                    # spin-up: preflight, key pair, 2 stacks, upload, smoke test
├── update.sh                    # apply template or parameter changes
├── delete.sh                    # tear-down: empty bucket, delete both stacks in order
├── infrastructure_diagram.png   # architecture diagram
├── docs/
│   ├── Udagram_IaC_Project_Report.pdf   # project report (about 68 pages)
│   ├── data-flow-diagram.png             # static copy of the Mermaid diagram
│   └── data-flow-diagram.mmd             # Mermaid source of the data flow diagram
├── screenshots/                 # evidence: 26 from deployment 1, second-deployment/ with 18 more
├── README.md                    # this file
├── RUNBOOK.md                   # reproducible guide for temporary or federated credentials
├── EVIDENCE.md                  # verification output and screenshot index
└── .gitignore                   # keeps *.pem private keys out of git
```

---

## 4. Requirements traceability

| # | Requirement | Where it is met | Evidence |
|---|---|---|---|
| R1 | New VPC, 2 public and 2 private subnets in 2 zones | `network.yml` | Network resource list (21 resources) |
| R2 | Internet Gateway and default public route | `network.yml` | IGW, attachment and route resources |
| R3 | NAT gateway per zone, private default routes | `network.yml` | 2 NAT gateways, 2 private routes |
| R4 | Network parameters file | `network-parameters.json` | 6 parameters |
| R5 | Two templates, app imports network outputs | `Fn::ImportValue` in `udagram.yml` | Export names in the outputs table |
| R6 | Launch Template and Auto Scaling Group, 4 servers, 2 per private subnet | `WebAppLaunchTemplate`, `WebAppGroup` | 4 running instances, 2 per zone |
| R7 | `t2.micro`, Ubuntu 22 | `InstanceType` parameter, Canonical SSM path | Private server session: `t2.micro`, Ubuntu 22.04.5 LTS |
| R8 | At least 10 GB disk | Root volume `/dev/sda1`, `VolumeSize` = 10 | Root file system 9.6 GB on a web server (the default 8 GB image shows 7.6 GB on the bastion) |
| R9 | Application Load Balancer with listener, rule, target group (port 80) | `WebAppLB`, `Listener`, `ALBListenerRule`, `WebAppTargetGroup` | Resource list, page returned |
| R10 | ASG associated with the target group, healthy | `TargetGroupARNs`, `HealthCheckType: ELB` | 4 of 4 healthy |
| R11 | Public-read S3 bucket for static content | `StaticBucket`, `StaticBucketPolicy` | Object listed, `HTTP/1.1 200 OK` |
| R12 | Servers pull the site from S3 | User data runs `aws s3 sync` | Page and `server.txt` served by servers |
| R13 | IAM role with read and write on the bucket | `WebServerRole` (scoped) | Role resource in the stack |
| R14 | Servers open on 80 with unrestricted outbound; load balancer open on 80 | `WebServerSecGroup`, `LBSecGroup` | Security group resources and rule IDs |
| R15 | Output with `http://` and the load balancer DNS name | Output `Website` | Outputs tab and CLI output |
| R16 | Create and delete by script, no console | `create.sh`, `update.sh`, `delete.sh` | Summary output, deletion output |
| R17 | At least 2 parameters in the JSON file | `udagram-parameters.json` | 9 parameters |
| R18 | Infrastructure diagram | `infrastructure_diagram.png` | Section 2.1 |
| R19 | **Standout:** CloudFront for static content | `CloudFrontDistribution` | Distribution enabled, `HTTP/2 200` |
| R20 | **Standout:** Bastion host, SSH only from the administrator, key available | `BastionHost`, `BastionSecGroup` | SSH session opened |

---

## 5. Getting started

### 5.1 Prerequisites

| Need | Details |
|---|---|
| AWS account | Permissions to create VPC, EC2, ELB, Auto Scaling, S3, IAM and CloudFront resources |
| AWS CLI v2 | `aws --version` must print `aws-cli/2.x` |
| Shell tools | `bash`, `curl`, `awk`, `ssh` (macOS, Linux, or WSL 2 or Git Bash on Windows) |
| Credentials | Exported in the terminal. Temporary (federated) credentials need all three values |

### 5.2 Credentials and region

```bash
export AWS_ACCESS_KEY_ID="<access key id>"
export AWS_SECRET_ACCESS_KEY="<secret access key>"
export AWS_SESSION_TOKEN="<session token>"      # required for temporary credentials
export AWS_DEFAULT_REGION=us-east-1 AWS_REGION=us-east-1
aws sts get-caller-identity                     # must print your account and ARN
```

The default region is `us-east-1`. `us-east-2`, `us-west-1` and `us-west-2` are also supported: export a different `AWS_REGION` and tear down in the same region you deployed to. Never commit or share credentials.

### 5.3 Quick start

```bash
cd solution && chmod +x *.sh
./preflight.sh        # optional: read-only checks (create.sh also runs it)
./create.sh           # typically 7 to 15 minutes (6 min 41 s in the recorded run), prints URLs at the end
./delete.sh -y        # when finished, to stop all hourly charges
```

---

## 6. Step-by-step guide

### Step 1. Get the files

```bash
git clone <your-repo-url>
cd <your-repo>/solution          # or: unzip solution.zip && cd solution
chmod +x *.sh
```

### Step 2. Run the preflight checks

```bash
./preflight.sh
```

Read-only. It checks identity, two available zones, `t2.micro` availability, Elastic IP and VPC quotas, account-level S3 Block Public Access, reusable instance profiles and key pair access. `[ OK ]` is fine, `[INFO]` is informational, `[WARN]` should be fixed first.

### Step 3. Choose a variant (only if permissions require it)

| Situation | Change in `udagram-parameters.json` | Impact |
|---|---|---|
| Everything allowed (default) | None | All requirements and both standouts |
| Creating IAM roles is denied | Set `ExistingInstanceProfileName` to an existing profile | Servers use that profile instead of the scoped role |
| CloudFront is denied | Set `EnableCloudFront` to `"false"` | The CloudFront standout is not delivered |
| Account blocks public S3 policies | Ask an administrator, or use another account | The public-read requirement cannot be met otherwise |

Leave `SSHLocation` at its placeholder (`203.0.113.10/32`). `create.sh` replaces it with your current public IP in a temporary copy, so the file in the repository is never changed.

### Step 4. Deploy

```bash
./create.sh
```

In order, and waiting for each step, the script: runs preflight, creates the key pair `udagram-key` (saved to `./udagram-key.pem`, mode 400, git-ignored), creates `udagram-network`, creates `udagram-app`, uploads `index.html`, and polls the load balancer until it returns HTTP 200. A stack that is still being created is waited on rather than skipped, so the script is safe to re-run after refreshing expired credentials.

```
================ Udagram deployed ================
Website (ALB)  : http://udagra-...us-east-1.elb.amazonaws.com
CloudFront URL : https://d....cloudfront.net
S3 bucket      : udagram-app-staticbucket-...
Bastion host IP: <ip>
```

### Step 5. Verify

```bash
REGION=${AWS_REGION:-us-east-1}
out() { aws cloudformation describe-stacks --stack-name udagram-app --region $REGION \
        --query "Stacks[0].Outputs[?OutputKey=='$1'].OutputValue" --output text; }
URL=$(out Website); CF=$(out CloudFrontURL); BUCKET=$(out StaticBucketName); BASTION=$(out BastionPublicIP)
```

| Check | Command | Expected |
|---|---|---|
| Page via load balancer | `curl -s $URL` | HTML titled "Udagram - It works!" |
| Load balancing | `for i in $(seq 1 8); do curl -s $URL/server.txt; done` | Several instance IDs, both zones |
| Target health | `aws elbv2 describe-target-health --target-group-arn "$TG" --query "TargetHealthDescriptions[].[Target.Id,TargetHealth.State]" --output table` | 4 x `healthy` |
| Servers are private | `aws ec2 describe-instances --filters "Name=tag:Name,Values=Udagram-web-server" "Name=instance-state-name,Values=running" --query "Reservations[].Instances[].[InstanceId,PrivateIpAddress,PublicIpAddress,Placement.AvailabilityZone]" --output table` | 4 private IPs, `None` for public |
| S3 object is public | `curl -sI https://$BUCKET.s3.$REGION.amazonaws.com/index.html` | `HTTP/1.1 200 OK` |
| CloudFront | `curl -sI $CF` | `HTTP/2 200` |

Get the target group ARN with:

```bash
TG=$(aws cloudformation describe-stack-resource --stack-name udagram-app --region $REGION \
     --logical-resource-id WebAppTargetGroup --query StackResourceDetail.PhysicalResourceId --output text)
```

A 502 or 503 for 3 to 5 minutes right after deployment is normal while the servers finish installing NGINX and syncing from S3.

### Step 6. SSH through the bastion host

Port 22 on the bastion is open only to your IP. Web servers accept SSH only from the bastion.

```bash
# Option A (recommended): the key stays on your computer
ssh -i udagram-key.pem -J ubuntu@$BASTION ubuntu@<private-ip>

# Option B (as the activity describes): copy the key to the bastion
scp -i udagram-key.pem udagram-key.pem ubuntu@$BASTION:~/.ssh/udagram-key.pem
ssh -i udagram-key.pem ubuntu@$BASTION
chmod 400 ~/.ssh/udagram-key.pem && ssh -i ~/.ssh/udagram-key.pem ubuntu@<private-ip>
```

Option B places a private key on an internet-facing host, which is weaker. Use it only for the exercise.

### Step 7. Update

```bash
./update.sh            # both stacks, then re-upload index.html
./update.sh app        # only the application stack
./update.sh network    # only the network stack
```

"No updates are to be performed" is reported as success. A change to the Launch Template replaces servers in rolling batches of 2. Set `"WebServerCount": "1"` while debugging, then restore `4`.

### Step 8. Tear down

```bash
aws sts get-caller-identity     # credentials still valid? if not, re-export them first
./delete.sh                     # asks for 'yes'; use -y to skip the prompt
aws ec2 delete-key-pair --key-name udagram-key --region ${AWS_REGION:-us-east-1} && rm -f udagram-key.pem
```

`delete.sh` empties the S3 bucket, deletes `udagram-app`, then deletes `udagram-network`. The order matters because the app stack imports the network stack's exports.

---

## 7. Verified results and evidence

The environment was deployed twice in `us-east-1`, on 15 December 2026 and again on 18 December 2026, and verified each time. The first deployment was **deleted** with `delete.sh` (see the last screenshot of section 7.2), so its endpoints no longer resolve; the screenshots are the record of what was running. The second deployment closed evidence gaps from the first and showed the result is reproducible (section 7.3). All captures are indexed in [`EVIDENCE.md`](EVIDENCE.md) and described in [`docs/Udagram_IaC_Project_Report.pdf`](docs/Udagram_IaC_Project_Report.pdf).

### 7.1 Timeline of the first deployment (console times are UTC-06:00)

| Time | Event |
|---|---|
| 14:30:13 | `udagram-network` stack creation started |
| 14:32:48 | `udagram-app` stack creation started (network stack finished before this) |
| 14:34:11 | Bastion host finished its first boot (cloud-init log) |
| 14:36:15 / 14:36:18 | CloudFront distribution and Auto Scaling Group complete |
| 14:36:21 | `udagram-app` reached `CREATE_COMPLETE` (3 min 33 s, 58 events) |
| 14:36:54 | `index.html` uploaded to S3 (6 min 41 s after the start) |
| 15:06:24 | SSH session opened on the bastion host (shown as 21:06:24 UTC in its login banner) |

### 7.2 Screenshots of the first deployment

**Deployment completed.**

<img src="screenshots/udagram_deployed.png" alt="Deployment summary printed by create.sh" width="760">

<img src="screenshots/stack_completions.png" alt="Both stacks CREATE_COMPLETE with created times" width="760">

**Network stack (21 resources) and application stack (17 resources).**

<p>
  <img src="screenshots/udagram_network_res1.png" alt="Network resources, part 1" width="370">
  <img src="screenshots/udagram_app_res1.png" alt="Application resources, part 1" width="390">
</p>

**Outputs of the application stack.**

<img src="screenshots/udagram_app_output.png" alt="Application stack outputs" width="900">

**Four servers across two zones, all healthy, serving requests from both zones.**

<img src="screenshots/instance_description.png" alt="Inventory of the four web servers" width="900">

<img src="screenshots/target_health.png" alt="Target group health, four healthy targets" width="760">

<img src="screenshots/availability_zones_served.png" alt="Load balancer page and eight responses naming instance and zone" width="760">

**Static content, CloudFront and the browser view.**

<p>
  <img src="screenshots/s3_with_index_file.png" alt="S3 object properties for index.html" width="520">
  <img src="screenshots/cloudfront_distribution.png" alt="CloudFront distribution settings" width="380">
</p>

<img src="screenshots/website_output.png" alt="Browser showing the Udagram page via CloudFront" width="520">

**Bastion access and teardown.**

<img src="screenshots/bastion_host_ssh.png" alt="SSH session to the bastion host" width="760">

<img src="screenshots/all_stack_deletion.png" alt="delete.sh output: bucket emptied and both stacks deleted" width="760">

<details>
<summary>All 26 screenshots of the first deployment</summary>

| File | Shows |
|---|---|
| [`udagram_deployed.png`](screenshots/udagram_deployed.png) | Deployment summary from `create.sh` |
| [`stact_description.png`](screenshots/stact_description.png) | Stack outputs read into shell variables |
| [`stack_completions.png`](screenshots/stack_completions.png), [`stack_completions2.png`](screenshots/stack_completions2.png) | Stack list with created times |
| [`udagram_app_events.png`](screenshots/udagram_app_events.png) | Application stack events (58) |
| [`udagram_network.png`](screenshots/udagram_network.png) | Network stack overview |
| [`udagram_network_res1.png`](screenshots/udagram_network_res1.png), [`udagram_network_res2.png`](screenshots/udagram_network_res2.png) | Network resources |
| [`udagram_network_output.png`](screenshots/udagram_network_output.png) | Network outputs and export names |
| [`udagram_app_res1.png`](screenshots/udagram_app_res1.png), [`udagram_app_res2.png`](screenshots/udagram_app_res2.png) | Application resources |
| [`udagram_app_output.png`](screenshots/udagram_app_output.png), [`resource_output.png`](screenshots/resource_output.png) | Application outputs (CLI and console) |
| [`instance_description.png`](screenshots/instance_description.png) | Four running web servers |
| [`availability_zones_served.png`](screenshots/availability_zones_served.png) | Load balancing test |
| [`target_health.png`](screenshots/target_health.png), [`target_heath_description.png`](screenshots/target_heath_description.png) | Target group health, CloudFront and S3 status lines |
| [`s3_content.png`](screenshots/s3_content.png), [`s3_with_index_file.png`](screenshots/s3_with_index_file.png) | S3 bucket and object |
| [`cloudfront_distribution.png`](screenshots/cloudfront_distribution.png), [`cloudfront_distribution0.png`](screenshots/cloudfront_distribution0.png) | CloudFront distribution |
| [`website_output.png`](screenshots/website_output.png) | Browser view via CloudFront |
| [`bastion_host_ssh.png`](screenshots/bastion_host_ssh.png) | SSH session on the bastion |
| [`bastion_host_logs.png`](screenshots/bastion_host_logs.png), [`bastion_host_log.png`](screenshots/bastion_host_log.png) | Bastion cloud-init log (the second is a partial capture) |
| [`all_stack_deletion.png`](screenshots/all_stack_deletion.png) | Output of `delete.sh` |

</details>

### 7.3 Second deployment (18 December 2026)

The deployment was repeated three days later to check reproducibility and to close evidence gaps from the first run. All 18 captures are in [`screenshots/second-deployment/`](screenshots/second-deployment/).

| Measure | Run 1 (15 Dec) | Run 2 (18 Dec) |
|---|---|---|
| Network stack created | 14:30:13 | 00:13:32 |
| Application stack created | 14:32:48 | 00:16:37 |
| Application stack complete | 14:36:21 | 00:20:08 |
| Application stack duration | 3 min 33 s | 3 min 31 s |
| Page uploaded to S3 | 14:36:54 | 00:20:14 |
| Start to published page | 6 min 41 s | 6 min 42 s |
| Resources (network + application) | 21 + 17 | 21 + 17 |
| Application stack events | 58 | 58 |
| Healthy targets | 4 of 4 | 4 of 4 |
| Servers per zone, public IPs | 2 and 2, none | 2 and 2, none |

Only the resource identifiers changed. The second run's servers were `i-0a024d96dbd7803d2` and `i-02bc26106d1b5c82b` (`10.0.2.90`, `10.0.2.38`, `us-east-1a`), and `i-0b3235f80552fb058` and `i-07644792ae04f11d5` (`10.0.3.160`, `10.0.3.196`, `us-east-1b`).

**What this run added**

| Gap in the first run | Evidence now available |
|---|---|
| Load balancer URL not shown in a browser | Browser on the load balancer hostname, page reads "Served by i-0a024d96dbd7803d2 in us-east-1a" |
| Instance type, image and disk verified from templates only | Session on a private server: `t2.micro`, Ubuntu 22.04.5 LTS, 9.6 GB root file system, NGINX active |
| Outputs and date/time in separate screenshots | Outputs tab of each stack with both stacks' created times in the same view |
| Private server never reached | Session on `ubuntu@ip-10-0-2-90` (private subnet, no public IP) |

<img src="screenshots/second-deployment/ssh_hop_into_bastion.png" alt="Session on the private web server 10.0.2.90" width="900">

The capture shows the private server prompt, not the command that performed the hop. The web servers have no public IP and accept SSH only from `Bastion-SG`, so a session on `10.0.2.90` could only have been opened through the bastion host.

<img src="screenshots/second-deployment/link_from_loadbalancer.png" alt="Browser on the load balancer URL showing the serving instance" width="760">

<img src="screenshots/second-deployment/udagram_network_output.png" alt="Network stack Outputs tab with created times" width="900">

<img src="screenshots/second-deployment/udagram_app_output.png" alt="Application stack Outputs tab with created times" width="900">

<p>
  <img src="screenshots/second-deployment/loadbalancer_link.png" alt="EC2 console: the load balancer" width="450">
  <img src="screenshots/second-deployment/s3a.png" alt="S3 object URL opened in a browser" width="440">
</p>

<details>
<summary>All 18 screenshots of the second deployment</summary>

| File | Shows |
|---|---|
| [`verify.png`](screenshots/second-deployment/verify.png) | Stack outputs read into shell variables |
| [`stacks_info.png`](screenshots/second-deployment/stacks_info.png) | Stack list with created times |
| [`udagram_network_stack_info.png`](screenshots/second-deployment/udagram_network_stack_info.png), [`udagram_stack_info.png`](screenshots/second-deployment/udagram_stack_info.png) | Network and application stack overviews |
| [`udagram_network_resources.png`](screenshots/second-deployment/udagram_network_resources.png), [`udagram_app_resources.png`](screenshots/second-deployment/udagram_app_resources.png) | The 21 network and 17 application resources |
| [`udagram_network_output.png`](screenshots/second-deployment/udagram_network_output.png), [`udagram_app_output.png`](screenshots/second-deployment/udagram_app_output.png) | Outputs tabs with created times |
| [`outputs.png`](screenshots/second-deployment/outputs.png) | CLI output tables of both stacks |
| [`udagram_app_event_timestamp.png`](screenshots/second-deployment/udagram_app_event_timestamp.png) | Application stack events, complete at 00:20:08 |
| [`region_table.png`](screenshots/second-deployment/region_table.png), [`servers.png`](screenshots/second-deployment/servers.png) | Four servers with private IPs and no public IPs |
| [`target_health.png`](screenshots/second-deployment/target_health.png) | 4 targets healthy |
| [`loadbalancer_link.png`](screenshots/second-deployment/loadbalancer_link.png) | EC2 console view of the load balancer (an identical second copy was omitted) |
| [`link_from_loadbalancer.png`](screenshots/second-deployment/link_from_loadbalancer.png) | Browser on the load balancer URL |
| [`s3a.png`](screenshots/second-deployment/s3a.png), [`s3b.png`](screenshots/second-deployment/s3b.png) | S3 object URL in a browser, and the bucket contents |
| [`ssh_hop_into_bastion.png`](screenshots/second-deployment/ssh_hop_into_bastion.png) | Session on the private server `10.0.2.90` |

</details>

> The teardown of the second deployment is not captured. Delete any running environment with `./delete.sh -y` so that hourly charges stop.

> **Privacy note.** Several screenshots show the AWS account number and public addresses. Blur or crop them before sharing this repository publicly.

---

## 8. Configuration reference

### 8.1 Application stack parameters (`udagram-parameters.json`)

| Parameter | Default | Purpose |
|---|---|---|
| `EnvironmentName` | `Udagram` | Prefix for names and exports. Must match the network stack |
| `InstanceType` | `t2.micro` | One of `t2.micro`, `t2.small`, `t3.micro`, `t3.small` |
| `VolumeSize` | `10` | Root disk in GB (10 to 100) |
| `WebServerCount` | `4` | Min, max and desired size of the Auto Scaling Group (1 to 6) |
| `KeyName` | `udagram-key` | EC2 key pair for SSH |
| `SSHLocation` | auto-detected `/32` | The only address allowed to SSH to the bastion |
| `EnableCloudFront` | `true` | `false` skips the CloudFront distribution |
| `ExistingInstanceProfileName` | empty | Reuse an existing instance profile instead of creating the role |
| `LatestUbuntuAmiId` | Canonical SSM path for 22.04 | Resolved to the current AMI in the region |

### 8.2 Network stack parameters (`network-parameters.json`)

| Parameter | Value |
|---|---|
| `EnvironmentName` | `Udagram` |
| `VpcCIDR` | `10.0.0.0/16` |
| `PublicSubnet1CIDR`, `PublicSubnet2CIDR` | `10.0.0.0/24`, `10.0.1.0/24` |
| `PrivateSubnet1CIDR`, `PrivateSubnet2CIDR` | `10.0.2.0/24`, `10.0.3.0/24` |

### 8.3 Outputs of the application stack

| Output | Description |
|---|---|
| `Website` | `http://` plus the load balancer DNS name (exported as `Udagram-APP-URL`) |
| `LoadBalancerDNSName` | Load balancer DNS name |
| `StaticBucketName` | S3 bucket holding the static content |
| `CloudFrontURL` | `https://` plus the CloudFront domain |
| `BastionPublicIP` | Public IP of the bastion host |
| `WebServerSecurityGroup` | Security group ID of the web servers |

### 8.4 Scripts

| Script | Action | Safety features |
|---|---|---|
| `preflight.sh` | Read-only checks before spending money | Only an identity failure is fatal |
| `create-keypair.sh` | Creates the key pair and saves the key with mode 400 | Skips if the key pair exists |
| `create.sh` | Preflight, key pair, both stacks, upload, smoke test | Resumes stacks in progress, stops on `ROLLBACK_COMPLETE` |
| `update.sh` | Updates one or both stacks, re-uploads the page | Treats "no changes" as success, validates its argument |
| `delete.sh` | Empties the bucket, deletes both stacks | Asks for confirmation, deletes in dependency order |

---

## 9. Testing and validation

| Layer | Check | Result |
|---|---|---|
| Static | `cfn-lint` 1.63.0 on `network.yml` and `udagram.yml` | No findings |
| Static | `shellcheck` and `bash -n` on all scripts | Clean |
| Dry run | Scripts run against a stubbed AWS CLI (call order, IP substitution, resume, "no updates") | Behaved as designed |
| Pre-deployment | `preflight.sh`: identity, 6 zones, `t2.micro` offered, 0 Elastic IPs, 1 VPC | All checks OK |
| Live | Both stacks `CREATE_COMPLETE` | Pass |
| Live | Page through the load balancer, 8 requests to `/server.txt` | 4 instances, both zones |
| Live | Target group health | 4 of 4 healthy |
| Live | Servers have private IPs only, 2 per zone | Pass |
| Live | S3 object and CloudFront over HTTP | `200 OK` and `HTTP/2 200` |
| Live | Bastion SSH session | Pass |
| Live | Load balancer URL in a browser (second deployment) | Page and serving instance shown |
| Live | Session on a private server: private IP, Ubuntu 22.04.5, 9.6 GB root, NGINX, `t2.micro` | Pass |
| Live | S3 object URL in a browser without credentials | Pass |
| Live | Second, independent deployment | Same result: 38 resources, 4 of 4 healthy, no public IPs |
| Lifecycle | `delete.sh` removes the bucket content and both stacks | Pass |

Not tested: failure injection (terminating a server or a zone), load testing, negative security tests (SSH refused from other addresses). The private server capture shows its prompt but not the command that performed the hop; that is inferred from the security group rules.

---

## 10. Design decisions

| Decision | Reason |
|---|---|
| Two stacks joined by exports | The network can change independently, and CloudFormation guarantees the delete order |
| One NAT gateway per zone | An outage in one zone does not remove outbound access for the other |
| Security groups reference each other | Rules stay valid when addresses change and express intent |
| Separate `SecurityGroupIngress` resources | Avoids a circular dependency between the groups |
| Public-read through a bucket policy | New buckets disable ACLs, so a policy is the supported method |
| NGINX started only after content sync | The load balancer never sees the default welcome page |
| Image resolved from an SSM parameter | No hard-coded, region-specific AMI IDs |
| Rolling update policy on the group | Launch Template changes replace servers without downtime |
| Optional parameters for IAM and CloudFront | The same templates run in accounts with restricted permissions |

### Defects found in the first draft and fixed

| First draft | Final solution |
|---|---|
| Legacy Launch Configuration, `t3.small`, region-specific AMI | Launch Template, `t2.micro`, AMI from SSM |
| 10 GB attached as an extra volume | 10 GB gp3 root volume on `/dev/sda1` |
| Content read from an external bucket | Own public-read bucket created and filled by the stack |
| IAM wildcard action on a wildcard resource | Role limited to one bucket |
| Web servers open on port 80 to the internet | Port 80 only from the load balancer group |
| Placeholder parameter file | Nine validated parameters |
| Apache | NGINX |
| `update.sh` with a missing line continuation | Rewritten with argument validation |
| `delete.sh` could not remove a non-empty bucket | Empties the bucket first |
| No CloudFront or bastion | Both implemented as the standout features |

---

## 11. Cost and cleanup

Several resources bill by the hour while they exist: **two NAT gateways** (and their Elastic IPs), the **Application Load Balancer**, **four web servers plus the bastion host**. CloudFront and S3 add small usage charges. Delete the environment as soon as you have your evidence:

```bash
./delete.sh -y
```

Then confirm nothing is left:

```bash
aws cloudformation describe-stacks --stack-name udagram-app     --region ${AWS_REGION:-us-east-1}   # "does not exist"
aws cloudformation describe-stacks --stack-name udagram-network --region ${AWS_REGION:-us-east-1}   # "does not exist"
aws ec2 describe-nat-gateways --region ${AWS_REGION:-us-east-1} --filter Name=state,Values=available,pending --query "NatGateways[].NatGatewayId"
```

Temporary credentials expire. Check that they are still valid before running the teardown, and re-export fresh ones if not.

---

## 12. Limitations and next steps

| Limitation | Recommended next step |
|---|---|
| The load balancer serves HTTP only | Add a domain and an AWS Certificate Manager certificate, then an HTTPS listener |
| The bucket is public by requirement | Use a private bucket with CloudFront Origin Access Control |
| The key is copied to the bastion in Option B | Use `ProxyJump` or AWS Systems Manager Session Manager |
| Fixed capacity of four servers | Add scaling policies and CloudWatch alarms |
| Failover is by design but untested | Terminate a server and a zone to prove recovery |
| Single region | Add a second region or a disaster recovery plan |
| Static page only, no database or user data | Add an application tier and a data store |
| CloudFront may serve a cached page after a change | Add an invalidation step to `update.sh`, or version file names |
| No WAF, flow logs or monitoring | Add AWS WAF, VPC flow logs and alarms |

---

## 13. Troubleshooting

| Symptom | Likely cause and fix |
|---|---|
| `ExpiredToken` or `Unable to locate credentials` | Session ended or variables missing. Re-export all three values, then re-run `./create.sh` (it resumes) or `./delete.sh` |
| `iam:CreateRole` or `iam:PassRole` denied | Set `ExistingInstanceProfileName`, delete the failed stack and retry |
| `cloudfront:CreateDistribution` denied | Set `EnableCloudFront` to `"false"` |
| `StaticBucketPolicy` fails (`BlockPublicPolicy`) | Account-level S3 Block Public Access is on. Ask an administrator or use another account |
| `AddressLimitExceeded` or `VpcLimitExceeded` | Release unused Elastic IPs or VPCs, or switch region |
| `t2.micro` unavailable | Retry later, change region, or use `t3.micro` |
| Stack in `ROLLBACK_COMPLETE` | Show failed events (below), run `./delete.sh -y`, fix the cause, retry |
| 502 or 503 right after deployment | Servers are still bootstrapping. Wait 3 to 5 minutes |
| 403 or unhealthy targets | `index.html` is not in the bucket. Check `aws s3 ls s3://<bucket>/`, then `./update.sh app` |
| SSH to the bastion times out | Your public IP changed. Restore the placeholder in `SSHLocation` or set the new IP, then `./update.sh app` |
| `Permission denied (publickey)` | Use user `ubuntu` and `chmod 400 udagram-key.pem` |
| Windows `bad interpreter` or `\r` errors | In WSL: `sed -i 's/\r$//' *.sh` |

Show why a stack failed:

```bash
aws cloudformation describe-stack-events --stack-name udagram-app --region ${AWS_REGION:-us-east-1} \
  --query "StackEvents[?contains(ResourceStatus,'FAILED')].[LogicalResourceId,ResourceStatusReason]" --output table
```

Web server logs: `/var/log/cloud-init-output.log`.

---

## 14. Documentation index

| Document | Purpose |
|---|---|
| [`README.md`](README.md) | This overview: architecture, usage, results |
| [`RUNBOOK.md`](RUNBOOK.md) | Reproducible end-to-end guide for temporary or federated credentials, with variants and troubleshooting |
| [`EVIDENCE.md`](EVIDENCE.md) | Verification output and the screenshot index |
| [`docs/Udagram_IaC_Project_Report.pdf`](docs/Udagram_IaC_Project_Report.pdf) | Full project report (about 68 pages, 48 figures, 27 tables) |
| [`docs/data-flow-diagram.png`](docs/data-flow-diagram.png) | Static copy of the data flow diagram |

---

**Author:** Edward Amankwah. Built for the Udacity Infrastructure as Code activity. Feedback and improvements are welcome.
