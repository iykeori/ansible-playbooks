# =============================================================================
# TERRAFORM & PROVIDER CONFIGURATION
# =============================================================================

terraform {
  required_version = ">= 1.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  region  = var.region
  profile = var.aws_profile

  # Every resource gets these tags, so it's easy to find in the console
  default_tags {
    tags = {
      Project     = var.project_name
      Environment = var.environment
      Automation  = "terraform"
    }
  }
}


# =============================================================================
# S3 BACKEND WITH DYNAMODB STATE LOCKING
# =============================================================================

terraform {
  backend "s3" {
    bucket         = "iykeori-terraform-remote-state"
    key            = "terraform/ansible/terraform.tfstate"
    region         = "us-east-1"
    dynamodb_table = "terraform-state-lock"
    profile        = "iykeori"
  }
}

# =============================================================================
# VARIABLES
# =============================================================================

variable "region" {
  description = "AWS region to deploy resources"
  type        = string
}

variable "environment" {
  description = "Environment name (e.g. prod, dev)"
  type        = string
}

variable "project_name" {
  description = "Project name used for resource naming"
  type        = string
}

variable "vpc_cidr" {
  description = "CIDR block for the VPC"
  type        = string
}

variable "public_subnet_az1_cidr" {
  description = "CIDR for public subnet in AZ1"
  type        = string
}

variable "public_subnet_az2_cidr" {
  description = "CIDR for public subnet in AZ2"
  type        = string
}

variable "private_app_subnet_az1_cidr" {
  description = "CIDR for private app subnet in AZ1"
  type        = string
}

variable "private_app_subnet_az2_cidr" {
  description = "CIDR for private app subnet in AZ2"
  type        = string
}

variable "private_data_subnet_az1_cidr" {
  description = "CIDR for private data subnet in AZ1"
  type        = string
}

variable "private_data_subnet_az2_cidr" {
  description = "CIDR for private data subnet in AZ2"
  type        = string
}

variable "aws_profile" {
  description = "AWS CLI profile Terraform uses on your laptop"
  type        = string
}

variable "instance_type" {
  description = "Size of the Ansible server and the web servers"
  type        = string
}

variable "app_name" {
  description = "Name of the app zip in the app/ folder, without .zip (e.g. jupiter)"
  type        = string
}

variable "domain_name" {
  description = "Your Route 53 hosted zone (e.g. iykeori.com)"
  type        = string
}

variable "record_name" {
  description = "Subdomain for this website (e.g. ansible -> ansible.iykeori.com)"
  type        = string
}

# =============================================================================
# DATA SOURCES
# =============================================================================

data "aws_availability_zones" "available_zones" {
  filter {
    name   = "opt-in-status"
    values = ["opt-in-not-required"]
  }
}


# =============================================================================
# VPC
# =============================================================================

resource "aws_vpc" "vpc" {
  cidr_block           = var.vpc_cidr
  instance_tenancy     = "default"
  enable_dns_hostnames = true
  enable_dns_support   = true

  tags = {
    Name = "${var.environment}-${var.project_name}-vpc"
  }
}

resource "aws_internet_gateway" "internet_gateway" {
  vpc_id = aws_vpc.vpc.id

  tags = {
    Name = "${var.environment}-${var.project_name}-igw"
  }
}


# =============================================================================
# SUBNETS — 3 TIER (Public / Private App / Private Data)
# =============================================================================

resource "aws_subnet" "public_subnet_az1" {
  vpc_id                  = aws_vpc.vpc.id
  cidr_block              = var.public_subnet_az1_cidr
  availability_zone       = data.aws_availability_zones.available_zones.names[0]
  map_public_ip_on_launch = true

  tags = {
    Name = "${var.environment}-${var.project_name}-sn-public-az1"
  }
}

resource "aws_subnet" "public_subnet_az2" {
  vpc_id                  = aws_vpc.vpc.id
  cidr_block              = var.public_subnet_az2_cidr
  availability_zone       = data.aws_availability_zones.available_zones.names[1]
  map_public_ip_on_launch = true

  tags = {
    Name = "${var.environment}-${var.project_name}-sn-public-az2"
  }
}

resource "aws_subnet" "private_app_subnet_az1" {
  vpc_id                  = aws_vpc.vpc.id
  cidr_block              = var.private_app_subnet_az1_cidr
  availability_zone       = data.aws_availability_zones.available_zones.names[0]
  map_public_ip_on_launch = false

  tags = {
    Name = "${var.environment}-${var.project_name}-sn-private-app-az1"
  }
}

resource "aws_subnet" "private_app_subnet_az2" {
  vpc_id                  = aws_vpc.vpc.id
  cidr_block              = var.private_app_subnet_az2_cidr
  availability_zone       = data.aws_availability_zones.available_zones.names[1]
  map_public_ip_on_launch = false

  tags = {
    Name = "${var.environment}-${var.project_name}-sn-private-app-az2"
  }
}

resource "aws_subnet" "private_data_subnet_az1" {
  vpc_id                  = aws_vpc.vpc.id
  cidr_block              = var.private_data_subnet_az1_cidr
  availability_zone       = data.aws_availability_zones.available_zones.names[0]
  map_public_ip_on_launch = false

  tags = {
    Name = "${var.environment}-${var.project_name}-sn-private-data-az1"
  }
}

resource "aws_subnet" "private_data_subnet_az2" {
  vpc_id                  = aws_vpc.vpc.id
  cidr_block              = var.private_data_subnet_az2_cidr
  availability_zone       = data.aws_availability_zones.available_zones.names[1]
  map_public_ip_on_launch = false

  tags = {
    Name = "${var.environment}-${var.project_name}-sn-private-data-az2"
  }
}


