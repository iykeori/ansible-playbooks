# =============================================================================
# S3 BUCKET: holds the website zip and the Ansible files
#   app/<app_name>.zip  -> the web servers download this
#   ansible/...         -> the Ansible server downloads this
# =============================================================================

resource "aws_s3_bucket" "app" {
  bucket_prefix = "${var.environment}-${var.project_name}-app-"
  force_destroy = true # lets terraform destroy empty it first

  tags = {
    Name = "${var.environment}-${var.project_name}-app"
  }
}

# Nobody on the internet can read this bucket
resource "aws_s3_bucket_public_access_block" "app" {
  bucket                  = aws_s3_bucket.app.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# The website zip. Put it in the app/ folder before terraform apply.
resource "aws_s3_object" "app_zip" {
  bucket = aws_s3_bucket.app.id
  key    = "app/${var.app_name}.zip"
  source = "${path.module}/app/${var.app_name}.zip"
  etag   = filemd5("${path.module}/app/${var.app_name}.zip") # re-upload when the zip changes
}

# The playbook and ansible.cfg, straight from the ansible/ folder
resource "aws_s3_object" "ansible_files" {
  for_each = fileset("${path.module}/ansible", "*")

  bucket = aws_s3_bucket.app.id
  key    = "ansible/${each.value}"
  source = "${path.module}/ansible/${each.value}"
  etag   = filemd5("${path.module}/ansible/${each.value}")
}

# The inventory: Terraform knows the web servers' private IPs, so it writes it
resource "aws_s3_object" "inventory" {
  bucket = aws_s3_bucket.app.id
  key    = "ansible/inventory.ini"
  content = templatefile("${path.module}/templates/inventory.ini.tpl", {
    web_az1_ip = aws_instance.web_az1.private_ip
    web_az2_ip = aws_instance.web_az2.private_ip
    app_bucket = aws_s3_bucket.app.id
    app_name   = var.app_name
    region     = var.region
  })
}
