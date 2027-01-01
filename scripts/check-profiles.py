#!/usr/bin/env python3
"""Exercise chezmoi's platform branches using isolated, synthetic profile data."""

import json
import os
import shutil
import subprocess
import tempfile
import tomllib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
HOME = ROOT / "home"


def check(tmp, platform, profile):
    src = tmp / "src"
    windows = platform == "windows"
    wsl = platform == "wsl"
    personal = profile == "personal"
    desktop = platform == "arch"
    prefix = (
        '{{ $_ := set .chezmoi "os" "windows" }}'
        if windows
        else '{{ $_ := set .chezmoi "osRelease" (dict "id" "arch") }}'
    )
    (src / ".chezmoiignore").write_text(prefix + (HOME / ".chezmoiignore").read_text())
    config = tmp / "test.toml"
    config.write_text(f'[data]\nprofile="{profile}"\nwsl={str(wsl).lower()}\n')
    command = [
        "chezmoi",
        "-S",
        src,
        "-D",
        tmp,
        "-c",
        config,
        "--persistent-state",
        tmp / "state.boltdb",
    ]

    def render(path):
        template = prefix + (src / path).read_text()
        return subprocess.check_output(
            command + ["execute-template"], text=True, input=template
        )

    def script(name):
        return render(next(src.glob(f".chezmoiscripts/*_{name}.*")).relative_to(src))

    files = set(subprocess.check_output(command + ["managed"], text=True).splitlines())
    data = json.loads(subprocess.check_output(command + ["data"]))
    assert (".config/mise/config.toml" in files) == (not windows)
    if not windows:
        tools = tomllib.loads(render("dot_config/mise/config.toml.tmpl"))["tools"]
        groups = data["tools"]
        assert tools["gh"] == groups["shared"]["gh"]
        assert ("claude" in tools) == desktop
        assert ("copilot" in tools) == ("cf" in tools) == (not personal)
        assert ("zig" in tools) == desktop
        assert ("ripgrep" in tools) == wsl
        assert tools["bat"] == (groups["wsl"] if wsl else groups["workstation"])["bat"]
        java = groups["workstation"] if personal else groups["work"]
        assert tools["java"] == java["java"]
    assert "scoop" not in files
    assert (".t3/userdata/client-settings.json" in files) == (not wsl)
    assert (".t3/userdata/desktop-settings.json" in files) == (windows and not personal)
    assert (".t3/userdata/settings.json" in files) == (not windows or personal)
    assert not any(f.startswith(("private-", "key-")) for f in files)
    for name in [
        ".claude",
        ".codex",
        ".gemini",
        ".config/hypr",
        ".config/waybar",
        ".config/hyprdynamicmonitors",
        ".local/bin/power-mode-watch",
    ]:
        assert (name in files) == desktop, name
    for name in [".local/bin/idea", ".local/bin/code", ".local/bin/wallust-sync"]:
        assert (name in files) == (wsl and not personal), name
    scripts = {f.removeprefix(".chezmoiscripts/") for f in files if "scripts/" in f}
    expected = {"30-ai.nu", "31-skills.nu"}
    if windows:
        expected |= {"10-packages-windows.ps1", "40-autostart.ps1"}
        expected |= {"45-powershell-profile.ps1"}
    else:
        expected |= {"15-default-shell.sh", "20-mise.sh"}
    if wsl:
        expected |= {"10-packages-wsl.sh"}
    else:
        expected |= {"35-vscode-extensions.nu", "60-wallust.nu"}
    if desktop:
        expected |= {"10-packages-arch.sh", "25-apps.sh", "33-claude-plugins.sh"}
        expected |= {"50-limine.sh", "55-sddm-theme.sh", "58-nvidia-power.sh"}
        assert "limine" in script("10-packages-arch")
        config.write_text(
            config.read_text() + "[data.provision]\nlimineTargets=[]\nsddm=false\n"
        )
        managed = subprocess.check_output(command + ["managed"], text=True)
        assert "limine" not in managed and "sddm" not in managed
    assert {s for s in scripts if "/" not in s and s[0].isdigit()} == expected, scripts
    assert (".claude/skills" in script("31-skills")) == desktop
    if windows:
        packages = script("10-packages-windows")
        assert ("extras/flameshot" in packages) != personal
    assert (".config/yasb/copilot-usage.nu" in files) == (windows and not personal)
    if windows:
        assert ("copilot_usage" in render("dot_config/yasb/config.yaml.tmpl")) == (
            not personal
        )
    if wsl and not personal:
        assert "WorkWindows" in render("dot_local/bin/symlink_code.tmpl")
    shell = render("dot_config/nushell/config.nu.tmpl")
    git = render("dot_config/git/config.tmpl")
    for text in [shell, git]:
        assert ("PersonalEmail" in text) == personal
        assert ("WorkEmail" in text) != personal
    mcp = json.loads(render("dot_pi/agent/mcp.json.tmpl"))["mcpServers"]
    assert bool(mcp) != personal
    assert ("work-github" in mcp) != personal
    assert ("sonarqube-local" in mcp) == (wsl and not personal)
    if not wsl:
        extensions = script("35-vscode-extensions")
        assert ("ms-vscode-remote.remote-wsl" in extensions) == windows
    print(f"{platform}/{profile} passed")


