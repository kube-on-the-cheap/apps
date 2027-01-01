# Look of the login page, which the kids use too. Login V2 derives every other
# shade from these colors. The colors also apply to the Console.
locals {
  branding_logo = "${path.module}/branding/logo.svg"
  branding_icon = "${path.module}/branding/icon.svg"
  branding_font = "${path.module}/branding/Fredoka.ttf"
}

resource "zitadel_default_label_policy" "default" {
  primary_color    = "#2e7d32"
  background_color = "#eaf6ff"
  font_color       = "#17324a"
  warn_color       = "#cd3d56"

  primary_color_dark    = "#8be06a"
  background_color_dark = "#16233f"
  font_color_dark       = "#f2f7ff"
  warn_color_dark       = "#ff3b5b"

  theme_mode             = "THEME_MODE_AUTO"
  hide_login_name_suffix = false
  disable_watermark      = false

  # The same artwork works on both backgrounds.
  logo_path      = local.branding_logo
  logo_hash      = filemd5(local.branding_logo)
  logo_dark_path = local.branding_logo
  logo_dark_hash = filemd5(local.branding_logo)
  icon_path      = local.branding_icon
  icon_hash      = filemd5(local.branding_icon)
  icon_dark_path = local.branding_icon
  icon_dark_hash = filemd5(local.branding_icon)
  font_path      = local.branding_font
  font_hash      = filemd5(local.branding_font)

  # Publish the draft policy, otherwise the login page keeps the old one.
  set_active = true
}
