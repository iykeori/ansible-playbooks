# =============================================================================
# OUTPUTS
# =============================================================================

output "website_url" {
  value = "https://${local.site_name}"
}

output "ansible_server_id" {
  value = aws_instance.ansible.id
}

# Copy-paste this to log in to the Ansible server through the EICE
output "connect_to_ansible_server" {
  value = "aws ec2-instance-connect ssh --instance-id ${aws_instance.ansible.id} --connection-type eice --os-user ec2-user --region ${var.region} --profile ${var.aws_profile}"
}

output "web_server_private_ips" {
  value = [aws_instance.web_az1.private_ip, aws_instance.web_az2.private_ip]
}
