# Dotfiles

Managed with [chezmoi](https://chezmoi.io). Source lives in `home/`; private values are age-encrypted
(`home/private.yaml.age`), unlocked by `home/key.txt.age` + passphrase.

Contexts: Arch = `personal`, Windows / WSL = `work`. Until merged, clone with `-b chezmoi`.

## Setup

Each block asks for: context (`work` / `personal`), key passphrase, and sudo / UAC where needed.
The braces make the shell read the whole paste before running it, so prompts don't eat pasted lines.

Windows (non-admin PowerShell):

```powershell
& {
    Set-ExecutionPolicy RemoteSigned -Scope CurrentUser -Force
    irm get.scoop.sh | iex
    scoop install git
    scoop install chezmoi
    git clone -b chezmoi https://codeberg.org/un-defined/.dotfiles.git $HOME\.dotfiles
    chezmoi init --source $HOME\.dotfiles
    New-Item -ItemType Directory -Force $HOME\.config\chezmoi | Out-Null
    chezmoi age decrypt --passphrase -o $HOME\.config\chezmoi\key.txt $HOME\.dotfiles\home\key.txt.age
    chezmoi apply
}
```

Linux (Arch or WSL Ubuntu, from Bash):

```bash
{
    if grep -qi microsoft /proc/sys/kernel/osrelease; then
        sudo apt update && sudo apt install -y git curl
        sh -c "$(curl -fsLS get.chezmoi.io)" -- -b ~/.local/bin
        nu_shell=~/.local/share/mise/shims/nu
    else
        sudo pacman -S --needed git chezmoi
        nu_shell=/usr/bin/nu
    fi
    export PATH="$HOME/.local/bin:$PATH"
    git clone -b chezmoi https://codeberg.org/un-defined/.dotfiles.git ~/.dotfiles
    chezmoi init --source ~/.dotfiles
    mkdir -p ~/.config/chezmoi
    chezmoi age decrypt --passphrase -o ~/.config/chezmoi/key.txt ~/.dotfiles/home/key.txt.age
    chmod 600 ~/.config/chezmoi/key.txt
    chezmoi apply
    grep -Fxq "$nu_shell" /etc/shells || echo "$nu_shell" | sudo tee -a /etc/shells
    chsh -s "$nu_shell"
}
```

Start a new login session afterwards. Terminal profiles must not explicitly launch Bash.

Coming from rotz? Before `chezmoi apply`, remove its links (without `--apply` / `-Apply` = dry run):

```sh
bash ~/.dotfiles/scripts/unlink-rotz.sh --apply      # Linux / WSL
```

```powershell
& $HOME\.dotfiles\scripts\unlink-rotz.ps1 -Apply     # Windows
```

## Day to day

| Task | Command |
|---|---|
| Edit a config | `chezmoi edit --apply <file>`, or edit in `~` then `chezmoi re-add` (not for `.tmpl`) |
| Edit private values | `scripts/edit-private.nu` |
| Add packages | edit `home/.chezmoidata/packages.yaml` or `home/dot_config/mise/config.toml.tmpl`, then `chezmoi apply` |
| Preview / apply | `chezmoi diff` / `chezmoi apply` |
| Pull and apply | `chezmoi update` |
