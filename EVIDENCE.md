# Evidence: Udagram deployment (Edward Amankwah)

Region: **US East (N. Virginia), `us-east-1`**  |  Stacks: `udagram-network`, `udagram-app`  |  Captured: **15 December 2026** (first deployment) and **18 December 2026** (second deployment)

## 1. Status

The environment was deployed twice and verified each time. The **first** deployment was deleted with `delete.sh` (see `screenshots/all_stack_deletion.png`), so its URLs below **no longer resolve**. The **second** deployment (section 7) reproduced the result and closed several evidence gaps; its teardown is not captured, so delete any running environment with `./delete.sh -y`. The screenshots and command output in this file are the record.

| What | Value at the time of verification |
|---|---|
| Application (Load Balancer), the `Website` output | `http://udagra-WebAp-2sK1lsfWNuTm-119831523.us-east-1.elb.amazonaws.com` |
| Static content through CloudFront | `https://d3mm77h8dbgjk8.cloudfront.net` |
| S3 bucket | `udagram-app-staticbucket-opfdu7fjv2l2` |
| Bastion host | `32.202.6.12` (private address `10.0.0.193`) |

## 2. Timeline (console times are UTC-06:00)

| Time | Event |
|---|---|
| 14:30:13 | `udagram-network` creation started |
| 14:32:48 | `udagram-app` creation started |
| 14:34:11 | Bastion host finished first boot |
| 14:36:21 | `udagram-app` `CREATE_COMPLETE` (3 min 33 s, 58 events) |
| 14:36:54 | `index.html` uploaded to S3 (6 min 41 s after the start) |

## 3. Verification output

**Deployment summary printed by `create.sh`**

```
================ Udagram deployed ================
Website (ALB)  : http://udagra-WebAp-2sK1lsfWNuTm-119831523.us-east-1.elb.amazonaws.com
CloudFront URL : https://d3mm77h8dbgjk8.cloudfront.net
S3 bucket      : udagram-app-staticbucket-opfdu7fjv2l2
Bastion host IP: 32.202.6.12
```

**Load balancing across four servers in two Availability Zones (8 requests)**

```
Served by i-0ee791f8a43be3272 in us-east-1a
Served by i-0a9ae4eb6d198b3dd in us-east-1a
Served by i-03ef9640012ac3002 in us-east-1b
Served by i-03ef9640012ac3002 in us-east-1b
Served by i-03ef9640012ac3002 in us-east-1b
Served by i-03ef9640012ac3002 in us-east-1b
Served by i-0ee791f8a43be3272 in us-east-1a
Served by i-0f853d89456e4eb1a in us-east-1b
```

**Servers are private (no public IP), two per zone**

```
i-0a9ae4eb6d198b3dd | 10.0.2.245 | None | us-east-1a
i-0ee791f8a43be3272 | 10.0.2.242 | None | us-east-1a
i-0f853d89456e4eb1a | 10.0.3.82  | None | us-east-1b
i-03ef9640012ac3002 | 10.0.3.130 | None | us-east-1b
```

**CloudFront, public S3 object and target group health**

```
$ curl -sI https://d3mm77h8dbgjk8.cloudfront.net | head -n 1
HTTP/2 200
$ curl -sI https://udagram-app-staticbucket-opfdu7fjv2l2.s3.us-east-1.amazonaws.com/index.html | head -n 1
HTTP/1.1 200 OK

i-0a9ae4eb6d198b3dd | healthy
i-0f853d89456e4eb1a | healthy
i-0ee791f8a43be3272 | healthy
i-03ef9640012ac3002 | healthy
```

## 4. Requirements demonstrated

| Requirement | Evidence |
|---|---|
| 4 servers, 2 per private subnet and zone | Instance inventory and target health |
| No public addresses on the web servers | `PublicIpAddress` is `None` for all four |
| Application behind an Application Load Balancer | Page returned, 4 of 4 targets healthy |
| Static content pulled from S3 onto the servers | Servers return the uploaded page and `server.txt` |
| Public-read S3 bucket | `HTTP/1.1 200 OK` for the object URL |
| CloudFront distribution (standout) | `HTTP/2 200`, distribution `E1PX4MJWB20RVQ` enabled |
| Bastion host (standout) | SSH session opened, Ubuntu 22.04.5 LTS |
| Output `Website` with `http://` and the load balancer DNS name | Outputs tab and CLI output |
| Scripted create and delete | Deployment summary and deletion output |

## 5. Screenshot index

All 26 files are in [`screenshots/`](screenshots/).

