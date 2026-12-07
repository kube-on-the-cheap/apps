# Instance-level (IAM) membership. IAM_OWNER is what unlocks the instance
# administration section of the Console; project grants (user_grants.tf) do
# not. Equivalent to `POST /admin/v1/members` (AddIAMMember).
resource "zitadel_instance_member" "owners" {
  for_each = toset(nonsensitive(var.instance_owners))

  user_id = zitadel_human_user.users[each.key].id
  roles   = ["IAM_OWNER"]
}