def check_scoop(tmp):
    # Use a separate source so a plain apply can run without provisioning scripts.
    src, dest = tmp / "source", tmp / "dest"
    for name in [".chezmoidata", ".chezmoitemplates", "dot_t3", "scoop"]:
        shutil.copytree(HOME / name, src / name)
    prefix = '{{ $_ := set .chezmoi "os" "windows" }}'
    (src / ".chezmoiignore").write_text(prefix + (HOME / ".chezmoiignore").read_text())
    config = tmp / "work.toml"
    config.write_text('[data]\nprofile="work"\nwsl=false\n')
    command = [
        "chezmoi",
        "-S",
        src,
        "-D",
        dest,
        "-c",
        config,
        "--persistent-state",
        tmp / "state.boltdb",
    ]
    user = dest / "scoop/persist/t3code/user"
    settings = user / "userdata"
    settings.mkdir(parents=True)
    link = dest / ".t3"
    link.symlink_to(user, target_is_directory=True)
    client = settings / "client-settings.json"
    client.write_text('{"localSetting":true}')
    server = settings / "settings.json"
    server.write_text('{"untouched":true}')
    files = set(subprocess.check_output(command + ["managed"], text=True).splitlines())
    assert ".t3" not in files
    subprocess.run(command + ["apply"], check=True)
    assert link.is_symlink() and link.resolve() == user
    assert json.loads(client.read_text())["localSetting"]
    assert json.loads(client.read_text())["chatWidth"] == "wide"
    assert json.loads((settings / "desktop-settings.json").read_text())["wslOnly"]
    assert server.read_text() == '{"untouched":true}'
    assert not (settings / "keybindings.json").exists()
    assert not subprocess.check_output(command + ["status"])
    print("windows/work Scoop link passed")


def check_server(dest):
    dest.mkdir()
    src = dest / ".dotfiles"
    src.mkdir()
    shutil.copy(ROOT / ".chezmoiroot", src)
    shutil.copytree(
        HOME, src / "home", ignore=shutil.ignore_patterns("*.age", "*.jpg", "*.png")
    )
    env = {
        key: value
        for key, value in os.environ.items()
        if not key.startswith(("XDG_", "CHEZMOI_"))
    }
    env["HOME"] = str(dest)

    def chezmoi(*args):
        return subprocess.check_output(["chezmoi", *args], cwd=dest, env=env, text=True)

    def select(profile):
        chezmoi(
            "init", "--source", src, "--prompt", "--promptChoice", f"Profile={profile}"
        )
        assert json.loads(chezmoi("data"))["profile"] == profile

    for profile in ["personal-server", "work", "personal", "personal-server"]:
        select(profile)
    chezmoi("init")
    files = set(chezmoi("managed", "--include=files,scripts").splitlines())
    assert files == {
        ".claude/settings.json",
        ".codex/config.toml",
        ".gemini/antigravity-cli/settings.json",
        ".t3/userdata/settings.json",
        ".config/mise/config.toml",
        ".chezmoiscripts/20-mise.sh",
        ".chezmoiscripts/31-skills.nu",
        ".chezmoiscripts/33-claude-plugins.sh",
    }, files
    codex = dest / ".codex/config.toml"
    codex.parent.mkdir()
    codex.write_text('[projects.demo]\ntrust_level = "trusted"\n')
    chezmoi("apply", "--exclude=scripts", "--no-tty")
    assert (
        tomllib.loads(codex.read_text())["projects"]["demo"]["trust_level"] == "trusted"
    )
    tools = tomllib.loads((dest / ".config/mise/config.toml").read_text())["tools"]
    assert {"gh", "codex", "nushell", "node", "bun"} <= tools.keys()
    assert "fastfetch" not in tools
    assert "defaultTheme" not in json.loads(
        (dest / ".t3/userdata/settings.json").read_text()
    )
    assert not chezmoi("status", "--exclude=scripts")
    print("personal-server passed")


def main():
    with tempfile.TemporaryDirectory() as directory:
        tmp = Path(directory)
        src = tmp / "src"
        shutil.copytree(
            HOME,
            src,
            ignore=shutil.ignore_patterns(
                "*.age", "*.jpg", "*.png", ".chezmoiexternal.toml.tmpl"
            ),
        )
        helper = src / ".chezmoitemplates/profile-private"
        helper.write_text(helper.read_text().replace(" | decrypt |", " |"))
        for profile in ["personal", "work"]:
            private = {"git": {"name": "Test", "email": profile.title() + "Email"}}
            if profile == "work":
                private.update(
                    windows={"user": "WorkWindows"},
                    sonarqube_mcp_token="fixture",
                    mcp={
                        "common": "https://example.org",
                        "obsv": "https://example.org",
                    },
                )
            (src / f"private-{profile}.yaml.age").write_text(
                json.dumps({profile: private})
            )
        for platform, profile in [
            ("arch", "personal"),
            ("wsl", "personal"),
            ("wsl", "work"),
            ("windows", "personal"),
            ("windows", "work"),
        ]:
            check(tmp, platform, profile)
        check_scoop(tmp / "scoop-test")
        check_server(tmp / "server-test")


if __name__ == "__main__":
    main()
