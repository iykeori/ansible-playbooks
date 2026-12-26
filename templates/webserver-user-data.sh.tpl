#!/bin/bash
# Runs once, at the first boot of each web server.
# Its only job: trust the Ansible server's SSH key. Ansible installs everything else.

# Wait (up to 15 minutes) for the Ansible server to publish its public key
KEY=""
for i in $(seq 1 90); do
  KEY=$(aws ssm get-parameter --region ${region} --name "${key_param}" \
        --query Parameter.Value --output text 2>/dev/null)
  if [ -n "$KEY" ] && [ "$KEY" != "pending" ]; then
    break
  fi
  echo "Waiting for the Ansible public key ($i/90)..."
  sleep 10
done

if [ -z "$KEY" ] || [ "$KEY" = "pending" ]; then
  echo "ERROR: no Ansible public key after 15 minutes" >&2
  exit 1
fi

# Let the Ansible server log in as ec2-user
install -d -m 700 -o ec2-user -g ec2-user /home/ec2-user/.ssh
echo "$KEY" >> /home/ec2-user/.ssh/authorized_keys
chown ec2-user:ec2-user /home/ec2-user/.ssh/authorized_keys
chmod 600 /home/ec2-user/.ssh/authorized_keys
echo "Ansible public key installed"
