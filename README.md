# Dotfiles

## Rotz config

- Windows: `%APPDATA%\rotz\config\config.yaml`
- Linux / WSL: `~/.config/rotz/config.yaml`

```yaml
dotfiles: ~/.dotfiles
variables:
  profile: windows-personal
```

Profiles: `windows-personal`, `windows-work`, `linux-personal`, `wsl`.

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