| Screenshot | Shows |
|---|---|
| [`udagram_deployed.png`](screenshots/udagram_deployed.png) | Deployment summary from `create.sh` |
| [`stact_description.png`](screenshots/stact_description.png) | Stack outputs read into shell variables |
| [`stack_completions.png`](screenshots/stack_completions.png), [`stack_completions2.png`](screenshots/stack_completions2.png) | Both stacks `CREATE_COMPLETE`, with created times 14:30:13 and 14:32:48 |
| [`udagram_app_events.png`](screenshots/udagram_app_events.png) | Application stack events, completing at 14:36:21 |
| [`udagram_network.png`](screenshots/udagram_network.png) | Network stack overview |
| [`udagram_network_res1.png`](screenshots/udagram_network_res1.png), [`udagram_network_res2.png`](screenshots/udagram_network_res2.png) | The 21 network resources |
| [`udagram_network_output.png`](screenshots/udagram_network_output.png) | Network outputs and export names |
| [`udagram_app_res1.png`](screenshots/udagram_app_res1.png), [`udagram_app_res2.png`](screenshots/udagram_app_res2.png) | The 17 application resources |
| [`udagram_app_output.png`](screenshots/udagram_app_output.png), [`resource_output.png`](screenshots/resource_output.png) | The 6 application outputs (CLI and console) |
| [`instance_description.png`](screenshots/instance_description.png) | The four running web servers |
| [`availability_zones_served.png`](screenshots/availability_zones_served.png) | Load balancer page and eight `server.txt` responses |
| [`target_health.png`](screenshots/target_health.png), [`target_heath_description.png`](screenshots/target_heath_description.png) | Target group health, plus CloudFront and S3 status lines |
| [`s3_content.png`](screenshots/s3_content.png), [`s3_with_index_file.png`](screenshots/s3_with_index_file.png) | S3 bucket and `index.html` properties |
| [`cloudfront_distribution.png`](screenshots/cloudfront_distribution.png), [`cloudfront_distribution0.png`](screenshots/cloudfront_distribution0.png) | CloudFront distribution settings and list |
| [`website_output.png`](screenshots/website_output.png) | Browser view of the page through CloudFront |
| [`bastion_host_ssh.png`](screenshots/bastion_host_ssh.png) | SSH session on the bastion host |
| [`bastion_host_logs.png`](screenshots/bastion_host_logs.png), [`bastion_host_log.png`](screenshots/bastion_host_log.png) | Bastion cloud-init log (the second is a partial capture of the same output) |
| [`all_stack_deletion.png`](screenshots/all_stack_deletion.png) | Output of `delete.sh`: bucket emptied, both stacks deleted |

## 6. Notes and caveats

- The browser screenshot was taken at the **CloudFront** address (it shows the static content message). The load balancer path is evidenced by the command line output above.
- Settings still verified from the templates rather than from a live view: the IAM statements and the exact security group rules. The instance type, image and root disk were confirmed from inside a web server in the second deployment.
- Not captured: failure injection, negative security tests, the teardown of the second deployment, and the `ssh` command that performed the hop to the private server (the private server session itself is captured and could only have been opened through the bastion).
- Several screenshots show the AWS account number and public addresses. Blur or crop them before sharing publicly.
- Console times use UTC-06:00 and instance logs use UTC, so convert before comparing them.

## 7. Second deployment (18 December 2026)

All 18 captures are in [`screenshots/second-deployment/`](screenshots/second-deployment/). (`loadbalancer_link2.png` was a byte-identical copy of `loadbalancer_link.png` and was omitted.)

### 7.1 Values at the time of verification

| What | Value |
|---|---|
| Application (Load Balancer), the `Website` output | `http://udagra-WebAp-FtQPkDrzpyI2-586077700.us-east-1.elb.amazonaws.com` |
| CloudFront | `https://d3lmc359mqhx5e.cloudfront.net` |
| S3 bucket | `udagram-app-staticbucket-um09rwyl6xjj` |
| Bastion host public IP | `34.201.36.3` |
| Web server security group | `sg-02de1da6151d29112` |

### 7.2 Timeline compared with the first deployment (UTC-06:00)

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

### 7.3 Servers (private, two per zone, all healthy)

```
i-0b3235f80552fb058 | 10.0.3.160 | None | us-east-1b | healthy
i-07644792ae04f11d5 | 10.0.3.196 | None | us-east-1b | healthy
i-0a024d96dbd7803d2 | 10.0.2.90  | None | us-east-1a | healthy
i-02bc26106d1b5c82b | 10.0.2.38  | None | us-east-1a | healthy
```

### 7.4 Session on a private server (`ssh_hop_into_bastion.png`)

```
ubuntu@ip-10-0-2-90:~$ hostname -I
10.0.2.90
Description:    Ubuntu 22.04.5 LTS
/dev/root       9.6G  2.3G  7.3G  24% /
Served by i-0a024d96dbd7803d2 in us-east-1a
Active: active (running) since Fri 2026-12-18 06:21:03 UTC
t2.micro
```

The root file system of 9.6 GB is what a 10 GB volume shows once formatted. The bastion host, which uses the default image size, showed 7.6 GB in the first deployment.

### 7.5 What these captures prove

| Evidence | Capture |
|---|---|
| Load balancer URL in a browser, page names the serving instance and zone | `link_from_loadbalancer.png` |
| Load balancer is Active, internet-facing, two Availability Zones | `loadbalancer_link.png` |
| Private server reached; instance type, image, disk and NGINX confirmed | `ssh_hop_into_bastion.png` |
| S3 object opens in a browser without credentials | `s3a.png`, `s3b.png` |
| Outputs of each stack shown together with both stacks' created times | `udagram_network_output.png` (11 outputs), `udagram_app_output.png` (6 outputs) |
| All 21 network and 17 application resources `CREATE_COMPLETE` | `udagram_network_resources.png`, `udagram_app_resources.png` |
| Stack events end at `CREATE_COMPLETE` 00:20:08 (58 events) | `udagram_app_event_timestamp.png` |
| 4 of 4 targets healthy, no public IPs on the servers | `target_health.png`, `region_table.png`, `servers.png` |
| Stack list, overviews and command output | `stacks_info.png`, `udagram_stack_info.png`, `udagram_network_stack_info.png`, `verify.png`, `outputs.png` |

See [`docs/Udagram_IaC_Project_Report.docx`](docs/Udagram_IaC_Project_Report.docx) for the full analysis.
