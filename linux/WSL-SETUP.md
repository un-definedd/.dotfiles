# Ubuntu / WSL tooling bootstrap

`install-wsl.sh` installs software, not dotfiles. Run it **inside Ubuntu as your normal user**, not through `sudo bash`. It targets Ubuntu 22.04+ on x86_64 or ARM64. WSL2 is recommended; it does not change WSL settings, systemd, Windows PATH injection, or your login shell.

## Run

You can copy **just `install-wsl.sh`** onto the laptop and run it before cloning this repository. It includes standalone snapshots of the AI skills, Pi packages, and tmux plugins. When run from this repo (or with `--repo-dir PATH`), it reads those declarations from the repo instead.

```bash
# Inspect the selection: no network, sudo, or filesystem changes.
bash install-wsl.sh --dry-run

# Install everything. One initial sudo authentication; logs show progress paths.
bash install-wsl.sh

# Optional: download the browser and install its system libraries.
bash install-wsl.sh --with-browser

# Install/retry a subset; required tools are selected automatically.
bash install-wsl.sh --only mcp,neovim

# Deliberately refresh selected installations to current releases.
bash install-wsl.sh --upgrade --only node,ai,mcp,skills
```

From the repository root, use `bash linux/install-wsl.sh` instead.

Once finished, **from Bash**:

```bash
source "${XDG_STATE_HOME:-$HOME/.local/state}/wsl-tools/env.sh"
nu
```

The generated file exports PATH, fnm, Java, Go, uv, and npm locations. It is **not** appended to `.bashrc`, `.profile`, or Nushell configuration. For future terminals, source it again or deliberately add that source command to your Bash startup yourself. A later Windows Terminal profile should launch WSL through a shell that loads this environment before executing `nu`.

## What gets installed

| Software | Source / version policy |
| --- | --- |
| Nushell, lazygit, fd, lf, zoxide, ripgrep, bat, jq, fzf | Latest stable official GitHub release binaries |
| Neovim | Latest stable official tarball, including its runtime; no AppImage/FUSE |
| fnm / Node / npm | Latest fnm binary; latest Node **LTS**, with its bundled npm; fnm default selected |
| tmux | Latest stable source release, built against Ubuntu's libevent/ncurses |
| sesh | Latest Go module release, built locally |
| rotz | Latest stable official Linux binary (x86_64 / ARM64); installation only, no linking or migration |
| JDK | Latest Eclipse Temurin **11** HotSpot JDK patch; all JDK commands through `JAVA_HOME/bin` |
| Go | Latest stable official archive |
| uv / Python | Latest uv binary; latest stable uv-managed Python, with user-local `python`/`python3`; Ubuntu's Python stays intact |
| Neofetch | Ubuntu package when available; otherwise archived upstream 7.1.0 script |
| TPM / plugins | Configured GitHub plugin checkouts; tmux-thumbs plugin and both binaries pinned to the same stable release |
| Pi | `@earendil-works/pi-coding-agent` from npm |
| Pi extensions | `pi-subagents`, `pi-web-access`, `pi-mcp-adapter`, `context-mode`, or repo's npm package list |
| MCP tooling | `context-mode`; uv tools `markitdown[all]` and `markitdown-mcp`; Forgejo MCP built from the repo's documented upstream |
| AI skills | `common/ai/skills/skills.json`, installed globally **for Pi**, using copies rather than skill symlinks |
| Browser CLI | `agent-browser` npm package; actual browser download only with `--with-browser` or `--only browser` |

Base Ubuntu dependencies include Git, curl, certificates, jq (for bootstrapping), build tools, Python/venv, libevent/ncurses headers, archive tools, `file`, `less`, man pages, trash-cli, `xclip`, and `wl-clipboard`. These use apt versions rather than source builds. The MCP group additionally installs ffmpeg for MarkItDown's audio support—not for LF image previews. The script does not run a full system upgrade.

On ARM64, tmux-thumbs has no upstream binary: the installer obtains a checksum-verified rustup bootstrap and installs a minimal stable Rust toolchain in its own data directory to build it. This does not edit your Rust environment or shell startup. ARM64 paths are implemented but have not been tested on ARM hardware.

MCP source: `https://git.b4mad.industries/agentic-forges/forgejo-mcp.git`. No Forgejo token is set. No AI subscription login, MCP registration, browser session, or credential provisioning is performed. Skills are installed as instruction files; their optional external services and project-specific setup are not provisioned.

## Locations and repeat runs

