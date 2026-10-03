# Dotfiles

Managed with [chezmoi](https://chezmoi.io). Source lives in `home/`; private values are age-encrypted
(`home/private.yaml.age`), unlocked by `home/key.txt.age` + passphrase.

Contexts: Arch = `personal`, Windows / WSL = `work`. Until merged, clone with `-b chezmoi`.

## 1. Prerequisites

Windows (non-admin PowerShell):

```powershell
Set-ExecutionPolicy RemoteSigned -Scope CurrentUser
irm get.scoop.sh | iex
scoop install git
scoop install chezmoi
git clone https://codeberg.org/un-defined/.dotfiles.git $HOME\.dotfiles
```

Arch:

```sh
sudo pacman -S --needed git chezmoi
git clone https://codeberg.org/un-defined/.dotfiles.git ~/.dotfiles
```

WSL (Ubuntu):

```sh
sudo apt update && sudo apt install -y git curl
sh -c "$(curl -fsLS get.chezmoi.io)" -- -b ~/.local/bin
export PATH="$HOME/.local/bin:$PATH"
git clone https://codeberg.org/un-defined/.dotfiles.git ~/.dotfiles
```

## 2. Apply

```sh
chezmoi init --source ~/.dotfiles   # asks for context: work | personal
chezmoi diff                        # first chezmoi command asks for the key passphrase
chezmoi apply                       # links configs, installs packages and tools
```

The passphrase decrypts `home/key.txt.age` to `~/.config/chezmoi/key.txt` (once per machine).

Coming from rotz? Remove its links first (dry run, then apply):

```sh
bash ~/.dotfiles/scripts/unlink-rotz.sh --apply      # Linux / WSL
```

```powershell
& ~\.dotfiles\scripts\unlink-rotz.ps1 -Apply         # Windows
```

## 3. Nushell as login shell (Linux / WSL)

Run from Bash. `nu` is `/usr/bin/nu` on Arch and `~/.local/share/mise/shims/nu` on WSL:

```bash
nu_shell=/usr/bin/nu
grep -Fxq "$nu_shell" /etc/shells || echo "$nu_shell" | sudo tee -a /etc/shells
chsh -s "$nu_shell"
```

## Day to day

| Task | Command |
|---|---|
| Edit a config | `chezmoi edit --apply <file>`, or edit in `~` then `chezmoi re-add` (not for `.tmpl`) |
| Edit private values | `scripts/edit-private.nu` |
| Add packages | edit `home/.chezmoidata/packages.yaml` or `home/dot_config/mise/config.toml.tmpl`, then `chezmoi apply` |
| Preview / apply | `chezmoi diff` / `chezmoi apply` |
| Pull and apply | `chezmoi update` |
