# Dotfiles

## Rotz config

- Windows: `%APPDATA%\rotz\config\config.yaml`
- Linux / WSL: `~/.config/rotz/config.yaml`

```yaml
dotfiles: ~/.dotfiles
variables:
  profile: windows-personal
```

Profiles: `windows-personal`, `windows-work`, `linux-personal`, `wsl-work`.

## Install Rotz

Windows, non-admin PowerShell:

```powershell
Set-ExecutionPolicy RemoteSigned -Scope CurrentUser
irm get.scoop.sh | iex
scoop bucket add volllly https://github.com/volllly/scoop-bucket
scoop install volllly/rotz
```

Linux / WSL:

```sh
curl -fsSL https://volllly.github.io/rotz/install.sh | sh
```

## Install software and link dotfiles

```sh
rotz install
rotz link
```

## Default shell: Nushell (Linux / WSL)

After installing and linking, run below commands from Bash:

```bash
nu_shell=$(PATH="$HOME/.local/bin:$PATH" command -v nu) &&
(grep -Fxq "$nu_shell" /etc/shells || printf '%s\n' "$nu_shell" | sudo tee -a /etc/shells) &&
chsh -s "$nu_shell"
```

Start a new login session. Terminal profiles must not explicitly launch Bash.