# =============================================================================
# ROUTE TABLES
# =============================================================================

resource "aws_route_table" "public_route_table" {
  vpc_id = aws_vpc.vpc.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.internet_gateway.id
  }

  tags = {
    Name = "${var.environment}-${var.project_name}-rtb-public"
  }
}

resource "aws_route_table" "private_route_table" {
  vpc_id = aws_vpc.vpc.id

  route {
    cidr_block     = "0.0.0.0/0"
    nat_gateway_id = aws_nat_gateway.nat_gateway_az1.id
  }

  tags = {
    Name = "${var.environment}-${var.project_name}-rtb-private"
  }
}

resource "aws_route_table_association" "public_subnet_az1_rt_association" {
  subnet_id      = aws_subnet.public_subnet_az1.id
  route_table_id = aws_route_table.public_route_table.id
}

resource "aws_route_table_association" "public_subnet_az2_rt_association" {
  subnet_id      = aws_subnet.public_subnet_az2.id
  route_table_id = aws_route_table.public_route_table.id
}

resource "aws_route_table_association" "private_app_subnet_az1_rt_association" {
  subnet_id      = aws_subnet.private_app_subnet_az1.id
  route_table_id = aws_route_table.private_route_table.id
}

resource "aws_route_table_association" "private_app_subnet_az2_rt_association" {
  subnet_id      = aws_subnet.private_app_subnet_az2.id
  route_table_id = aws_route_table.private_route_table.id
}

resource "aws_route_table_association" "private_data_subnet_az1_rt_association" {
  subnet_id      = aws_subnet.private_data_subnet_az1.id
  route_table_id = aws_route_table.private_route_table.id
}

resource "aws_route_table_association" "private_data_subnet_az2_rt_association" {
  subnet_id      = aws_subnet.private_data_subnet_az2.id
  route_table_id = aws_route_table.private_route_table.id
}


# =============================================================================
# NAT GATEWAY
# =============================================================================

resource "aws_eip" "nat_eip" {
  domain     = "vpc"
  depends_on = [aws_internet_gateway.internet_gateway]

  tags = {
    Name = "${var.environment}-${var.project_name}-nat-eip"
  }
}

resource "aws_nat_gateway" "nat_gateway_az1" {
  allocation_id = aws_eip.nat_eip.id
  subnet_id     = aws_subnet.public_subnet_az1.id
  depends_on    = [aws_internet_gateway.internet_gateway]

  tags = {
    Name = "${var.environment}-${var.project_name}-natgw-az1"
  }
}


# =============================================================================
# SECURITY GROUPS
# =============================================================================

# --- EICE Security Group ---
# Outbound SSH to VPC CIDR only (no inbound needed)
resource "aws_security_group" "eice_security_group" {
  name        = "${var.environment}-${var.project_name}-sg-eice"
  description = "Allows EICE outbound SSH to VPC CIDR only"
  vpc_id      = aws_vpc.vpc.id

  egress {
    description = "Allow SSH outbound to VPC CIDR only"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.vpc_cidr]
  }

  tags = {
    Name = "${var.environment}-${var.project_name}-sg-eice"
  }
}

# --- ALB Security Group ---
# Inbound HTTP and HTTPS from the internet
resource "aws_security_group" "alb_security_group" {
  name        = "${var.environment}-${var.project_name}-sg-alb"
  description = "Allow HTTP and HTTPS inbound from internet"
  vpc_id      = aws_vpc.vpc.id

  ingress {
    description = "Allow HTTP from internet"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "Allow HTTPS from internet"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    description = "Allow all outbound"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "${var.environment}-${var.project_name}-sg-alb"
  }
}

# --- Ansible Server Security Group ---
# Inbound SSH from EICE SG only
resource "aws_security_group" "ansible_security_group" {
  name        = "${var.environment}-${var.project_name}-sg-ansible"
  description = "Allow SSH inbound from EICE only"
  vpc_id      = aws_vpc.vpc.id

  ingress {
    description     = "Allow SSH from EICE"
    from_port       = 22
    to_port         = 22
    protocol        = "tcp"
    security_groups = [aws_security_group.eice_security_group.id]
  }

  egress {
    description = "Allow all outbound"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "${var.environment}-${var.project_name}-sg-ansible"
  }
}

# --- Webserver Security Group ---
# Inbound HTTP from ALB SG (the ALB ends HTTPS), SSH from Ansible SG
resource "aws_security_group" "webserver_security_group" {
  name        = "${var.environment}-${var.project_name}-sg-web"
  description = "Allow HTTP from ALB and SSH from Ansible server"
  vpc_id      = aws_vpc.vpc.id

  ingress {
    description     = "Allow HTTP from ALB"
    from_port       = 80
    to_port         = 80
    protocol        = "tcp"
    security_groups = [aws_security_group.alb_security_group.id]
  }

  ingress {
    description     = "Allow SSH from Ansible server"
    from_port       = 22
    to_port         = 22
    protocol        = "tcp"
    security_groups = [aws_security_group.ansible_security_group.id]
  }

  egress {
    description = "Allow all outbound"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "${var.environment}-${var.project_name}-sg-web"
  }
}


# =============================================================================
# EC2 INSTANCE CONNECT ENDPOINT (EICE)
# =============================================================================

resource "aws_ec2_instance_connect_endpoint" "instance_connect_endpoint" {
  subnet_id          = aws_subnet.private_app_subnet_az2.id
  security_group_ids = [aws_security_group.eice_security_group.id]
  preserve_client_ip = false

  tags = {
    Name = "${var.environment}-${var.project_name}-eice"
  }
}