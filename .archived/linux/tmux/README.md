# tmux

Archived tmux setup. chezmoi no longer installs any of it.

## Restore

```bash
mkdir -p ~/.config/tmux/plugins
cp tmux.conf ~/.config/tmux/tmux.conf
git clone --depth 1 https://github.com/tmux-plugins/tpm ~/.config/tmux/plugins/tpm
tmux new -d -s setup
~/.config/tmux/plugins/tpm/bin/install_plugins
tmux kill-session -t setup
```

`install_plugins` clones every `set -g @plugin` line in `tmux.conf`
(vim-tmux-navigator, tmux-fzf-url, tmux-fuzzback). Inside tmux, `prefix + I`
does the same and `prefix + U` updates them. The prefix is `Ctrl+Space`.

## Other tools the config calls

| Tool | Used by | Install |
|---|---|---|
| `sesh` | `prefix + f` session picker | `"aqua:joshmedeski/sesh"` in the mise config |
| `fzf-tmux` | `prefix + f` popup | ships with the Arch `fzf` package; the mise `fzf` lacks it, so either download `bin/fzf-tmux` from the fzf repo into `~/.local/bin` or change the call to `fzf --tmux 55%,60%` |
| `lazygit` | `prefix + g` popup | mise |
| `fzf`, `fd`, `nvim` | pane picker, sesh find, scrollback in nvim | mise or pacman |

## Theme colours

`tmux.conf` sources `~/.config/tmux/wallust.conf` if it exists. To make it
follow the theme again:

1. Copy `wallust-template.conf` to
   `home/dot_config/wallust/templates/tmux.conf`.
2. Add this entry to `home/.chezmoidata/wallust.yaml`:

   ```yaml
   - name: tmux
     template: tmux.conf
     linux: .config/tmux/wallust.conf
     wsl: true
   ```

3. Add `tmux source-file -q ~/.config/tmux/wallust.conf 2>/dev/null` near
   the end of `set_theme` (and `wallust-sync` on WSL) so open sessions
   reload.
