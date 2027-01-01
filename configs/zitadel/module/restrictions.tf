resource "zitadel_instance_restrictions" "default" {
  # Closes the anonymous form at /ui/login/register/org (GHSA-mvhg-4765-h2p5).
  # Existing instances keep it open across upgrades.
  disallow_public_org_registration = true
}
