# Written by Terraform (s3.tf). The IPs change on every build, so don't edit by hand.

[webservers]
web-az1 ansible_host=${web_az1_ip}
web-az2 ansible_host=${web_az2_ip}

[webservers:vars]
ansible_python_interpreter=/usr/bin/python3
app_bucket=${app_bucket}
app_name=${app_name}
aws_region=${region}
