#!/usr/bin/env bash
# Ubuntu WSL tooling only: no dotfile links, shell changes, authentication or services.
set -Eeuo pipefail

TOOLS=(jq lazygit nushell fd neofetch fnm node lf tmux zoxide ripgrep jdk go uv python bat fzf sesh tpm ai mcp skills neovim rotz rust eza glow gum)
UPGRADE=0
DRY_RUN=0
BROWSER=0
ONLY=
REPO_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)

usage() {
    printf '%s\n' 'Usage: bash install-wsl.sh [--dry-run] [--upgrade] [--only tool,tool] [--with-browser]' \
        '                          [--repo-dir PATH]' \
        'Run as your ordinary WSL user, not root. Ubuntu 22.04+; x86_64/aarch64.' \
        'Dependencies are included automatically. --upgrade refreshes selected tools.' \
        "Tools: ${TOOLS[*]}" 'Optional tool: browser (also enabled by --with-browser)'
}

fail() {
    printf 'ERROR: %s\n' "$*" >&2
    exit 1
}

log() {
    printf '%s\n' "$*" >&2
}

parse_args() {
    while (($#)); do
        case "$1" in
            --upgrade) UPGRADE=1 ;;
            --dry-run) DRY_RUN=1 ;;
            --with-browser) BROWSER=1 ;;
            --only|--repo-dir)
                (($# >= 2)) && [[ -n $2 && $2 != --* ]] || fail "$1 needs a value"

                if [[ $1 == --only ]]; then
                    ONLY=$2
                else
                    REPO_DIR=$2
                fi

                shift ;;
            -h|--help) usage; exit 0 ;;
            *) fail "Unknown option: $1" ;;
        esac

        shift
    done
}

deps() {
    case "$1" in
        node) echo fnm ;;
        eza) echo rust ;;
        glow|gum) echo go ;;
        nushell) echo 'zoxide fnm' ;;
        python) echo uv ;;
        sesh) echo 'go tmux fzf zoxide fd' ;;
        tpm) echo 'tmux fzf' ;;
        ai|skills) echo node ;;
        mcp) echo 'node python go' ;;
        browser) echo skills ;;
    esac
}

declare -A SELECTED=() STATUS=()
PLAN=()

select_tool() {
    local tool=$1 dep

    [[ " ${TOOLS[*]} browser " == *" $tool "* ]] || fail "Unknown tool: $tool"
    [[ ${SELECTED[$tool]:-} ]] && return 0

    SELECTED[$tool]=1

    for dep in $(deps "$tool"); do
        select_tool "$dep"
    done

    PLAN+=("$tool")
}

make_plan() {
    local tool
    local -a requested

    if [[ -n $ONLY ]]; then
        [[ $ONLY != ,* && $ONLY != *, && $ONLY != *,,* ]] || fail 'Empty --only entry'
        IFS=, read -r -a requested <<< "$ONLY"
    else
        requested=("${TOOLS[@]}")
    fi

    for tool in "${requested[@]}"; do
        select_tool "$tool"
    done

    if ((BROWSER)); then
        select_tool browser
    fi
}

setup_paths() {
    export XDG_DATA_HOME=${XDG_DATA_HOME:-$HOME/.local/share}
    export XDG_CACHE_HOME=${XDG_CACHE_HOME:-$HOME/.cache}
    export XDG_STATE_HOME=${XDG_STATE_HOME:-$HOME/.local/state}

    BIN=$HOME/.local/bin
    ROOT=$XDG_DATA_HOME/wsl-tools
    STATE=$XDG_STATE_HOME/wsl-tools

    export FNM_DIR=$XDG_DATA_HOME/fnm
    export JAVA_HOME=$ROOT/jdk/current
    export GOPATH=${GOPATH:-$XDG_DATA_HOME/go}
    export GOBIN=$BIN

    export UV_TOOL_BIN_DIR=$BIN
    export UV_PYTHON_BIN_DIR=$BIN

    export npm_config_prefix=$XDG_DATA_HOME/npm
    export npm_config_cache=$XDG_CACHE_HOME/npm

    export PATH="$BIN:$HOME/.cargo/bin:$npm_config_prefix/bin:$FNM_DIR/aliases/default/bin:$JAVA_HOME/bin:$ROOT/go/current/bin:$PATH"

    export GIT_TERMINAL_PROMPT=0
    export PIP_NO_INPUT=1
    export CI=1
}

