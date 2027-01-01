# zitadel

Terraform module for managing the self-hosted Zitadel instance at
`auth.cloud.blacksd.dev`.

## What this manages

The instance default login policy, default domain policy, restrictions
(no public organization registration), login page branding (colors, and
the logo, icon and font in `branding/`) and Google IdP, human users (from
`users.sops.yaml`), the `Homelab` project with its roles and per-user
grants, the `setGroupsClaim` token action, and per-app OIDC clients
(e.g. `bookorbit.tf`). The default organization is discovered via
`data.zitadel_orgs` and exposed as `local.org_id`.

## One-time bootstrap

The Helm chart's setup job creates a machine user `iam-admin` with
`IAM_OWNER` and stores its JWT key in the `iam-admin` secret (namespace
`zitadel`). Terraform uses that key directly; no Console steps needed.

1. Export the key and encrypt it:
   ```bash
   cd configs/zitadel/freeloader
   kubectl -n zitadel get secret iam-admin \
     -o jsonpath='{.data.iam-admin\.json}' | base64 -d > zitadel-key.sops.json
   sops --encrypt --in-place zitadel-key.sops.json
   sops -d zitadel-key.sops.json | jq -r .type   # -> serviceaccount
   ```
   The repo-root `.sops.yaml` rule matches the file automatically.
2. Start from empty state. After a redeploy the remote state at
   `blacksd/zitadel/terraform.tfstate` still references the old instance,
   and refresh fails with `Organisation doesn't exist (AUTH-Bs7Ds)`.
   Drop every managed resource from state (zsh):
   ```bash
   terragrunt state list | rg -v '^data\.' | tr '\n' '\0' | xargs -0 terragrunt state rm
   ```
