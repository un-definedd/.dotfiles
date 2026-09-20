#!/usr/bin/env bash
# Only linux-personal invokes this installer. Run as an ordinary user.
set -Eeuo pipefail

REPO=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)

ensure_paru() (
    command -v paru >/dev/null && exit 0

    sudo pacman -S --needed git base-devel

    tmp=$(mktemp -d)
    trap 'rm -rf -- "$tmp"' EXIT

    git clone https://aur.archlinux.org/paru.git "$tmp/paru"
    cd "$tmp/paru"
    makepkg -si
)

packages() {
    ensure_paru

    # Keep AUR review enabled.
    paru -S --needed "$@"
}

node_env() {
    eval "$(fnm env --shell bash)"

    local version
    version=$(curl -fsSL https://nodejs.org/dist/index.json | jq -er '[.[] | select(.lts | type == "string")][0].version')
    [[ $version =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]

    fnm install "$version"
    fnm use "$version"
    fnm default "$version"
}

install_common() {
    packages git lazygit nushell kanata-bin wezterm cava visual-studio-code-bin intellij-idea-community-edition wallust
}

install_cli() {
    packages fd lf neofetch tmux fzf ripgrep bat eza zoxide jq tldr trash-cli tree \
        unzip zip unrar glow gum neovim curl fnm go uv rust jdk11-openjdk base-devel sesh

    node_env
    uv python install

    # Install plugins outside the versioned config tree.
    local repo name dest

    while read -r repo; do
        name=${repo##*/}
        dest="$HOME/.config/tmux/plugins/$name"
        [[ -e $dest ]] || git clone --depth 1 "https://github.com/$repo.git" "$dest"
    done < <(awk '/^set -g @plugin / {gsub(/\047/, "", $4); print $4}' "$REPO/linux/tmux/tmux.conf")
}

install_ai() {
    packages fnm jq curl git uv go ffmpeg

    node_env

    npm install --global --ignore-scripts @earendil-works/pi-coding-agent context-mode

    mapfile -t extensions < <(jq -r '.packages[] | sub("^npm:"; "")' "$REPO/common/ai/pi/settings.json")
    npm install --prefix "$HOME/.pi/agent/npm" --ignore-scripts --no-audit --no-fund "${extensions[@]}"

    uv tool install 'markitdown[all]'
    uv tool install markitdown-mcp

    local entry repo

    while IFS= read -r entry; do
        repo=$(jq -r .repo <<< "$entry")
        mapfile -t skills < <(jq -r '.skills[]' <<< "$entry")
        npx --yes skills@latest add "$repo" --global --yes --copy --agent pi --skill "${skills[@]}"
    done < <(jq -c '.[]' "$REPO/common/ai/skills/skills.json")

    (
        tmp=$(mktemp -d)
        trap 'rm -rf -- "$tmp"' EXIT

        git clone --depth 1 https://git.b4mad.industries/agentic-forges/forgejo-mcp.git "$tmp/forgejo"
        cd "$tmp/forgejo"
        mkdir -p "$HOME/.local/bin"
        GOBIN="$HOME/.local/bin" go install .
    )
}

install_wayland() {
    packages hyprland hyprpicker hypridle hyprlock hyprpolkitagent hyprdynamicmonitors-bin \
        waybar swaync wlogout rofi-wayland rofimoji swappy wev wayland-protocols \
        wl-clipboard wlr-randr cliphist grim slurp nwg-displays sddm qt6-svg \
        qt6-virtualkeyboard qt6-multimedia-ffmpeg gnome-keyring libsecret playerctl brillo awww-git
}

if (($# == 0)); then
    echo 'Usage: install-arch-profile.sh common|cli|ai|wayland [...]' >&2
    exit 2
fi

# Validate the entire request before any installation.
for group in "$@"; do
    case "$group" in
        common|cli|ai|wayland) ;;
        *)
            echo "Unknown group: $group" >&2
            exit 2
            ;;
    esac
done

(( EUID != 0 )) || { echo 'Run as an ordinary user, not root.' >&2; exit 1; }

for group in "$@"; do
    "install_$group"
done