fetch() {
    # Corporate proxy/CA variables are inherited. No insecure TLS fallback.
    curl --fail --show-error --silent --location --retry 3 --connect-timeout 20 \
        --max-time 900 --proto '=https' --proto-redir '=https' "$1" -o "$2"
}

verify() {
    local file=$1 hash=$2

    [[ $hash =~ ^[a-fA-F0-9]{64}$ ]] || fail "Invalid SHA256 for $file"
    printf '%s  %s\n' "$hash" "$file" | sha256sum --check --status || fail "Checksum mismatch: $file"
}

release() {
    fetch "https://api.github.com/repos/$1/releases/latest" "$WORK/release.json"
    TAG=$(jq -er '.tag_name' "$WORK/release.json")
    [[ $(jq -r '.prerelease' "$WORK/release.json") == false ]] || fail 'Expected a stable release'
    VERSION=${TAG#v}
}

asset() {
    local name=$1 url digest sums checksum hash

    url=$(jq -er --arg n "$name" '.assets[] | select(.name == $n) | .browser_download_url' "$WORK/release.json")
    fetch "$url" "$WORK/$name"

    digest=$(jq -r --arg n "$name" '.assets[] | select(.name == $n) | .digest // empty' "$WORK/release.json")
    if [[ $digest == sha256:* ]]; then
        verify "$WORK/$name" "${digest#sha256:}"
    else
        checksum=$(jq -r --arg n "$name" '[.assets[].name | select(. == ($n+".sha256") or . == ($n+".sha256sum") or test("(?i)^(sha256sums?(\\.txt)?|sha256\\.sum|checksums\\.txt|.*_checksums\\.txt)$"))][0] // empty' "$WORK/release.json")
        if [[ -n $checksum ]]; then
            sums=$(jq -er --arg n "$checksum" '.assets[] | select(.name == $n) | .browser_download_url' "$WORK/release.json")
            fetch "$sums" "$WORK/checksums"
            hash=$(awk -v n="$name" '($2 == n || $2 == "*"n || $2 == "./"n) {print $1; exit}' "$WORK/checksums")

            if [[ -z $hash && $checksum == "$name".* ]]; then
                hash=$(awk 'NR == 1 && NF == 1 {print $1}' "$WORK/checksums")
            fi

            verify "$WORK/$name" "$hash"
        else
            log "WARNING: $name has no published SHA256/digest; HTTPS verification only."
        fi
    fi

    printf '%s\t%s\n' "$url" "${digest:-published-checksum-or-HTTPS-only}" >> "$WORK/sources"
}

link_bin() {
    local target=$1 name=$2 old

    if [[ -e $BIN/$name || -L $BIN/$name ]]; then
        old=$(readlink "$BIN/$name" || true)
        [[ $old == "$ROOT/"* ]] || fail "Refusing to replace unmanaged $BIN/$name"
    fi

    ln -sfn "$target" "$BIN/$name"
}

activate() {
    local name=$1 tree=$2 dest

    mkdir -p "$ROOT/$name"
    [[ ! -e $ROOT/$name/current || -L $ROOT/$name/current ]] || fail "Unmanaged $ROOT/$name/current"

    dest=$(mktemp -d "$ROOT/$name/release.XXXXXXXX")
    cp -a "$tree/." "$dest/"

    ln -s "$dest" "$ROOT/$name/.current.$$"
    mv -Tf "$ROOT/$name/.current.$$" "$ROOT/$name/current"
    # Old releases are retained deliberately; no destructive upgrade cleanup.
}

unpack() {
    mkdir -p "$WORK/unpacked"

    case "$1" in
        *.zip) unzip -q "$WORK/$1" -d "$WORK/unpacked" ;;
        *) tar --no-same-owner -xf "$WORK/$1" -C "$WORK/unpacked" ;;
    esac
}

