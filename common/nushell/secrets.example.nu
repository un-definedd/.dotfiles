# Machine-local secrets for Nushell.
#
# This file is safe to commit because all example values are commented out.
# On first shell startup, env.nu copies this template to:
# - Linux/macOS: ~/.config/nushell-local/secrets.nu
# - Windows:     ~/AppData/Roaming/nushell-local/secrets.nu
#
# Uncomment and fill values on each machine as needed.
# env.nu reads this as NUON and passes the resulting record to `load-env`.

{
  # FORGEJO_ACCESS_TOKEN: "access_token"
  # IS_FORGEJO_DISABLED: "false"
  # CC_MCP_GATEWAY: "https://your-mcp-gateway"
}
