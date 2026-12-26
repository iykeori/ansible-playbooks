# Project 9: a website on two private servers, with Terraform and Ansible

Terraform builds the servers and network. Ansible then installs the website on both servers with one command. The servers have no public address: visitors arrive through an HTTPS load balancer, and you connect through a private AWS endpoint.

**In plain words:** Terraform builds the shop, the rooms and the front door. Ansible is the foreman, who sets up both web servers from the same checklist so that they match.

**Status:** deployed and confirmed working on 18 December 2026, then destroyed to stop the cost. The real output is in [How it went live](#how-it-went-live). One setting changed after that run: see [What was changed after the run](#what-was-changed-after-the-run).

## Architecture

```mermaid
flowchart LR
  user([Visitor]) -->|HTTPS| alb[Application Load Balancer<br/>public subnets, 80 redirects to 443]
  alb --> w1[Web server 1, AZ 1]
  alb --> w2[Web server 2, AZ 2]
  you([You]) --> eice[EC2 Instance Connect Endpoint] --> ctl[Ansible server]
  ctl -->|SSH, playbook| w1 & w2
  s3[(S3: site zip, playbook)] --> ctl & w1 & w2
```

### How the Ansible server gets access

1. At first boot it creates its own SSH key.
2. It writes only the **public** key to an SSM parameter.
3. Each web server waits for that parameter, then trusts the key.

The private key never leaves the Ansible server, and you never copy one by hand.

## Words used here

| Word | Meaning |
|---|---|
| Terraform | A tool that builds cloud resources from code files. `apply` builds, `destroy` removes |
| Terraform state | The file where Terraform remembers what it built. It is kept in an S3 bucket, and a DynamoDB table stops two runs at once |
| Ansible, playbook | Ansible sets up servers over SSH. A playbook is its checklist of steps |
| Inventory | The list of servers that Ansible manages |
| Load balancer | The public front door. It spreads visitors across healthy servers |
| Private subnet | A part of the network that the internet can't reach directly |
| EC2 Instance Connect Endpoint | A private way in to servers that have no public address |
| SSM parameter | A small value kept in AWS. Here it holds the public key |

## Before you start

- The code: `git clone https://github.com/iykeori/ansible-playbooks.git`, then `cd ansible-playbooks`
- Terraform 1.x, AWS CLI v2 and an AWS CLI profile
- A public Route 53 hosted zone for your domain
- An S3 bucket and DynamoDB table for Terraform state ([commands below](#create-the-state-bucket-once))
- Your static website as a zip at `app/jupiter.zip`. The zip must hold a folder named `jupiter/` with `index.html` directly inside it. The repo includes a one-page example, so you can try it as it is

You don't need Ansible on your computer. It runs on the Ansible server.

> **Cost:** the NAT gateway (about $1 a day), load balancer (about $0.55 a day) and three EC2 instances are billed by the hour. Destroy the stack when you finish testing.

## Change these values

| File | Change |
|---|---|
| `main.tf`, `backend "s3"` block | `bucket` and `profile`. Also `dynamodb_table`, if yours has another name |
| `terraform.tfvars` | `aws_profile`, `domain_name` (your hosted zone) and `record_name` (the subdomain, `ansible` by default) |

To use another zip name, set `app_name` in `terraform.tfvars`. The zip and the folder inside it must both use that name. Everything runs in `us-east-1`.

### Create the state bucket once

Skip this if you already have one.

```bash
aws s3api create-bucket --bucket <your-state-bucket>
aws s3api put-bucket-versioning --bucket <your-state-bucket> \
  --versioning-configuration Status=Enabled
aws dynamodb create-table --table-name terraform-state-lock \
  --attribute-definitions AttributeName=LockID,AttributeType=S \
  --key-schema AttributeName=LockID,KeyType=HASH \
  --billing-mode PAY_PER_REQUEST
```

## Deploy

**1. Build the infrastructure** (49 resources):

```bash
export AWS_PROFILE=<your-profile> AWS_REGION=us-east-1 AWS_PAGER=""
terraform init
terraform plan
terraform apply
```

The site returns 503 until step 3, because the web servers have nothing installed yet.

**2. Wait about 3 minutes** for the servers to start, then connect to the Ansible server:

```bash
$(terraform output -raw connect_to_ansible_server)
```

**3. On the Ansible server, install the website:**

```bash
cd ~/ansible
ansible webservers -m ping              # both answer "pong"
ansible-playbook deploy-website.yml     # changed=8 on each server
ansible-playbook deploy-website.yml     # changed=0: nothing left to do
exit
```

## Check that it works

```bash
curl -sI https://ansible.<domain> | head -1          # HTTP/2 200
curl -sI http://ansible.<domain> | grep -i location  # redirects to https
```

## Update the website

1. Replace `app/jupiter.zip`.
2. Run `terraform apply` to upload it.
3. Connect to the Ansible server and run the playbook again. Both servers update together.

## How it went live

These are the steps followed, with the real output from the terminal. `...` marks trimmed lines, and `<hidden>` replaces account details.

**1. Built the servers and network.**

```text
$ terraform apply
Apply complete! Resources: 49 added, 0 changed, 0 destroyed.
...
website_url = "https://ansible.iykeori.com"
```

**2. Connected to the Ansible server and reached both web servers.** The start-up scripts had installed Ansible, downloaded the files and shared the key.

```text
$ ansible --version | head -1
ansible [core 2.15.3]

$ ansible webservers -m ping
web-az1 | SUCCESS => {
    "changed": false,
    "ping": "pong"
}
web-az2 | SUCCESS => {
    "changed": false,
    "ping": "pong"
}
```

**3. Installed the website on both servers.**

```text
$ ansible-playbook deploy-website.yml
PLAY RECAP ************************************************************************************
web-az1                    : ok=11   changed=8    unreachable=0    failed=0    skipped=0    rescued=0    ignored=0   
web-az2                    : ok=11   changed=8    unreachable=0    failed=0    skipped=0    rescued=0    ignored=0   
```

**4. Ran the same playbook again.** Nothing changed, so it is safe to repeat.

```text
$ ansible-playbook deploy-website.yml
PLAY RECAP ************************************************************************************
web-az1                    : ok=8    changed=0    unreachable=0    failed=0    skipped=3    rescued=0    ignored=0   
web-az2                    : ok=8    changed=0    unreachable=0    failed=0    skipped=3    rescued=0    ignored=0   
```

**5. Checked the site and the load balancer.**

```text
$ curl -sI https://ansible.iykeori.com | head -1
HTTP/2 200 

$ curl -sI http://ansible.iykeori.com | grep -iE "^HTTP|^location"
HTTP/1.1 301 Moved Permanently
Location: https://ansible.iykeori.com:443/

$ curl -s https://ansible.iykeori.com | grep -o "<title>.*</title>"
<title>Jupiter | Deployed with Terraform + Ansible</title>

$ aws elbv2 describe-target-health ...
    "healthy",
    "healthy"
```

**6. Destroyed it, then checked that nothing was left.** The output of `terraform destroy` wasn't saved. These checks list running instances, load balancers and NAT gateways.

```text
$ aws ec2 describe-instances --filters Name=tag:Project,Values=ansible Name=instance-state-name,Values=running --query 'Reservations[].Instances[].InstanceId'
[]
$ aws elbv2 describe-load-balancers --query 'LoadBalancers[].LoadBalancerName'
[]
$ aws ec2 describe-nat-gateways --filter Name=state,Values=available --query 'NatGateways[].NatGatewayId'
[]
```

### Problems found in review and fixed before the first run

| Problem | Fix |
|---|---|
| The web servers had no permission to download the site | Added an IAM role limited to the `app/` files and the shared key |
| Connecting the servers meant pasting a private key by hand | The Ansible server makes its own key and shares only the public half |
| The playbook repeated work on every run and left old files behind | Rewrote those tasks. The second run now reports `changed=0` |
| Half of the build was done by hand in the AWS console | Servers, load balancer, certificate and DNS are now in Terraform |

## Change the playbook

1. Edit `ansible/deploy-website.yml` and run `terraform apply` to upload it.
2. On the Ansible server, download it and run it:

```bash
cd ~/ansible
aws s3 sync "s3://$(grep app_bucket inventory.ini | cut -d= -f2)/ansible/" .
ansible-playbook deploy-website.yml
```

## Move to a newer image

This replaces all three servers and resets the shared SSH key, so the site is down until you run the playbook again:

```bash
terraform apply \
  -replace=aws_ssm_parameter.ansible_public_key \
  -replace=aws_instance.web_az1 \
  -replace=aws_instance.web_az2 \
  -replace=aws_instance.ansible
```

Then wait about 3 minutes and repeat steps 2 and 3 of [Deploy](#deploy).

## What was changed after the run

The output above is from the real run. These later changes are in this folder but **haven't been run on AWS yet**:

| Change | Why | Checked so far |
|---|---|---|
| Servers keep the image they were built with (`ignore_changes = [ami]` in `ec2.tf`) | Without it, a new Amazon Linux release made the next `terraform apply` replace all three servers | Tested in a simulated AWS: 3 servers replaced before the change, none after |
| The steps under [Move to a newer image](#move-to-a-newer-image) | You need a way to change the image on purpose | The command worked in the same simulation |

## Destroy

```bash
terraform destroy    # also deletes the S3 bucket and its files
```

## If something goes wrong

| What you see | Cause and fix |
|---|---|
| `ansible` command not found, or `~/ansible` is missing | The server is still starting. Wait, then check `/var/log/cloud-init-output.log` |
| `ping` returns `Permission denied` | A web server hasn't picked up the key yet. Wait a minute and retry. If it still fails, replace that server: `terraform apply -replace=aws_instance.web_az1` (or `web_az2`). Then, on the Ansible server, download the new inventory with the command under [Change the playbook](#change-the-playbook) |
| You need to look inside a web server | On the Ansible server, find its IP address in `inventory.ini`, then run `ssh ec2-user@<ip>` |
| `Unable to locate credentials` during the playbook | The web server's IAM role is missing. Run `terraform apply` again |
| `The config profile could not be found` on the server | Expected if you add `--profile`. Servers use their IAM role, so leave it out |

## Known limits

- Servers keep the Amazon Linux image they were built with, so a new release never replaces them by surprise. [Move to a newer image](#move-to-a-newer-image) when you choose to.
- Running the playbook is a manual step. A pipeline could trigger it.
- The inventory is a fixed list written by Terraform. Use the `aws_ec2` inventory plugin if servers come and go.
- There are no alarms on the load balancer or servers.

## Files

| File | Purpose |
|---|---|
| `main.tf` | Network, security groups, connect endpoint, state settings |
| `ec2.tf`, `templates/` | The three servers, their startup scripts and the inventory |
| `alb.tf`, `dns.tf` | Load balancer, certificate, DNS |
| `terraform.tfvars`, `outputs.tf` | Your settings, and the website address and connect command |
| `s3.tf`, `iam.tf` | File storage and permissions |
| `ansible/deploy-website.yml` | The playbook |
| `app/jupiter.zip` | Your website |