find_binary() {
    local -a files

    mapfile -t files < <(find "$WORK/unpacked" -type f -name "$1")
    ((${#files[@]} == 1)) || fail "Expected exactly one $1 binary, found ${#files[@]}"
    printf '%s\n' "${files[0]}"
}

github_cli() {
    local tool=$1 repo name cmd probe=--version binary

    case "$tool" in
        nushell) repo=nushell/nushell; cmd=nu ;;
        fd) repo=sharkdp/fd; cmd=fd ;;
        bat) repo=sharkdp/bat; cmd=bat ;;
        ripgrep) repo=BurntSushi/ripgrep; cmd=rg ;;
        lazygit) repo=jesseduffield/lazygit; cmd=lazygit ;;
        lf) repo=gokcehan/lf; cmd=lf; probe=-version ;;
        zoxide) repo=ajeetdsouza/zoxide; cmd=zoxide ;;
        fzf) repo=junegunn/fzf; cmd=fzf ;;
        fnm) repo=Schniz/fnm; cmd=fnm ;;
        uv) repo=astral-sh/uv; cmd=uv ;;
        jq) repo=jqlang/jq; cmd=jq ;;
        neovim) repo=neovim/neovim; cmd=nvim ;;
        rotz) repo=volllly/rotz; cmd=rotz ;;
    esac

    release "$repo"

    case "$tool" in
        nushell) name="nu-$VERSION-$RUST_ARCH-unknown-linux-gnu.tar.gz" ;;
        fd|bat) name="$tool-$TAG-$RUST_ARCH-unknown-linux-musl.tar.gz" ;;
        ripgrep) name="ripgrep-$VERSION-$RUST_ARCH-unknown-linux-musl.tar.gz" ;;
        lazygit) name="lazygit_${VERSION}_linux_${LAZY_ARCH}.tar.gz" ;;
        lf) name="lf-linux-$GO_ARCH.tar.gz" ;;
        zoxide) name="zoxide-$VERSION-$RUST_ARCH-unknown-linux-musl.tar.gz" ;;
        fzf) name="fzf-$VERSION-linux_$GO_ARCH.tar.gz" ;;
        fnm) name=$FNM_ASSET ;;
        uv) name="uv-$RUST_ARCH-unknown-linux-musl.tar.gz" ;;
        jq) name="jq-linux-$GO_ARCH" ;;
        neovim) name="nvim-linux-$LAZY_ARCH.tar.gz" ;;
        rotz) name="rotz-$RUST_ARCH-unknown-linux-musl.zip" ;;
    esac

    asset "$name"

    if [[ $tool == jq ]]; then
        mkdir -p "$WORK/unpacked"
        cp "$WORK/$name" "$WORK/unpacked/jq"
    else
        unpack "$name"
    fi

    binary=$(find_binary "$cmd")
    chmod +x "$binary"
    "$binary" "$probe"

    if [[ $tool == neovim ]]; then
        activate "$tool" "$(dirname "$(dirname "$binary")")"
        link_bin "$ROOT/$tool/current/bin/nvim" nvim
    else
        mkdir -p "$WORK/bin"
        cp "$binary" "$WORK/bin/$cmd"

        if [[ $tool == uv ]]; then
            cp "$(find_binary uvx)" "$WORK/bin/uvx"
        fi

        if [[ $tool == fzf ]]; then
            fetch "https://raw.githubusercontent.com/junegunn/fzf/$TAG/bin/fzf-tmux" "$WORK/bin/fzf-tmux"
            chmod +x "$WORK/bin/fzf-tmux"
        fi

        activate "$tool" "$WORK/bin"
        link_bin "$ROOT/$tool/current/$cmd" "$cmd"

        if [[ $tool == uv ]]; then
            link_bin "$ROOT/$tool/current/uvx" uvx
        fi

        if [[ $tool == fzf ]]; then
            link_bin "$ROOT/$tool/current/fzf-tmux" fzf-tmux
        fi
    fi
}

install_go() {
    local file hash

    fetch 'https://go.dev/dl/?mode=json' "$WORK/go.json"
    VERSION=$(jq -er 'map(select(.stable))[0].version' "$WORK/go.json")
    file=$(jq -er --arg a "$GO_ARCH" 'map(select(.stable))[0].files[] | select(.os=="linux" and .arch==$a and .kind=="archive") | .filename' "$WORK/go.json")
    hash=$(jq -er --arg n "$file" '.[].files[] | select(.filename==$n) | .sha256' "$WORK/go.json")

    fetch "https://go.dev/dl/$file" "$WORK/$file"
    verify "$WORK/$file" "$hash"
    unpack "$file"
    "$WORK/unpacked/go/bin/go" version

    activate go "$WORK/unpacked/go"
    link_bin "$ROOT/go/current/bin/go" go
    link_bin "$ROOT/go/current/bin/gofmt" gofmt
}

install_jdk() {
    local url hash

    fetch "https://api.adoptium.net/v3/assets/latest/11/hotspot?architecture=$JAVA_ARCH&image_type=jdk&os=linux&vendor=eclipse" "$WORK/java.json"
    url=$(jq -er '.[0].binary.package.link' "$WORK/java.json")
    hash=$(jq -er '.[0].binary.package.checksum' "$WORK/java.json")
    VERSION=$(jq -er '.[0].version.semver' "$WORK/java.json")

    fetch "$url" "$WORK/jdk.tar.gz"
    verify "$WORK/jdk.tar.gz" "$hash"
    unpack jdk.tar.gz

    local java
    java=$(find_binary java)
    "$java" -version

    activate jdk "$(dirname "$(dirname "$java")")"
    # JAVA_HOME/bin exports the complete JDK, not only java/javac.
}

