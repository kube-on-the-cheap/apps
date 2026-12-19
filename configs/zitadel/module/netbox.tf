# NetBox logs in through social-core's OpenIdConnectAuth, a confidential
# client. social-core picks client_secret_basic from Zitadel's discovery
# document, so the client uses BASIC auth.
resource "zitadel_application_oidc" "netbox" {
  project_id = zitadel_project.homelab.id
  org_id     = local.org_id
  name       = "NetBox"

  redirect_uris             = ["https://netbox.homelab.blacksd.dev/oauth/complete/oidc/"]
  post_logout_redirect_uris = ["https://netbox.homelab.blacksd.dev/"]
  response_types            = ["OIDC_RESPONSE_TYPE_CODE"]
  grant_types               = ["OIDC_GRANT_TYPE_AUTHORIZATION_CODE"]
  app_type                  = "OIDC_APP_TYPE_WEB"
  auth_method_type          = "OIDC_AUTH_METHOD_TYPE_BASIC"
  version                   = "OIDC_VERSION_1_0"
  access_token_type         = "OIDC_TOKEN_TYPE_BEARER"
  # NetBox does not sync roles, so no role claims are needed.
  access_token_role_assertion = false
  id_token_role_assertion     = false
  id_token_userinfo_assertion = true
  dev_mode                    = false
  clock_skew                  = "0s"
}

output "netbox_client_id" {
  description = "Client ID for the NetBox OIDC application. Goes into SOCIAL_AUTH_OIDC_KEY in apps/netbox/overlays/understairs/secrets.sops.yaml; read with `terragrunt output -raw netbox_client_id`."
  value       = zitadel_application_oidc.netbox.client_id
  sensitive   = true
}

output "netbox_client_secret" {
  description = "Client secret for the NetBox OIDC application. Goes into SOCIAL_AUTH_OIDC_SECRET in apps/netbox/overlays/understairs/secrets.sops.yaml; read with `terragrunt output -raw netbox_client_secret`."
  value       = zitadel_application_oidc.netbox.client_secret
  sensitive   = true
}
