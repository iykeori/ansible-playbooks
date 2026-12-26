#!/bin/bash
# Runs once, at the first boot of the Ansible control server.
set -euo pipefail

# 1. Install Ansible (Amazon Linux 2023 package)
dnf install -y ansible-core

# 2. Make this server's own SSH key. The private half never leaves this machine.
install -d -m 700 -o ec2-user -g ec2-user /home/ec2-user/.ssh
sudo -u ec2-user ssh-keygen -t ed25519 -N "" -C "ansible-control" -f /home/ec2-user/.ssh/id_ed25519

# 3. Publish the PUBLIC half, so the web servers can trust it
aws ssm put-parameter --region ${region} --name "${key_param}" --type String --overwrite \
  --value "$(cat /home/ec2-user/.ssh/id_ed25519.pub)"

# 4. Download the playbook, ansible.cfg and the inventory Terraform wrote
sudo -u ec2-user aws s3 sync "s3://${app_bucket}/ansible/" /home/ec2-user/ansible/ --region ${region}

echo "Ansible server ready: cd ~/ansible && ansible webservers -m ping"
