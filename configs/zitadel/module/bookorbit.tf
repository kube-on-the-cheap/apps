# Grimmory was replaced by BookOrbit on the same hostname with the same
# callback path, so the existing client is renamed in place and keeps its
# client ID.
moved {
  from = zitadel_application_oidc.grimmory
  to   = zitadel_application_oidc.bookorbit
}

resource "zitadel_application_oidc" "bookorbit" {
  project_id = zitadel_project.homelab.id
  org_id     = local.org_id
  name       = "BookOrbit"

  # The custom-scheme URI is the BookOrbit iOS app. Zitadel only accepts
  # custom schemes on NATIVE apps (WEB needs dev_mode), and NATIVE still
  # serves the browser flow: a public PKCE client either way.
  redirect_uris = [
    "https://library.homelab.blacksd.dev/oauth2-callback",
    "bookorbit://oauth2-callback",
  ]
  post_logout_redirect_uris = ["https://library.homelab.blacksd.dev/"]
  response_types            = ["OIDC_RESPONSE_TYPE_CODE"]
  grant_types = [
    "OIDC_GRANT_TYPE_AUTHORIZATION_CODE",
    "OIDC_GRANT_TYPE_REFRESH_TOKEN",
  ]
  app_type                    = "OIDC_APP_TYPE_NATIVE"
  auth_method_type            = "OIDC_AUTH_METHOD_TYPE_NONE"
  version                     = "OIDC_VERSION_1_0"
  access_token_type           = "OIDC_TOKEN_TYPE_BEARER"
  access_token_role_assertion = false
  id_token_role_assertion     = true
  id_token_userinfo_assertion = true
  dev_mode                    = false
  clock_skew                  = "0s"
}

output "bookorbit_client_id" {
  description = "Client ID for the BookOrbit OIDC application (public client, PKCE). Paste into BookOrbit Settings → OIDC with no client secret. Marked sensitive because the Zitadel provider schema flags `client_id` as sensitive; read with `terragrunt output -raw bookorbit_client_id`."
  value       = zitadel_application_oidc.bookorbit.client_id
  sensitive   = true
}
