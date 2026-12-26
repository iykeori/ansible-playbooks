# =============================================================================
# HTTPS CERTIFICATE (ACM) + DNS NAME (ROUTE 53)
# Needs an existing Route 53 hosted zone for var.domain_name.
# =============================================================================

data "aws_route53_zone" "zone" {
  name         = var.domain_name
  private_zone = false
}

locals {
  site_name = "${var.record_name}.${var.domain_name}"
}

resource "aws_acm_certificate" "site" {
  domain_name       = local.site_name
  validation_method = "DNS"

  lifecycle {
    create_before_destroy = true
  }
}

# ACM proves we own the domain by asking for a special DNS record
resource "aws_route53_record" "cert_validation" {
  for_each = {
    for dvo in aws_acm_certificate.site.domain_validation_options : dvo.domain_name => {
      name   = dvo.resource_record_name
      type   = dvo.resource_record_type
      record = dvo.resource_record_value
    }
  }

  zone_id         = data.aws_route53_zone.zone.zone_id
  name            = each.value.name
  type            = each.value.type
  records         = [each.value.record]
  ttl             = 60
  allow_overwrite = true
}

# Waits until ACM says the certificate is issued
resource "aws_acm_certificate_validation" "site" {
  certificate_arn         = aws_acm_certificate.site.arn
  validation_record_fqdns = [for r in aws_route53_record.cert_validation : r.fqdn]
}

# ansible.iykeori.com -> the load balancer
resource "aws_route53_record" "site" {
  zone_id = data.aws_route53_zone.zone.zone_id
  name    = local.site_name
  type    = "A"

  alias {
    name                   = aws_lb.alb.dns_name
    zone_id                = aws_lb.alb.zone_id
    evaluate_target_health = true
  }
}
