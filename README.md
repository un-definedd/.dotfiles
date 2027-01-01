# Dotfiles

Managed with [chezmoi](https://chezmoi.io). Everything lives in `home/`.

| Profile | Machines |
|---|---|
| `personal` | Arch desktop |
| `work` | Windows and WSL |
| `personal-server` | Headless Linux, set up by [infra](https://github.com/un-definedd/infra) |

| To change | Edit |
|---|---|
| Which files and scripts a machine gets | `home/.chezmoiignore` |
| Tools, packages, agents, skills, hardware | `home/.chezmoidata/` |
| An application's settings | its folder in `home/` |

## Set up

Linux (Arch or WSL, from Bash):

```bash
{
    if grep -qi microsoft /proc/sys/kernel/osrelease; then
        sudo apt update && sudo apt install -y git curl
        sh -c "$(curl -fsLS get.chezmoi.io)" -- -b ~/.local/bin
    else
        sudo pacman -S --needed git chezmoi
    fi
    export PATH="$HOME/.local/bin:$PATH"
    git clone https://github.com/un-definedd/.dotfiles.git ~/.dotfiles
    chezmoi init --source ~/.dotfiles
    profile=$(chezmoi execute-template '{{ .profile }}')
    key="$HOME/.config/chezmoi/key-$profile.txt"
    (umask 077 && chezmoi age decrypt --passphrase -o "$key" "$HOME/.dotfiles/home/key-$profile.txt.age") &&
        chezmoi apply
}
```

Windows (non-admin PowerShell):

```powershell
& {
    Set-ExecutionPolicy RemoteSigned -Scope CurrentUser -Force
    irm get.scoop.sh | iex
    scoop install git chezmoi
    git clone https://github.com/un-definedd/.dotfiles.git $HOME\.dotfiles
    chezmoi init --source $HOME\.dotfiles
    $profileName = chezmoi execute-template '{{ .profile }}'
    chezmoi age decrypt --passphrase -o "$HOME\.config\chezmoi\key-$profileName.txt" "$HOME\.dotfiles\home\key-$profileName.txt.age"
    if ($LASTEXITCODE -ne 0) { throw "Key recovery failed" }
    chezmoi apply
}
```

## Use

```sh
chezmoi diff                         # preview
chezmoi apply                        # apply
chezmoi update --init                # pull and apply
mise up                              # upgrade tools
chezmoi init --prompt                # change profile
scripts/edit-private.nu              # edit encrypted values
python3 scripts/check-profiles.py    # test every profile
```
