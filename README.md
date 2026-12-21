# Dotfiles

Managed with [chezmoi](https://chezmoi.io). Source lives in `home/`; private values are age-encrypted
(`home/private.yaml.age`), unlocked by `home/key.txt.age` + passphrase.

Contexts: Arch = `personal`, Windows / WSL = `work`.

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
    git clone https://codeberg.org/un-defined/.dotfiles.git $HOME\.dotfiles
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
    else
        sudo pacman -S --needed git chezmoi
    fi
    export PATH="$HOME/.local/bin:$PATH"
    git clone https://codeberg.org/un-defined/.dotfiles.git ~/.dotfiles
    chezmoi init --source ~/.dotfiles
    mkdir -p ~/.config/chezmoi
    chezmoi age decrypt --passphrase -o ~/.config/chezmoi/key.txt ~/.dotfiles/home/key.txt.age
    chmod 600 ~/.config/chezmoi/key.txt
    chezmoi apply
}
```

Start a new login session afterwards. Terminal profiles must not explicitly launch Bash.

## Machine settings

Before the first Arch apply, check `home/.chezmoidata/hardware.yaml` and
`home/.chezmoidata/provision.yaml`. The defaults enable the Limine update hook
and the Wallust SDDM theme. To skip both on another machine, add this to
`~/.config/chezmoi/chezmoi.toml` after init and before apply.

```toml
[data.provision]
limineTargets = []
sddm = false
```

These settings skip future provisioning. Existing packages, hooks and system
files stay in place. SDDM reads the theme from `/etc/sddm.conf.d/90-wallust.conf`.
An existing `Current` setting in `/etc/sddm.conf` takes precedence.

The power adapter defaults to the first Mains supply in sysfs, falling back
to `AC0`. Override `powerAdapter` in `[data.hardware]` if needed. Display
settings include the external monitor's position relative to the laptop.

Windows work tools use `work.wsl.default_distro.name` in the encrypted private
data. WSL derives the Windows home from `windowsMount` and `work.windows.user`.
For custom installations, set `work.windows.home` or `work.windows.scoop`
to absolute WSL paths. WSL apt sources live under `packages.wsl` in
`home/.chezmoidata/packages.yaml`.

## Day to day

| Task | Command |
|---|---|
| Edit a config | `chezmoi edit --apply <file>`, or edit in `~` then `chezmoi re-add` (not for `.tmpl`) |
| Edit private values | `scripts/edit-private.nu` |
| VS Code extensions | `scripts/vscode-extensions.nu` shows drift; `--save` updates the list, `--prune` uninstalls unlisted ones |
| Add packages | edit `home/.chezmoidata/packages.yaml` or `home/dot_config/mise/config.toml.tmpl`, then `chezmoi apply` |
| Preview / apply | `chezmoi diff` / `chezmoi apply` |
| Pull and apply | `chezmoi update` |

## Pi mcp login one-shot

```nu
for name in (pi mcp list --json | jq '.servers[] | select(.state == "needs-auth" or .state == "failed") | .name' | lines | str trim --char '"') { try { pi mcp login $name}}
```

## Personal Arch audit

Run `scripts/audit.nu` from this checkout. It reports missing (-) and additional (+)
names, followed by chezmoi status. It never prunes packages. Arch dependencies
satisfy declarations. Only explicitly installed packages count as extras.
The mise check excludes tools declared in other tracked TOML projects.
Flatpaks use system Flathub. The Python check accepts existing commands on PATH
and lists additional uv tools. It does not inventory every pip environment.

## Agent settings

Edit `home/.chezmoidata/agents.yaml` for personal Arch. The Claude Code installer
uses the declared marketplaces and enabled plugins. Chezmoi merges settings with local files so
workspace trust, hook approvals and generated hooks stay local. To remove
a setting, remove it from the manifest and the live file.

Use `context: work` or `context: personal` on a skills.yaml entry to limit
installation. Omit it for shared skills. Apply separately on Windows and WSL.
Caveman uses only the Say Less skill. Use `/skill:caveman` in Pi, `$caveman`
in Codex or `/caveman` in Claude Code. In Antigravity, ask for the caveman
skill. There is no compression proxy or session hook.

The skill installer checks the shared `~/.agents/skills` directory on every
apply and downloads only missing skills. Pi, Copilot CLI, Codex and OpenCode
read that directory. `skillLinks` in `skills.yaml` lists extra directories
for providers such as Claude Code and Antigravity. Existing provider copies
take precedence. The audit checks that every declared skill has a SKILL.md
in each configured location.

## T3 Code Nightly

Edit `home/.chezmoidata/t3.yaml` for shared preferences and
`home/.chezmoitemplates/t3-keybindings.json` for shortcuts. Bindings match
by key and condition. Additional local bindings survive an apply.

Close T3 before changing its settings. On work machines run `chezmoi apply`
in both Windows and the selected WSL distro. Windows owns the client settings
and enables WSL-only mode. WSL owns the server settings and keybindings.
Personal Arch manages the client and server together. Each side uses its own
`~/.t3/userdata` directory. Distro selection, provider accounts, browser profiles,
window positions and secrets stay local.