- Commands: `~/.local/bin`; npm commands: `$XDG_DATA_HOME/npm/bin`.
- Releases: `$XDG_DATA_HOME/wsl-tools` (default `~/.local/share/wsl-tools`).
- Node versions: `$XDG_DATA_HOME/fnm`; npm globals remain independent of Node versions.
- Pi extensions: `~/.pi/agent/npm/node_modules`, preinstalled **without** running `pi install` or editing Pi settings.
- TPM/plugins: `~/.config/tmux/plugins`, matching the current tmux configuration.
- Logs, receipts, lock, and generated environment: `$XDG_STATE_HOME/wsl-tools` (default `~/.local/state/wsl-tools`).

Ordinary reruns skip completed managed installations when the expected command exists. Changed repo manifests invalidate the relevant group's receipt. `--upgrade` resolves releases again and updates selected tools **and their prerequisites**. Existing standalone tools installed by other methods do not count as managed installations; a conflicting real file or unrelated symlink in `~/.local/bin` causes a failure instead of being overwritten. npm package installations are reused by name unless upgrading.

A failed base apt setup stops immediately. A failed tool blocks its dependents, but independent tools continue. The final summary reports failures/blocked tools and exits nonzero. Inspect the named log, fix the cause, and rerun `--only TOOL`; use `--upgrade` if retrying a previously completed installation. Keep logs private: third-party installers control their own output.

User-local release trees are staged before activation and older releases are retained. This is **not a transactional rollback system** for npm, uv, apt, or multi-tool groups. No automatic uninstall or old-release pruning is performed. An interrupted first install may require inspecting the failed tool's log and removing only its incomplete managed files before retrying.

## Download trust and unattended behavior

Downloads use official HTTPS sources and verify GitHub SHA256 asset digests or published SHA256 files when available. Go and Temurin archives are checked against their API-provided SHA256 values. A missing upstream checksum produces a warning; a mismatch fails rather than falling back to an unchecked download. These checks detect corruption, not a compromised upstream.

Git checkouts, npm packages, uv packages, and skills remain upstream supply-chain trust decisions. Git refs/module versions and binary versions are recorded where available, but a run is not a fully pinned/reproducible lockfile. In particular, skills and most plugins follow mutable upstream repositories. Source builds and npm lifecycle scripts execute as your user, never as root. Pi's documented npm installation skips lifecycle scripts; context-mode's settings-repair postinstall is also skipped to avoid modifying existing agent configuration (Node LTS supplies its SQLite runtime).

Normal installs need no questions after sudo authentication. Keep the terminal open. Public downloads, npm/PyPI, GitHub, Go's module proxy, and the Forgejo source host must be reachable. GitHub's anonymous API rate limit can require waiting before retrying repeated full upgrades. Standard proxy and certificate environment variables are inherited; certificate verification is never disabled. Some third-party installers may need their own corporate CA configuration.

## Before linking the dotfiles later

The installer intentionally leaves these compatibility decisions alone:

- `linux/dot.yaml` links **the entire tmux directory**. Preserve the existing `~/.config/tmux/plugins` when linking: move it into the destination config tree or adjust your linking scheme. Do not let the linker discard downloaded plugins.
- Nushell's `copy` alias currently calls `clip`, not WSL's `clip.exe`. Adjust that alias later if you want Windows clipboard integration. `xclip` / `wl-copy` require an available X11 / Wayland session (such as WSLg); installing them alone is not enough.
- LF's image preview script assumes Kitty and media utilities, and other commands reference `vscodium`, Wine, and wallpaper helpers. Those are **not installed**. Disable or replace those commands before expecting those features to work. File browsing and archive/trash tooling are provided, not the existing image-preview pipeline.
- Neofetch's config hard-codes `/home/keshav/...` and Kitty image rendering. Use ASCII output or adapt that config.
- tmux's `zsh -ci ftpane` binding references an unprovided command. The installer does not introduce Zsh for that binding.
- Pi's stored model/provider names may not be available to your account. Set those after authentication; the installer does not validate account access.
- No Neovim config exists in this repository. This installs the editor and runtime, not plugins, language servers, formatters, or your preferred editor configuration.

## Checks

```bash
bash -n linux/install-wsl.sh
python3 -B -m unittest discover -s linux/tests -v
shellcheck linux/install-wsl.sh  # optional lint tool
```

The tests are offline, use temporary homes, and never call sudo. They cover selection/dependencies, download verification, failure propagation, receipts/skipping, environment quoting, activation, and preservation of unrelated files. A full apt/bootstrap run still needs validation on the target WSL installation.
