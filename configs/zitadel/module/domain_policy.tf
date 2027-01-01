resource "zitadel_default_domain_policy" "default" {
  # Organization owners must prove control of a domain (DNS or HTTP challenge).
  # Without it, claiming a domain can rename users of other organizations
  # (GHSA-g7q4-vwjg-vxcq, GHSA-2xh6-jqcg-mh5j).
  validate_org_domains = true

  # Instance defaults.
  user_login_must_be_domain                   = false
  smtp_sender_address_matches_instance_domain = false
}