install_node() {
    eval "$(fnm env --shell bash)"

    # Resolve once so install/use/default all select the same LTS release.
    # `fnm use` does not support the `--lts` flag accepted by `fnm install`.
    fetch "${FNM_NODE_DIST_MIRROR:-https://nodejs.org/dist}/index.json" "$WORK/node-index.json"
    VERSION=$(jq -er '[.[] | select(.lts | type == "string")][0].version' "$WORK/node-index.json")
    [[ $VERSION =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail 'Invalid Node LTS version'

    fnm install "$VERSION"
    fnm use "$VERSION"
    fnm default "$VERSION"

    node --version
    npm --version
}

install_rust() {
    # Reuse an existing toolchain; otherwise install without editing shell startup.
    if [[ ! -x $HOME/.cargo/bin/rustup ]]; then
        local url="https://static.rust-lang.org/rustup/dist/$RUST_ARCH-unknown-linux-gnu/rustup-init"
        fetch "$url" "$WORK/rustup-init"
        fetch "$url.sha256" "$WORK/rustup.sha256"
        verify "$WORK/rustup-init" "$(awk 'NR == 1 {print $1}' "$WORK/rustup.sha256")"
        chmod +x "$WORK/rustup-init"
        "$WORK/rustup-init" -y --profile minimal --no-modify-path
    fi
    VERSION=$("$HOME/.cargo/bin/rustc" --version)
}

install_eza() {
    "$HOME/.cargo/bin/cargo" install --locked eza
    VERSION=$("$HOME/.cargo/bin/eza" --version | head -1)
}

install_glow() {
    go install github.com/charmbracelet/glow/v2@latest
    VERSION=$(glow --version)
}

install_gum() {
    go install github.com/charmbracelet/gum@latest
    VERSION=$(gum --version)
}

install_python() {
    # No /usr/bin replacement and no system pip operations.
    uv python install --default
    VERSION=$(uv python find --managed-python)
    "$VERSION" --version
}

install_tmux() {
    release tmux/tmux

    local name="tmux-$VERSION.tar.gz" source
    asset "$name"
    unpack "$name"
    source=$WORK/unpacked/tmux-$VERSION

    mkdir -p "$ROOT/tmux"
    local dest
    dest=$(mktemp -d "$ROOT/tmux/build.XXXXXXXX")

    (
        cd "$source"
        ./configure --prefix="$dest"
        make -j "$JOBS"
        make install
    )

    "$dest/bin/tmux" -V
    link_bin "$dest/bin/tmux" tmux
}

install_neofetch() {
    if apt-cache show neofetch >/dev/null 2>&1; then
        sudo -n env DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends neofetch
        VERSION=ubuntu-package
    else
        # Upstream is archived; use its final release rather than a moving fork.
        fetch 'https://raw.githubusercontent.com/dylanaraps/neofetch/7.1.0/neofetch' "$WORK/neofetch"
        chmod +x "$WORK/neofetch"
        bash -n "$WORK/neofetch"

        mkdir "$WORK/tree"
        cp "$WORK/neofetch" "$WORK/tree/"
        activate neofetch "$WORK/tree"
        link_bin "$ROOT/neofetch/current/neofetch" neofetch

        VERSION=7.1.0
        log 'WARNING: archived Neofetch script has HTTPS verification only.'
    fi
}

install_sesh() {
    GOBIN=$WORK go install github.com/joshmedeski/sesh/v2@latest
    "$WORK/sesh" --version

    mkdir "$WORK/tree"
    cp "$WORK/sesh" "$WORK/tree/"
    activate sesh "$WORK/tree"
    link_bin "$ROOT/sesh/current/sesh" sesh

    VERSION=$(go version -m "$WORK/sesh" | awk '$1=="mod" {print $3}')
}

clone_plugin() {
    local repo=$1 dest=$2 ref=${3:-}

    if [[ -e $dest ]]; then
        [[ -d $dest/.git ]] || fail "Not a git checkout: $dest"
        [[ $(git -C "$dest" remote get-url origin) == "https://github.com/$repo.git" ]] || fail "Unexpected origin: $dest"
        [[ -z $(git -C "$dest" status --porcelain) ]] || fail "Local changes in $dest; refusing update"

        if [[ -n $ref ]]; then
            git -C "$dest" fetch --depth 1 origin "refs/tags/$ref"
            git -C "$dest" checkout --detach FETCH_HEAD
        elif ((UPGRADE)); then
            git -C "$dest" pull --ff-only
        fi
    elif [[ -n $ref ]]; then
        git clone --depth 1 --branch "$ref" "https://github.com/$repo.git" "$dest"
    else
        git clone --depth 1 "https://github.com/$repo.git" "$dest"
    fi

    printf '%s\t%s\n' "$repo" "$(git -C "$dest" rev-parse HEAD)" >> "$WORK/sources"
}

install_tpm() {
    local repo name
    local plugins=$HOME/.config/tmux/plugins
    local -a repos=(tmux-plugins/tpm tmux-plugins/tmux-sensible christoomey/vim-tmux-navigator wfxr/tmux-fzf-url fcsonline/tmux-thumbs roosta/tmux-fuzzback)

    if [[ -f $REPO_DIR/linux/tmux/tmux.conf ]]; then
        mapfile -t repos < <(awk '/^set -g @plugin / {gsub(/\047/, "", $4); print $4}' "$REPO_DIR/linux/tmux/tmux.conf")
    fi

    mkdir -p "$plugins"

    for repo in "${repos[@]}"; do
        [[ $repo =~ ^[a-zA-Z0-9_.-]+/[a-zA-Z0-9_.-]+$ ]] || fail "Unsupported plugin: $repo"
        name=${repo##*/}

        if [[ $repo == fcsonline/tmux-thumbs ]]; then
            release "$repo"
            clone_plugin "$repo" "$plugins/$name" "$TAG"
        else
            clone_plugin "$repo" "$plugins/$name"
        fi
    done

    # Pin thumbs' plugin and its two binaries to the same release.
    release fcsonline/tmux-thumbs
    mkdir "$WORK/thumbs"

    if [[ $RUST_ARCH == x86_64 ]]; then
        name="tmux-thumbs_${VERSION}_x86_64-unknown-linux-musl.tar.gz"
        asset "$name"
        unpack "$name"
        cp "$(find_binary tmux-thumbs)" "$(find_binary thumbs)" "$WORK/thumbs/"
    else
        # No upstream ARM binary. Install an isolated minimal Rust toolchain to build it.
        export RUSTUP_HOME=$ROOT/rustup CARGO_HOME=$ROOT/cargo

        if [[ ! -x $CARGO_HOME/bin/rustup ]]; then
            local url=https://static.rust-lang.org/rustup/dist/aarch64-unknown-linux-gnu/rustup-init
            fetch "$url" "$WORK/rustup-init"
            fetch "$url.sha256" "$WORK/rustup.sha256"
            verify "$WORK/rustup-init" "$(awk 'NR==1 {print $1}' "$WORK/rustup.sha256")"
            chmod +x "$WORK/rustup-init"
            "$WORK/rustup-init" -y --profile minimal --no-modify-path --default-toolchain stable
        elif ((UPGRADE)); then
            "$CARGO_HOME/bin/rustup" update stable
        fi

        PATH="$CARGO_HOME/bin:$PATH" CARGO_TARGET_DIR="$WORK/target" \
            "$CARGO_HOME/bin/cargo" build --release --locked --manifest-path "$plugins/tmux-thumbs/Cargo.toml"
        cp "$WORK/target/"release/{tmux-thumbs,thumbs} "$WORK/thumbs/"
    fi

    chmod +x "$WORK/thumbs/"*
    "$WORK/thumbs/thumbs" --version
    activate tmux-thumbs "$WORK/thumbs"
    link_bin "$ROOT/tmux-thumbs/current/tmux-thumbs" tmux-thumbs

    mkdir -p "$plugins/tmux-thumbs/target/release"
    for name in thumbs tmux-thumbs; do
        # Plugin-local paths are required by tmux-thumbs.sh.
        [[ ! -e $plugins/tmux-thumbs/target/release/$name || -L $plugins/tmux-thumbs/target/release/$name ]] || fail "Unmanaged plugin binary: $name"
        ln -sfn "$ROOT/tmux-thumbs/current/$name" "$plugins/tmux-thumbs/target/release/$name"
    done

    VERSION=git-checkouts
}

npm_global() {
    local package=$1

    if (( ! UPGRADE )) && [[ -f $npm_config_prefix/lib/node_modules/$package/package.json ]]; then
        return
    fi

    local -a flags=()

    # context-mode's postinstall can heal/edit existing agent settings. Node LTS
    # supplies node:sqlite, so its native-addon repair hook is unnecessary here.
    if [[ $package == @earendil-works/pi-coding-agent || $package == context-mode ]]; then
        flags+=(--ignore-scripts)
    fi

    npm install --global --no-audit --no-fund "${flags[@]}" "$package@latest"
}

install_ai() {
    npm_global @earendil-works/pi-coding-agent

    local -a packages=(pi-subagents pi-web-access pi-mcp-adapter context-mode)
    if [[ -f $REPO_DIR/common/ai/pi/settings.json ]]; then
        jq -e '.packages | all(.[]; type == "string" and startswith("npm:"))' "$REPO_DIR/common/ai/pi/settings.json" >/dev/null
        mapfile -t packages < <(jq -r '.packages[] | sub("^npm:"; "")' "$REPO_DIR/common/ai/pi/settings.json")
    fi

    # Preinstall into Pi's documented npm directory without running `pi install`,
    # which would edit settings.json (possibly a future dotfile symlink).
    local package
    local -a flags

    mkdir -p "$HOME/.pi/agent/npm"

    for package in "${packages[@]}"; do
        if (( ! UPGRADE )) && [[ -f $HOME/.pi/agent/npm/node_modules/$package/package.json ]]; then
            continue
        fi

        flags=()
        if [[ $package == context-mode ]]; then
            flags+=(--ignore-scripts)
        fi

        npm install --prefix "$HOME/.pi/agent/npm" --no-audit --no-fund "${flags[@]}" "$package"
    done

    VERSION=$(npm list -g --depth=0 --json | jq -r '.dependencies["@earendil-works/pi-coding-agent"].version')
}

install_mcp() {
    # markitdown[all]'s audio support uses ffmpeg; this is not an LF preview setup.
    sudo -n env DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends ffmpeg
    npm_global context-mode

    local -a flags=()
    if ((UPGRADE)); then
        flags+=(--upgrade)
    fi

    uv tool install "${flags[@]}" 'markitdown[all]'
    uv tool install "${flags[@]}" markitdown-mcp

    git clone --depth 1 https://git.b4mad.industries/agentic-forges/forgejo-mcp.git "$WORK/source"
    mkdir "$WORK/bin"

    (
        cd "$WORK/source"
        GOBIN=$WORK/bin go install .
    )

    [[ -x $WORK/bin/forgejo-mcp ]] || fail 'Forgejo build did not produce forgejo-mcp'

    VERSION=$(git -C "$WORK/source" rev-parse HEAD)
    activate forgejo-mcp "$WORK/bin"
    link_bin "$ROOT/forgejo-mcp/current/forgejo-mcp" forgejo-mcp
}

skills_manifest() {
    if [[ -f $REPO_DIR/common/ai/skills/skills.json ]]; then
        cp "$REPO_DIR/common/ai/skills/skills.json" "$WORK/skills.json"
    else
        # Standalone snapshot of common/ai/skills/skills.json.
        printf '%s\n' '[
          {"repo":"vercel-labs/agent-browser","skills":["agent-browser"]},
          {"repo":"cursor/plugins","skills":["blast-radius","unslop"]},
          {"repo":"mattpocock/skills","skills":["code-review","codebase-design","grill-me","grill-with-docs","grilling","improve-codebase-architecture","tdd","wait-what","wizard"]},
          {"repo":"vercel-labs/skills","skills":["find-skills"]},
          {"repo":"anthropics/skills","skills":["frontend-design"]},
          {"repo":"vercel-labs/agent-skills","skills":["web-design-guidelines"]},
          {"repo":"safishamsi/graphify","skills":["graphify"]}
        ]' > "$WORK/skills.json"
    fi
}

install_skills() {
    skills_manifest

    local entry repo skill
    local -a names

    jq -e 'type == "array" and all(.[]; (.repo | type == "string") and (.skills | type == "array" and length > 0))' "$WORK/skills.json" >/dev/null

    while IFS= read -r entry; do
        repo=$(jq -r .repo <<< "$entry")
        mapfile -t names < <(jq -r '.skills[]' <<< "$entry")

        npx --yes skills@latest add "$repo" --global --yes --copy --agent pi --skill "${names[@]}"

        for skill in "${names[@]}"; do
            [[ -f $HOME/.pi/agent/skills/$skill/SKILL.md ]] || fail "Skill was not installed for Pi: $skill"
        done
    done < <(jq -c '.[]' "$WORK/skills.json")

    npm_global agent-browser
    cp "$WORK/skills.json" "$STATE/skills.manifest.json"
    VERSION=$(sha256sum "$WORK/skills.json" | cut -d ' ' -f 1)
}

install_browser() {
    agent-browser install --with-deps
    VERSION=chromium
}

input_stamp() {
    local file=

    case "$1" in
        ai) file=$REPO_DIR/common/ai/pi/settings.json ;;
        skills) file=$REPO_DIR/common/ai/skills/skills.json ;;
        tpm) file=$REPO_DIR/linux/tmux/tmux.conf ;;
    esac

    if [[ -n $file && -f $file ]]; then
        sha256sum "$file" | cut -d ' ' -f 1
    else
        printf '%s\n' standalone-v1
    fi
}

