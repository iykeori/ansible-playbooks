# =============================================================================
# TERRAFORM TFVARS
# =============================================================================

region                       = "us-east-1"
environment                  = "dev"
project_name                 = "ansible"
vpc_cidr                     = "10.0.0.0/16"
public_subnet_az1_cidr       = "10.0.1.0/24"
public_subnet_az2_cidr       = "10.0.2.0/24"
private_app_subnet_az1_cidr  = "10.0.3.0/24"
private_app_subnet_az2_cidr  = "10.0.4.0/24"
private_data_subnet_az1_cidr = "10.0.5.0/24"
private_data_subnet_az2_cidr = "10.0.6.0/24"

# Added for the full build
aws_profile   = "iykeori"
instance_type = "t3.micro"
app_name      = "jupiter"
domain_name   = "iykeori.com"
record_name   = "ansible"
