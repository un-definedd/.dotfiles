# Dotfiles

Managed with [chezmoi](https://chezmoi.io). Source lives in `home/`.
Each profile has a separate age identity and passphrase-protected key backup.
Keep the personal and work passphrases separate.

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
    $profileName = chezmoi execute-template '{{ .context }}'
    chezmoi age decrypt --passphrase -o "$HOME\.config\chezmoi\key-$profileName.txt" "$HOME\.dotfiles\home\key-$profileName.txt.age"
    if ($LASTEXITCODE -ne 0) { throw "Key recovery failed" }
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
    profile=$(chezmoi execute-template '{{ .context }}')
    key="$HOME/.config/chezmoi/key-$profile.txt"
    (umask 077 && chezmoi age decrypt --passphrase -o "$key" "$HOME/.dotfiles/home/key-$profile.txt.age") &&
        chmod 600 "$key" && chezmoi apply
}
```

Start a new login session afterwards. Terminal profiles must not explicitly launch Bash.

## Migrating an existing checkout

After pulling the split profiles, run `chezmoi init` on each machine. Preserve
any local overrides before regenerating the config. Check the active profile
with `chezmoi execute-template '{{ .context }}'`. Restore only the matching
key using the recovery lines above. On work machines, do this separately in
Windows and WSL with the work passphrase. Skip recovery if that key already
exists. Verify with `chezmoi apply --dry-run` before applying.

The old `key.txt` can still decrypt the old combined file in Git history.
Retire that identity after recovery and rotate historical tokens at their
providers. Ignoring old files stops future management and leaves existing
copies intact. Check old provider directories and skill links before removing
anything you still use.

`scripts/edit-private.nu` edits only `home/private-<context>.yaml.age`.
Keep the single matching top-level key. The Nushell `git-id` command reports
the current identity. Use `git-id --reset` to remove repository overrides.
Use Git's local configuration for an intentional per-repository identity.

## Machine settings

Before the first personal Arch apply, check `home/.chezmoitemplates/personal/hardware.yaml` and
`home/.chezmoitemplates/personal/provision.yaml`. The defaults enable the Limine update hook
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

## Choosing where to add a tool

Edit [tools.yaml](home/.chezmoidata/tools.yaml). Each entry uses its command
name as the key. For instance, `gt` includes its mise backend, API URL and
executable name in one place.

| Audience | Section under `tools` |
|---|---|
| All managed Linux development profiles | `shared` |
| Personal Arch and personal servers | `personal.shared` |
| Personal Arch only | `personal.desktop` |
| Personal servers only | `personal.server` |
| Work Linux defaults and WSL overrides | `work.shared` then `work.wsl` |
| Native Windows | Use the Scoop lists in [packages.yaml](home/.chezmoidata/packages.yaml) |

More specific entries override shared values. Use `latest` by default, a major
version for runtimes such as Node, and an exact version only for a known
breakage. Servers follow new releases every hour. On Arch and WSL run `mise up`.
Linux workstation defaults that servers do not need stay in the
[mise template](home/dot_config/mise/config.toml.tmpl). Windows skips mise.
Existing WSL and Windows machines keep their context, keys and installation
commands. Run `chezmoi diff` and `chezmoi apply` after pulling on WSL.
No reinitialization is necessary.

For servers use the agent play in home-server, never a desktop apply.
From its ansible directory, preview with `./run agents audit --tags tools`
and deploy with `./run agents apply --tags tools --limit HOST`.
Hosts enrolled in automatic synchronization apply a push to `main` within the
hour. The Pi monitors the result. Each command needs its own entry, so a
package with several commands (`node`, `npm`, `npx`) shares one YAML anchor.

## Day to day

| Task | Command |
|---|---|
| Edit a config | `chezmoi edit --apply <file>`, or edit in `~` then `chezmoi re-add` (not for `.tmpl`) |
| Edit private values | `scripts/edit-private.nu` |
| VS Code extensions | `scripts/vscode-extensions.nu` shows drift; `--save` updates the list, `--prune` uninstalls unlisted ones |
| Add packages | edit `home/.chezmoidata/packages.yaml` or `home/dot_config/mise/config.toml.tmpl`, then `chezmoi apply` |
| Preview / apply | `chezmoi diff` / `chezmoi apply` |
| Pull and apply | `chezmoi update` |
| Upgrade mise tools | `mise up` |

Run `python3 scripts/check-profiles.py` to test all six platform/context
combinations with synthetic private data. Windows branches are simulated.
The checks never invoke installers or read real age keys.

VS Code saves additions under `profiles.<platform>.<context>` in
`home/.chezmoidata/vscode.yaml`. Edit the common and Windows lists manually
to change shared defaults. Run `--save` and `--prune` on the host. Work WSL
uses the Windows VS Code installation and can only report differences.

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

Edit `home/.chezmoitemplates/personal/agents.yaml` for personal Arch. The Claude Code installer
uses the declared marketplaces and enabled plugins. Chezmoi merges settings with local files so
workspace trust, hook approvals and generated hooks stay local. To remove
a setting, remove it from the manifest and the live file.

Use `context: work` or `context: personal` on a skills.yaml entry to limit
installation. Omit it for shared skills. Apply separately on Windows and WSL.
Caveman uses only the Say Less skill. Use `/skill:caveman` in Pi, `$caveman`
in Codex or `/caveman` in Claude Code. In Antigravity, ask for the caveman
skill. There is no compression proxy or session hook.

The skill installer checks the shared `~/.agents/skills` directory on every
apply and downloads only missing skills. Pi, Copilot CLI and Codex read that
directory. `skillLinks` in `skills.yaml` lists extra directories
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

When Scoop links `~/.t3` to `~/scoop/persist/t3code/user`, chezmoi manages
the settings in the existing Scoop directory directly. Leave the junction
intact. If the link uses another location, check `chezmoi managed` before
applying. The fallback supports the default Scoop path only.