ready() {
    [[ -f $STATE/$1.receipt ]] || return 1
    grep -Fxq "input=$(input_stamp "$1")" "$STATE/$1.receipt" || return 1

    case "$1" in
        rust) [[ -x $HOME/.cargo/bin/rustc ]] ;;
        nushell) command -v nu >/dev/null ;;
        ripgrep) command -v rg >/dev/null ;;
        neovim) command -v nvim >/dev/null ;;
        jdk) [[ -x $JAVA_HOME/bin/javac ]] ;;
        node) [[ -x $FNM_DIR/aliases/default/bin/node ]] ;;
        python) [[ -x $BIN/python3 ]] ;;
        fzf) command -v fzf >/dev/null && command -v fzf-tmux >/dev/null ;;
        tpm) [[ -x $HOME/.config/tmux/plugins/tpm/tpm && -x $HOME/.config/tmux/plugins/tmux-thumbs/target/release/thumbs ]] ;;
        ai)
            command -v pi >/dev/null || return 1

            local package
            local -a packages=(pi-subagents pi-web-access pi-mcp-adapter context-mode)
            if [[ -f $REPO_DIR/common/ai/pi/settings.json ]]; then
                mapfile -t packages < <(jq -r '.packages[] | sub("^npm:"; "")' "$REPO_DIR/common/ai/pi/settings.json")
            fi

            for package in "${packages[@]}"; do
                [[ -f $HOME/.pi/agent/npm/node_modules/$package/package.json ]] || return 1
            done
            ;;
        mcp) command -v context-mode >/dev/null && command -v markitdown >/dev/null && command -v markitdown-mcp >/dev/null && command -v forgejo-mcp >/dev/null ;;
        skills)
            command -v agent-browser >/dev/null && [[ -f $STATE/skills.manifest.json ]] || return 1

            local skill
            while IFS= read -r skill; do
                [[ -f $HOME/.pi/agent/skills/$skill/SKILL.md ]] || return 1
            done < <(jq -r '.[].skills[]' "$STATE/skills.manifest.json")
            ;;
        browser) return 0 ;;
        *) command -v "$1" >/dev/null ;;
    esac
}

