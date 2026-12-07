# Zitadel Getting Started

## Admin Access

Zitadel creates machine users during setup but no human admin. Human users
and Console admin access (`IAM_OWNER`) are managed by Terraform, which
authenticates with the `iam-admin` key, so no manual API calls are needed:
list your username under `groups.instance_owners` in
`configs/zitadel/freeloader/users.sops.yaml` and run `terragrunt apply`.
See the bootstrap steps in `configs/zitadel/module/README.md`.

If the role is removed in the Console, the next `terragrunt apply`
restores it.

## Login

Access the console at: https://auth.cloud.blacksd.dev/ui/console/

## Password Recovery

If you lose the password of an account that signs in with one, reset it
with the v2 User API, authenticating with the `iam-admin` machine user's
PAT:

```bash
ZITADEL=https://auth.cloud.blacksd.dev
PAT=$(kubectl get secret iam-admin-pat -n zitadel -o jsonpath='{.data.pat}' | base64 -d)

# Find user ID by username (UserService.ListUsers)
USER_ID=$(curl -s -X POST "$ZITADEL/v2/users" \
  -H "Authorization: Bearer $PAT" \
  -H "Content-Type: application/json" \
  -d '{"queries": [{"userNameQuery": {"userName": "<username>"}}]}' | jq -r '.result[0].userId')

# Reset password (UserService.SetPassword)
curl -s -X POST "$ZITADEL/v2/users/$USER_ID/password" \
  -H "Authorization: Bearer $PAT" \
  -H "Content-Type: application/json" \
  -d '{"newPassword": {"password": "NEW_PASSWORD_HERE", "changeRequired": true}}'
```

## Service Accounts (Do Not Delete)

- **iam-admin**: Machine user for Terraform, API access and recovery
- **login-client**: Required by the login UI service

## References

- [Zitadel Self-Hosting Guide](https://zitadel.com/docs/self-hosting/deploy/overview)
- [User Service v2](https://zitadel.com/docs/reference/api/user)
- [Custom Domain Configuration](https://zitadel.com/docs/self-hosting/manage/custom-domain)
