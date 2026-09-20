Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope CurrentUser
Invoke-RestMethod -Uri https://get.scoop.sh | Invoke-Expression

# Add required buckets
scoop bucket add extras
scoop bucket add java
scoop bucket add nonportable
scoop bucket add nerd-fonts

# CLI

scoop install main/git
scoop install main/fd
scoop install main/jq
scoop install main/fzf
scoop install main/eza
scoop install main/ripgrep
scoop install main/zoxide
scoop install main/nu
scoop install main/pi-coding-agent
scoop install main/gh
scoop install main/bat
scoop install extras/lazygit
scoop install main/winfetch
scoop install main/lf
scoop install main/neovim
scoop install main/unzip
scoop install main/trashy
scoop install nerd-fonts/JetBrains-Mono
scoop install main/lsd

## Languages
scoop install java/openjdk11
scoop install main/go
scoop install main/rust
scoop install main/fnm
scoop install main/uv

## Build / system tools
scoop install main/gcc
scoop install main/curl
scoop install main/make
scoop install main/mingw

# GUI

scoop install extras/idea
scoop install extras/vscode
scoop install extras/komorebi
scoop install extras/kanata
scoop install extras/wezterm
scoop install extras/yasb
scoop install extras/autohotkey
scoop install extras/powertoys
scoop install extras/brave
scoop install extras/dbeaver
scoop install extras/sqldeveloper
scoop install extras/bruno
scoop install extras/altair
scoop install extras/winmerge
scoop install extras/wiztree

scoop install nonportable/pgadmin4-np