install_tool() {
    local tool=$1

    WORK=$(mktemp -d "$STATE/work-$tool.XXXXXXXX")
    trap 'rm -rf -- "$WORK"' EXIT

    VERSION=unknown

    case "$tool" in
        jq|lazygit|nushell|fd|lf|zoxide|ripgrep|bat|fzf|fnm|uv|neovim|rotz) github_cli "$tool" ;;
        *) "install_$tool" ;;
    esac

    printf 'version=%s\ninstalled=%s\ninput=%s\n' "$VERSION" "$(date -u +%FT%TZ)" "$(input_stamp "$tool")" > "$WORK/receipt"

    if [[ -f $WORK/sources ]]; then
        cp "$WORK/sources" "$STATE/$tool.sources"
    fi

    mv "$WORK/receipt" "$STATE/$tool.receipt"
}

write_env() {
    # Explicit opt-in via `source`, never append to .profile/.bashrc/env.nu.
    {
        printf '# Generated by install-wsl.sh; source from Bash before starting nu.\n'

        local name
        for name in XDG_DATA_HOME XDG_CACHE_HOME XDG_STATE_HOME FNM_DIR JAVA_HOME GOPATH GOBIN UV_TOOL_BIN_DIR UV_PYTHON_BIN_DIR npm_config_prefix npm_config_cache; do
            printf 'export %s=%q\n' "$name" "${!name}"
        done

        # shellcheck disable=SC2016 # Expand PATH when sourced, not when generated.
        printf 'export PATH=%q:"$PATH"\n' "$BIN:$HOME/.cargo/bin:$npm_config_prefix/bin:$FNM_DIR/aliases/default/bin:$JAVA_HOME/bin:$ROOT/go/current/bin"
    } > "$STATE/env.sh"
}

