# =============================================================================
# EC2 INSTANCES: 2 web servers (one per AZ) + 1 Ansible control server
# All three sit in private subnets: no public IPs, no SSH from the internet.
# =============================================================================

# Always the latest Amazon Linux 2023 image, published by AWS
data "aws_ssm_parameter" "al2023_ami" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
}

locals {
  # Same boot script for both web servers
  web_user_data = templatefile("${path.module}/templates/webserver-user-data.sh.tpl", {
    region    = var.region
    key_param = aws_ssm_parameter.ansible_public_key.name
  })
}


# --- Web servers ---------------------------------------------------------------

resource "aws_instance" "web_az1" {
  ami                    = data.aws_ssm_parameter.al2023_ami.value
  instance_type          = var.instance_type
  subnet_id              = aws_subnet.private_app_subnet_az1.id
  vpc_security_group_ids = [aws_security_group.webserver_security_group.id]
  iam_instance_profile   = aws_iam_instance_profile.web.name
  user_data              = local.web_user_data

  # The boot script needs the NAT to reach AWS APIs and package repos
  depends_on = [aws_nat_gateway.nat_gateway_az1, aws_route_table_association.private_app_subnet_az1_rt_association]

  # Keep the image each server was built with. Without this, a new Amazon Linux
  # release makes the next "terraform apply" replace the servers.
  lifecycle {
    ignore_changes = [ami]
  }

  tags = {
    Name = "${var.environment}-${var.project_name}-web-az1"
    Role = "webserver"
  }
}

resource "aws_instance" "web_az2" {
  ami                    = data.aws_ssm_parameter.al2023_ami.value
  instance_type          = var.instance_type
  subnet_id              = aws_subnet.private_app_subnet_az2.id
  vpc_security_group_ids = [aws_security_group.webserver_security_group.id]
  iam_instance_profile   = aws_iam_instance_profile.web.name
  user_data              = local.web_user_data

  depends_on = [aws_nat_gateway.nat_gateway_az1, aws_route_table_association.private_app_subnet_az2_rt_association]

  # Keep the image each server was built with. Without this, a new Amazon Linux
  # release makes the next "terraform apply" replace the servers.
  lifecycle {
    ignore_changes = [ami]
  }

  tags = {
    Name = "${var.environment}-${var.project_name}-web-az2"
    Role = "webserver"
  }
}


# --- Ansible control server ------------------------------------------------------

resource "aws_instance" "ansible" {
  ami                    = data.aws_ssm_parameter.al2023_ami.value
  instance_type          = var.instance_type
  subnet_id              = aws_subnet.private_app_subnet_az1.id
  vpc_security_group_ids = [aws_security_group.ansible_security_group.id]
  iam_instance_profile   = aws_iam_instance_profile.ansible.name

  user_data = templatefile("${path.module}/templates/ansible-server-user-data.sh.tpl", {
    region     = var.region
    key_param  = aws_ssm_parameter.ansible_public_key.name
    app_bucket = aws_s3_bucket.app.id
  })

  # Its boot script downloads the playbook, config and inventory, so they must exist first
  depends_on = [
    aws_nat_gateway.nat_gateway_az1,
    aws_route_table_association.private_app_subnet_az1_rt_association,
    aws_s3_object.ansible_files,
    aws_s3_object.inventory,
  ]

  # Keep the image each server was built with. Without this, a new Amazon Linux
  # release makes the next "terraform apply" replace the servers.
  lifecycle {
    ignore_changes = [ami]
  }

  tags = {
    Name = "${var.environment}-${var.project_name}-control"
    Role = "ansible-control"
  }
}