3. Check the Google Auth Platform settings against the checklist in
   [Google sign-in (manual)](#google-sign-in-manual). After a domain change
   the redirect URIs are the part most likely to be stale.
4. `terragrunt apply`. The default login policy is a singleton, so
   "create" overwrites the instance defaults rather than adding a policy.
5. OIDC client IDs and secrets are new after a redeploy: re-read the
   outputs (e.g. `terragrunt output -raw bookorbit_client_id`) and update
   the consuming apps.

Keep the `iam-admin` and `iam-admin-pat` secrets: they are the recovery
path if human admin access is lost (see `apps/zitadel/GETTING_STARTED.md`).

## Console administrator access

Project roles (`groups.admins` etc.) only affect tokens for Homelab apps;
they do not give access to the instance administration section of the
Console. That requires an instance (IAM) membership, which
`instance_members.tf` grants as `IAM_OWNER` to every username listed in
`groups.instance_owners` in `users.sops.yaml`:

```yaml
groups:
  instance_owners:
    - <username>
```

This replaces the manual `POST /admin/v1/members` call (AddIAMMember).
Log out and back in after applying so the Console picks up the new role.

## Google sign-in (manual)

The Google IdP (`google_idp.tf`) depends on an OAuth client in Google Auth
Platform. Google exposes no API for standard OAuth web clients or the
consent screen, so this part cannot be managed by Terraform. The client
ID and secret live in `configs/zitadel/freeloader/google-oauth.sops.yaml`.

Console: Google Cloud -> **Google Auth Platform**, in the project that owns
that client.

**Branding**
- App name: shown on the Google consent screen; pick something users
  recognise.
- User support email and developer contact email: set.
- Authorized domains: `blacksd.dev`.

**Audience**
- User type: **External**.
- Publishing status: **In production**. In *Testing*, only listed test
  users can sign in and refresh tokens expire after 7 days.

**Data Access**
- Scopes: `openid`, `.../auth/userinfo.email`, `.../auth/userinfo.profile`
  only (matches `scopes` in `google_idp.tf`). Non-sensitive scopes need no
  Google verification.

**Clients** (type *Web application*)
- Authorized JavaScript origins: none needed.
- Authorized redirect URIs:
  - `https://auth.cloud.blacksd.dev/idps/callback` (Login V2)
  - `https://auth.cloud.blacksd.dev/ui/login/login/externalidp/callback`
    (Login V1)

If the client secret is rotated, update `google-oauth.sops.yaml` and run
`terragrunt apply`. A missing or stale redirect URI shows up as
`Error 400: redirect_uri_mismatch` on the Google screen.

## Day-to-day workflow

```bash
devbox shell
cd configs/zitadel/freeloader
terragrunt init    # first run only
terragrunt plan
terragrunt apply
```

## Adding a new OIDC client

New per-client resources land as sibling `.tf` files inside
`configs/zitadel/module/` (e.g., `configs/zitadel/module/bookorbit.tf`) in their own
follow-up specs. Reference `local.org_id` for the org context.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
|------|---------|
| <a name="requirement_random"></a> [random](#requirement\_random) | ~> 3.6 |
| <a name="requirement_zitadel"></a> [zitadel](#requirement\_zitadel) | ~> 2.12 |

## Providers

| Name | Version |
|------|---------|
| <a name="provider_random"></a> [random](#provider\_random) | ~> 3.6 |
| <a name="provider_zitadel"></a> [zitadel](#provider\_zitadel) | ~> 2.12 |

## Modules

No modules.

## Resources

| Name | Type |
|------|------|
| [random_password.user_initial](https://registry.terraform.io/providers/hashicorp/random/latest/docs/resources/password) | resource |
| [zitadel_action.set_groups_claim](https://registry.terraform.io/providers/zitadel/zitadel/latest/docs/resources/action) | resource |
| [zitadel_application_oidc.bookorbit](https://registry.terraform.io/providers/zitadel/zitadel/latest/docs/resources/application_oidc) | resource |
| [zitadel_application_oidc.netbox](https://registry.terraform.io/providers/zitadel/zitadel/latest/docs/resources/application_oidc) | resource |
| [zitadel_default_domain_policy.default](https://registry.terraform.io/providers/zitadel/zitadel/latest/docs/resources/default_domain_policy) | resource |
| [zitadel_default_label_policy.default](https://registry.terraform.io/providers/zitadel/zitadel/latest/docs/resources/default_label_policy) | resource |
| [zitadel_default_login_policy.default](https://registry.terraform.io/providers/zitadel/zitadel/latest/docs/resources/default_login_policy) | resource |
| [zitadel_human_user.users](https://registry.terraform.io/providers/zitadel/zitadel/latest/docs/resources/human_user) | resource |
| [zitadel_idp_google.google](https://registry.terraform.io/providers/zitadel/zitadel/latest/docs/resources/idp_google) | resource |
| [zitadel_instance_member.owners](https://registry.terraform.io/providers/zitadel/zitadel/latest/docs/resources/instance_member) | resource |
| [zitadel_instance_restrictions.default](https://registry.terraform.io/providers/zitadel/zitadel/latest/docs/resources/instance_restrictions) | resource |
| [zitadel_project.homelab](https://registry.terraform.io/providers/zitadel/zitadel/latest/docs/resources/project) | resource |
| [zitadel_project_role.admins](https://registry.terraform.io/providers/zitadel/zitadel/latest/docs/resources/project_role) | resource |
| [zitadel_project_role.grownups](https://registry.terraform.io/providers/zitadel/zitadel/latest/docs/resources/project_role) | resource |
| [zitadel_project_role.kids](https://registry.terraform.io/providers/zitadel/zitadel/latest/docs/resources/project_role) | resource |
| [zitadel_project_role.users](https://registry.terraform.io/providers/zitadel/zitadel/latest/docs/resources/project_role) | resource |
| [zitadel_trigger_actions.customise_token](https://registry.terraform.io/providers/zitadel/zitadel/latest/docs/resources/trigger_actions) | resource |
| [zitadel_user_grant.homelab](https://registry.terraform.io/providers/zitadel/zitadel/latest/docs/resources/user_grant) | resource |
| [zitadel_orgs.default](https://registry.terraform.io/providers/zitadel/zitadel/latest/docs/data-sources/orgs) | data source |

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| <a name="input_admins"></a> [admins](#input\_admins) | Usernames who get the 'admins' role on the Homelab project. Each must be a key in `users`. Provided by Terragrunt via SOPS decrypt of users.sops.yaml (`groups.admins`). | `list(string)` | `[]` | no |
| <a name="input_google_client_id"></a> [google\_client\_id](#input\_google\_client\_id) | Client ID of the Google OAuth web-application client used for the Google IdP. Provided by Terragrunt via SOPS decrypt of google-oauth.sops.yaml. | `string` | n/a | yes |
| <a name="input_google_client_secret"></a> [google\_client\_secret](#input\_google\_client\_secret) | Client secret of the Google OAuth web-application client used for the Google IdP. Provided by Terragrunt via SOPS decrypt of google-oauth.sops.yaml. | `string` | n/a | yes |
| <a name="input_grownups"></a> [grownups](#input\_grownups) | Usernames who get the 'grownups' role on the Homelab project. Each must be a key in `users`. Provided by Terragrunt via SOPS decrypt of users.sops.yaml (`groups.grownups`). | `list(string)` | `[]` | no |
| <a name="input_instance_owners"></a> [instance\_owners](#input\_instance\_owners) | Usernames who get IAM\_OWNER on the Zitadel instance (Console administration). Each must be a key in `users`. Provided by Terragrunt via SOPS decrypt of users.sops.yaml (`groups.instance_owners`). | `list(string)` | `[]` | no |
| <a name="input_kids"></a> [kids](#input\_kids) | Usernames who get the 'kids' role on the Homelab project. Each must be a key in `users`. Provided by Terragrunt via SOPS decrypt of users.sops.yaml (`groups.kids`). | `list(string)` | `[]` | no |
| <a name="input_users"></a> [users](#input\_users) | Map of Zitadel human users keyed by username. Provided by Terragrunt via SOPS decrypt of users.sops.yaml. | <pre>map(object({<br/>    first_name         = string<br/>    last_name          = string<br/>    email              = string<br/>    display_name       = optional(string)<br/>    nick_name          = optional(string)<br/>    preferred_language = optional(string)<br/>  }))</pre> | n/a | yes |
| <a name="input_users_group"></a> [users\_group](#input\_users\_group) | Usernames who get the 'users' role on the Homelab project. Each must be a key in `users`. Provided by Terragrunt via SOPS decrypt of users.sops.yaml (`groups.users`). | `list(string)` | `[]` | no |
| <a name="input_zitadel_domain"></a> [zitadel\_domain](#input\_zitadel\_domain) | Hostname of the self-hosted Zitadel instance. | `string` | `"auth.cloud.blacksd.dev"` | no |
| <a name="input_zitadel_jwt_profile_json"></a> [zitadel\_jwt\_profile\_json](#input\_zitadel\_jwt\_profile\_json) | Service-account JSON key (whole document, inline) for the Terraform machine user. Provided by Terragrunt via SOPS decrypt of zitadel-key.sops.json. | `string` | n/a | yes |

## Outputs

| Name | Description |
|------|-------------|
| <a name="output_bookorbit_client_id"></a> [bookorbit\_client\_id](#output\_bookorbit\_client\_id) | Client ID for the BookOrbit OIDC application (public client, PKCE). Paste into BookOrbit Settings → OIDC with no client secret. Marked sensitive because the Zitadel provider schema flags `client_id` as sensitive; read with `terragrunt output -raw bookorbit_client_id`. |
| <a name="output_netbox_client_id"></a> [netbox\_client\_id](#output\_netbox\_client\_id) | Client ID for the NetBox OIDC application. Goes into SOCIAL\_AUTH\_OIDC\_KEY in apps/netbox/overlays/understairs/secrets.sops.yaml; read with `terragrunt output -raw netbox_client_id`. |
| <a name="output_netbox_client_secret"></a> [netbox\_client\_secret](#output\_netbox\_client\_secret) | Client secret for the NetBox OIDC application. Goes into SOCIAL\_AUTH\_OIDC\_SECRET in apps/netbox/overlays/understairs/secrets.sops.yaml; read with `terragrunt output -raw netbox_client_secret`. |
<!-- END_TF_DOCS -->