main() {
    parse_args "$@"
    make_plan

    printf 'Install order: %s\n' "${PLAN[*]}"
    if ((DRY_RUN)); then
        printf 'Mode: %s; browser downloads: %s\n' "$([[ $UPGRADE == 1 ]] && echo upgrade || echo install-missing)" "$([[ ${SELECTED[browser]:-} ]] && echo yes || echo no)"
        return
    fi

    ((EUID != 0)) || fail 'Run as your ordinary WSL user; the script invokes sudo where needed.'
    [[ -f /etc/os-release ]] || fail 'Cannot detect Ubuntu'

    # shellcheck disable=SC1091
    source /etc/os-release
    [[ $ID == ubuntu ]] || fail 'Only Ubuntu is supported'
    [[ ${VERSION_ID%%.*} -ge 22 ]] || fail 'Ubuntu 22.04 or newer is required'

    case $(uname -m) in
        x86_64)
            RUST_ARCH=x86_64
            GO_ARCH=amd64
            LAZY_ARCH=x86_64
            JAVA_ARCH=x64
            FNM_ASSET=fnm-linux.zip
            ;;
        aarch64|arm64)
            RUST_ARCH=aarch64
            GO_ARCH=arm64
            LAZY_ARCH=arm64
            JAVA_ARCH=aarch64
            FNM_ASSET=fnm-arm64.zip
            ;;
        *) fail 'Supported architectures: x86_64, aarch64' ;;
    esac

    [[ -n ${WSL_DISTRO_NAME:-} ]] || log 'WARNING: WSL not detected; proceeding on Ubuntu without WSL configuration changes.'

    setup_paths
    mkdir -p "$BIN" "$ROOT" "$STATE" "$npm_config_prefix" "$npm_config_cache"

    exec 9>"$STATE/install.lock"
    flock -n 9 || fail 'Another installer is running'

    sudo -v

    (
        exec 9>&-
        while sleep 45; do
            sudo -n -v || exit
        done
    ) &
    KEEPALIVE_PID=$!
    trap 'kill "$KEEPALIVE_PID" 2>/dev/null || true' EXIT

    sudo -n env DEBIAN_FRONTEND=noninteractive apt-get update
    sudo -n env DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        ca-certificates curl git jq unzip zip xz-utils tar gzip bzip2 build-essential \
        pkg-config libevent-dev libncurses-dev bison python3 python3-venv \
        file less man-db trash-cli p7zip-full libglib2.0-0 libgomp1 tree unrar tldr

    JOBS=$(nproc)
    ((JOBS <= 8)) || JOBS=8

    write_env
    run_plan
}

