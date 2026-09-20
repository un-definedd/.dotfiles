# Dotfiles

Managed with [Rotz](https://volllly.github.io/rotz/). Archived NixOS configuration
is in [linux/.archived/nix](linux/.archived/nix).

## Choose a machine profile

Set the profile in your **machine-local** Rotz config; `rotz --help` shows its
location. Do not commit machine-local settings or credentials.

```yaml
variables:
  profile: windows-work
```

| Profile | Environment |
| --- | --- |
| `windows-personal` | Personal Windows desktop |
| `windows-work` | Windows without admin rights |
| `linux-personal` | Arch Linux with Hyprland |
| `wsl` | Ubuntu 22.04+ on WSL, CLI-only |

Shared links use combined selectors. Installers are called from `dot.yaml`;
script paths use Rotz's configured checkout path. Run as your ordinary user:

```sh
rotz --dry-run install
rotz --dry-run link

# After reviewing the plans:
rotz install
rotz link
```

Install and link are separate operations. Inspect existing destinations before
linking; changing profiles does not uninstall software or remove old links.
Missing/incorrect profile values will not select the intended software groups.

## Windows

`windows/install-windows-profile.ps1` uses current-user Scoop installations for
both Windows profiles. Existing Scoop packages are skipped; upgrades remain a
separate operation. It requires an explicit profile when invoked directly:

```powershell
./windows/install-windows-profile.ps1 -Profile windows-work

# Optional subset: common, ai, or desktop
./windows/install-windows-profile.ps1 -Profile windows-work -Groups desktop
```

- **Both:** Git, Nushell, CLI/build/language tools, JetBrains Mono Nerd Font,
  VS Code, IDEA, WezTerm, PowerShell, Kanata, Komorebi, whkd, YASB, AutoHotkey,
  PowerToys, WinMerge, and AI tooling.
- **Personal only:** Brave, WizTree, Cava configuration.
- **Work only:** DBeaver, SQL Developer, Bruno, Altair; pgAdmin is manual.
- **Neither:** Zed.

Node LTS and npm come from **fnm**, not a direct Node package. Pi uses the
standalone Scoop package; extensions and skills come from the repo manifests.
Ensure shell startup initializes fnm and exposes the required tool directories.

The installer reports skipped items and failures; failures produce a nonzero
exit status. It does not elevate, install Scoop packages globally, or bypass
execution policy. If corporate policy prevents installation, arrange it with IT.
Installing an app does not grant access to elevated windows or privileged hooks.

Manual exceptions:
- **Cava:** no verified official Scoop manifest was found.
- **pgAdmin on work:** its nonportable installer is not assumed to be admin-free.
- **Forgejo MCP on Windows:** build/install manually; the config is retained.
- Credentials, logins, service registration, and privileged input setup remain local.

If Windows symlinks are unavailable, the repository also has a fallback linker:

```powershell
./windows/link-windows-dotfiles.ps1 -Profile windows-work -WhatIf
./windows/link-windows-dotfiles.ps1 -Profile windows-work
```

It uses junctions for directories and hard links for files when symlinks fail.
Hard links require source and destination on the same volume. Review its plan
first; it supports this repository's selectors, not arbitrary Rotz syntax.

## Linux Personal

`linux/install-arch-profile.sh` supplies `common`, `cli`, `ai`, and `wayland`
groups. It bootstraps paru when needed and leaves AUR review enabled. Review
third-party package builds before approving them; sudo is used where required.

- **CLI:** Git, Nushell, lazygit, fd, jq, fzf, ripgrep, zoxide, bat, eza, lf,
  Neovim, archive tools, Neofetch, tmux/plugins, sesh, and other CLI utilities.
- **Runtimes:** Rust, Go, JDK 11, uv/Python, fnm-managed Node LTS/npm.
- **Desktop:** WezTerm, VS Code, IDEA, Kanata, Cava, Wallust, and the approved
  Hyprland/Wayland components, including swaync and hyprlock.
- **Excluded:** Fish, Zed, Pywal, Dunst, and swaylock. Their source configs are
  preserved, but the profile does not install/link them.

The old `install.sh` and `linux/arch-install.sh` are legacy broad bootstraps,
not profile-aware entry points. Use Rotz/the profile installer for this setup.

**Theme caveat:** the proposed Rofi/Hyprlock Wallust migration was intentionally
removed. Those configs still reference Pywal-generated cache files, while Pywal
is excluded from installation. Supply the expected palette files or adjust the
themes manually on a fresh machine; this setup does not resolve that dependency.

## WSL

`linux/install-wsl.sh` supports Ubuntu 22.04+ on x86_64/ARM64. It installs tools,
not dotfile links, and does not change your login shell or WSL settings.
It requires sudo for base Ubuntu packages; enable repositories providing `unrar`
(multiverse) and `tldr` (universe).

```sh
bash linux/install-wsl.sh --dry-run
bash linux/install-wsl.sh

# Retry a subset, or explicitly refresh selected managed installations:
bash linux/install-wsl.sh --only mcp,neovim
bash linux/install-wsl.sh --upgrade --only node,ai,mcp,skills
```

WSL receives CLI tools/runtimes and AI tooling, not Hyprland, Waybar, GUI apps,
display tools, or desktop config links. LF uses textual previews and guards GUI
actions; Neofetch uses ASCII. Browser downloads are excluded by default; the
standalone script's browser opt-in is outside the normal CLI-only profile.

After installation, from Bash:

```sh
source "${XDG_STATE_HOME:-$HOME/.local/state}/wsl-tools/env.sh"
nu
```

The generated environment is not automatically appended to shell startup.
Source it in future terminals or deliberately add it to your startup yourself.
Tools generally live under `~/.local/bin` and `~/.local/share/wsl-tools`;
npm tools use `$XDG_DATA_HOME/npm/bin`. Logs, receipts, and `env.sh` are under
`${XDG_STATE_HOME:-$HOME/.local/state}/wsl-tools`.

Reruns skip completed managed installations. Failed tools are reported and
block their dependents, while independent tools continue. Inspect the tool log
before retrying. Existing unmanaged binaries are not silently replaced, old
release trees are retained, and multi-tool installation is not transactional.
Downloads require access to upstream GitHub/npm/PyPI/Go/Forgejo services;
checksums are verified where supplied, otherwise HTTPS-only verification is
reported. ARM64 paths need validation on actual hardware.

## Local setup notes

- tmux config files are linked individually to preserve downloaded plugins.
  Inspect/migrate any old whole-directory tmux symlink before relinking.
- AI provider authentication, model availability, and MCP tokens are local.
- Nushell clipboard aliases may need `clip.exe` for Windows clipboard integration
  from WSL. No X11/Wayland clipboard tool is installed there.
- Retired config files/software are not automatically deleted from your home.
- Automated tests have been removed. Use dry-run plans and syntax checks, then
  validate installation on each target machine before relying on it.
