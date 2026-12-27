#!/usr/bin/env python3
"""Exercise chezmoi's platform branches using isolated, synthetic profile data."""
import json
from pathlib import Path
import shutil
import subprocess
import tempfile
import tomllib

ROOT = Path(__file__).resolve().parents[1]
HOME = ROOT / "home"


def check(tmp, platform, context):
    src = tmp / "src"
    windows = platform == "windows"
    wsl = platform == "wsl"
    personal = context == "personal"
    desktop = platform == "arch" and personal
    prefix = ('{{ $_ := set .chezmoi "os" "windows" }}' if windows else
              '{{ $_ := set .chezmoi "osRelease" (dict "id" "arch") }}')
    (src / ".chezmoiignore").write_text(prefix + (HOME / ".chezmoiignore").read_text())
    config = tmp / "test.toml"
    config.write_text(f'[data]\ncontext="{context}"\nwsl={str(wsl).lower()}\n')
    command = ["chezmoi", "-S", src, "-D", tmp, "-c", config,
               "--persistent-state", tmp / "state.boltdb"]

    def render(path):
        template = prefix + (src / path).read_text()
        return subprocess.check_output(command + ["execute-template"], text=True, input=template)

    def script(name):
        return render(next(src.glob(f".chezmoiscripts/*_{name}.*")).relative_to(src))

    files = set(subprocess.check_output(command + ["managed"], text=True).splitlines())
    data = json.loads(subprocess.check_output(command + ["data"]))
    assert (".config/mise/config.toml" in files) == (not windows)
    if not windows:
        tools = tomllib.loads(render("dot_config/mise/config.toml.tmpl"))["tools"]
        catalog = data["tools"]
        assert tools["gh"] == catalog["shared"]["gh"]["version"]
        for name, spec in catalog["personal"]["shared"].items():
            package = spec.get("package", name)
            assert (package in tools) == desktop, package
            if desktop:
                expected = spec["version"]
                if "options" in spec:
                    expected = dict(spec["options"], version=expected)
                assert tools[package] == expected
        assert ("copilot" in tools) == (wsl and not personal)
        assert ("cf" in tools) == (wsl and not personal)
        if wsl:
            assert tools["bat"] == "0.26.1" and "ripgrep" in tools
            if not personal:
                assert tools["java"] == [f"temurin-{n}" for n in (11, 17, 21, 25)]
        if desktop:
            prefix = '{{ $_ := set .chezmoi "osRelease" (dict "id" "debian") }}'
            assert not script("10-packages-arch").strip()
            assert not script("50-limine").strip()
            assert not script("58-nvidia-power").strip()
            prefix = '{{ $_ := set .chezmoi "osRelease" (dict "id" "arch") }}'
    assert "scoop" not in files
    assert (".t3/userdata/client-settings.json" in files) == (not wsl)
    assert (".t3/userdata/desktop-settings.json" in files) == (windows and not personal)
    assert (".t3/userdata/settings.json" in files) == (not windows or personal)
    assert not {"hardware", "agents", "provision"}.intersection(data)
    assert not any(f.startswith(("private-", "key-")) for f in files)
    for name in [".claude", ".codex", ".gemini", ".config/hypr", ".config/waybar",
                 ".config/hyprdynamicmonitors", ".local/bin/power-mode-watch"]:
        assert (name in files) == desktop, name
    for name in [".local/bin/idea", ".local/bin/code", ".local/bin/wallust-sync"]:
        assert (name in files) == (wsl and not personal), name
    assert bool(script("50-limine").strip()) == desktop
    assert bool(script("55-sddm-theme").strip()) == desktop
    assert bool(script("33-claude-plugins").strip()) == desktop
    assert ("limine" in script("10-packages-arch")) == desktop
    assert (".claude/skills" in script("31-skills")) == desktop
    assert ("extras/flameshot" in script("10-packages-windows")) == (windows and not personal)
    assert (".config/yasb/copilot-usage.nu" in files) == (windows and not personal)
    if windows:
        assert ("copilot_usage" in render("dot_config/yasb/config.yaml.tmpl")) == (not personal)
    if wsl and not personal:
        assert "WorkWindows" in render("dot_local/bin/symlink_code.tmpl")
    shell = render("dot_config/nushell/config.nu.tmpl")
    git = render("dot_config/git/config.tmpl")
    for text in [shell, git]:
        assert ("PersonalEmail" in text) == personal
        assert ("WorkEmail" in text) != personal
    mcp = json.loads(render("dot_pi/agent/mcp.json.tmpl"))["mcpServers"]
    assert ("forgejo" in mcp) == personal
    assert ("work-github" in mcp) != personal
    assert ("sonarqube-local" in mcp) == (wsl and not personal)
    extensions = script("35-vscode-extensions")
    assert ("ms-vscode-remote.remote-wsl" in extensions) == windows
    assert bool(extensions.strip()) == (not wsl)
    print(f"{platform}/{context} passed")


def check_scoop(tmp):
    # Use a separate source so a plain apply can run without provisioning scripts.
    src, dest = tmp / "source", tmp / "dest"
    for name in [".chezmoidata", ".chezmoitemplates", "dot_t3", "scoop"]:
        shutil.copytree(HOME / name, src / name)
    prefix = '{{ $_ := set .chezmoi "os" "windows" }}'
    (src / ".chezmoiignore").write_text(prefix + (HOME / ".chezmoiignore").read_text())
    config = tmp / "work.toml"
    config.write_text('[data]\ncontext="work"\nwsl=false\n')
    command = ["chezmoi", "-S", src, "-D", dest, "-c", config,
               "--persistent-state", tmp / "state.boltdb"]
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


def main():
    with tempfile.TemporaryDirectory() as directory:
        tmp = Path(directory)
        src = tmp / "src"
        shutil.copytree(HOME, src, ignore=shutil.ignore_patterns(
            "*.age", "*.jpg", "*.png", ".chezmoiexternal.toml.tmpl"))
        helper = src / ".chezmoitemplates/profile-private"
        helper.write_text(helper.read_text().replace(" | decrypt |", " |"))
        for context in ["personal", "work"]:
            profile = {"git": {"name": "Test", "email": context.title() + "Email"}}
            if context == "personal":
                profile["forgejo"] = {"token": "fixture"}
            else:
                profile.update(windows={"user": "WorkWindows"}, sonarqube_mcp_token="fixture",
                               mcp={"common": "https://example.org", "obsv": "https://example.org"})
            (src / f"private-{context}.yaml.age").write_text(json.dumps({context: profile}))
        for platform in ["arch", "wsl", "windows"]:
            for context in ["personal", "work"]:
                check(tmp, platform, context)
        check_scoop(tmp / "scoop-test")


if __name__ == "__main__":
    main()
