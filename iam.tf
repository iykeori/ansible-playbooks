# =============================================================================
# SSH TRUST WITHOUT COPYING PRIVATE KEYS
# The Ansible server makes its own key pair at boot and writes the PUBLIC
# key here. Each web server reads it and adds it to authorized_keys.
# The private key never leaves the Ansible server.
# =============================================================================

resource "aws_ssm_parameter" "ansible_public_key" {
  name  = "/${var.environment}/${var.project_name}/ansible-public-key"
  type  = "String"
  value = "pending" # the Ansible server overwrites this at boot

  lifecycle {
    ignore_changes = [value] # don't reset it back to "pending" on the next apply
  }
}

# Both servers get their AWS permissions from a role, never from keys
data "aws_iam_policy_document" "ec2_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}


# =============================================================================
# WEB SERVER ROLE: read the website zip and the Ansible public key
# =============================================================================

resource "aws_iam_role" "web" {
  name               = "${var.environment}-${var.project_name}-web-role"
  assume_role_policy = data.aws_iam_policy_document.ec2_assume.json
}

data "aws_iam_policy_document" "web" {
  statement {
    sid       = "ReadAppZip"
    actions   = ["s3:GetObject"]
    resources = ["${aws_s3_bucket.app.arn}/app/*"]
  }

  statement {
    sid       = "ListAppFolder" # needed by "aws s3 sync"
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.app.arn]
    condition {
      test     = "StringLike"
      variable = "s3:prefix"
      values   = ["app/*"]
    }
  }

  statement {
    sid       = "ReadAnsiblePublicKey"
    actions   = ["ssm:GetParameter"]
    resources = [aws_ssm_parameter.ansible_public_key.arn]
  }
}

resource "aws_iam_role_policy" "web" {
  name   = "read-app-and-ansible-key"
  role   = aws_iam_role.web.id
  policy = data.aws_iam_policy_document.web.json
}

resource "aws_iam_instance_profile" "web" {
  name = "${var.environment}-${var.project_name}-web-profile"
  role = aws_iam_role.web.name
}


# =============================================================================
# ANSIBLE SERVER ROLE: read the Ansible files, publish its public key
# =============================================================================

resource "aws_iam_role" "ansible" {
  name               = "${var.environment}-${var.project_name}-ansible-role"
  assume_role_policy = data.aws_iam_policy_document.ec2_assume.json
}

data "aws_iam_policy_document" "ansible" {
  statement {
    sid       = "ReadAnsibleFiles"
    actions   = ["s3:GetObject"]
    resources = ["${aws_s3_bucket.app.arn}/ansible/*"]
  }

  statement {
    sid       = "ListAnsibleFolder"
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.app.arn]
    condition {
      test     = "StringLike"
      variable = "s3:prefix"
      values   = ["ansible/*"]
    }
  }

  statement {
    sid       = "PublishPublicKey"
    actions   = ["ssm:PutParameter"]
    resources = [aws_ssm_parameter.ansible_public_key.arn]
  }
}

resource "aws_iam_role_policy" "ansible" {
  name   = "read-ansible-files-and-publish-key"
  role   = aws_iam_role.ansible.id
  policy = data.aws_iam_policy_document.ansible.json
}

resource "aws_iam_instance_profile" "ansible" {
  name = "${var.environment}-${var.project_name}-ansible-profile"
  role = aws_iam_role.ansible.name
}