run_plan() {
    local tool dep blocked pid rc failures=0

    for tool in "${PLAN[@]}"; do
        blocked=
        for dep in $(deps "$tool"); do
            [[ ${STATUS[$dep]:-} == ok ]] || blocked="$blocked $dep"
        done

        if [[ -n $blocked ]]; then
            STATUS[$tool]=blocked
            log "BLOCKED $tool (dependencies:$blocked)"
            failures=$((failures+1))
            continue
        fi

        if (( ! UPGRADE )) && ready "$tool"; then
            STATUS[$tool]=ok
            log "SKIP $tool (managed installation present)"
            continue
        fi

        log "INSTALL $tool (log: $STATE/$tool.log)"
        # Do not put install_tool in an if/||: Bash would suppress errexit inside it.
        (
            set -Eeuo pipefail
            install_tool "$tool"
        ) > "$STATE/$tool.log" 2>&1 < /dev/null &
        pid=$!

        if wait "$pid"; then
            STATUS[$tool]=ok
            log "OK $tool"
        else
            rc=$?
            STATUS[$tool]=failed
            failures=$((failures+1))

            log "FAILED $tool (exit $rc); see $STATE/$tool.log"
            tail -n 8 "$STATE/$tool.log" >&2
        fi
    done

    printf '\nSummary:\n'
    for tool in "${PLAN[@]}"; do
        printf '  %-12s %s\n' "$tool" "${STATUS[$tool]}"
    done

    printf '\nEnvironment (Bash): source %q\nThen start Nushell: nu\n' "$STATE/env.sh"
    ((failures == 0))
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
    main "$@"
fi
