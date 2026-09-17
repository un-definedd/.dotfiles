"""Offline tests. No sudo, package installation, or real home-directory writes.
Run: python3 -m unittest discover -s linux/tests -v
"""
import hashlib
import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest
import zipfile

SCRIPT = Path(__file__).resolve().parents[1] / "install-wsl.sh"


class InstallerTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="wsl installer test ")
        self.root = Path(self.temp.name)
        self.home = self.root / "home"
        self.home.mkdir()
        self.env = dict(os.environ, HOME=str(self.home))
        for key in list(self.env):
            if key.startswith(("XDG_", "FNM_", "npm_config_", "UV_")) or key in ("GOPATH", "GOBIN", "JAVA_HOME"):
                del self.env[key]
        self.env["FIXTURE"] = str(self.root)

    def tearDown(self):
        self.temp.cleanup()

    def cli(self, *args):
        return subprocess.run(["bash", str(SCRIPT), *args], env=self.env, text=True, capture_output=True)

    def shell(self, code):
        return subprocess.run(
            ["bash", "-c", 'source "$1"; setup_paths; ' + code, "test", str(SCRIPT)],
            env=self.env, text=True, capture_output=True,
        )

    def assert_ok(self, result):
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_syntax(self):
        self.assert_ok(subprocess.run(["bash", "-n", str(SCRIPT)], capture_output=True, text=True))

    def test_node_uses_one_explicit_lts_version(self):
        (self.root / "node-index.json").write_text(json.dumps([
            {"version": "v26.1.0", "lts": False},
            {"version": "v24.21.0", "lts": "Krypton"},
            {"version": "v22.20.0", "lts": "Jod"},
        ]))
        result = self.shell('''
WORK=$FIXTURE/work
mkdir -p "$WORK"
fetch() { cp "$FIXTURE/node-index.json" "$2"; }
fnm() {
    printf '%s\\n' "$*" >> "$FIXTURE/fnm.calls"
    case "$1" in
        env) printf ':\\n' ;;
        install|use|default) [[ $2 == v24.21.0 ]] ;;
        *) return 2 ;;
    esac
}
node() { :; }
npm() { :; }
install_node
[[ $VERSION == v24.21.0 ]]
''')
        self.assert_ok(result)
        self.assertEqual((self.root / "fnm.calls").read_text().splitlines(), [
            "env --shell bash", "install v24.21.0", "use v24.21.0", "default v24.21.0",
        ])

    def test_node_rejects_index_without_lts(self):
        (self.root / "node-index.json").write_text('[{"version":"v26.1.0","lts":false}]')
        result = self.shell('''
WORK=$FIXTURE/work
mkdir -p "$WORK"
fetch() { cp "$FIXTURE/node-index.json" "$2"; }
fnm() { [[ $1 == env ]] || touch "$FIXTURE/unexpected-install"; }
install_node
''')
        self.assertNotEqual(result.returncode, 0)
        self.assertFalse((self.root / "unexpected-install").exists())

    def test_dry_run_has_no_side_effects(self):
        result = self.cli("--dry-run")
        self.assert_ok(result)
        self.assertIn("neovim", result.stdout)
        self.assertIn("rotz", result.stdout)
        self.assertIn("browser downloads: no", result.stdout)
        self.assertEqual(list(self.home.iterdir()), [])

    def test_rotz_selection_and_archive_installation(self):
        result = self.cli("--only", "rotz", "--dry-run")
        self.assert_ok(result)
        self.assertIn("Install order: rotz\n", result.stdout)

        with zipfile.ZipFile(self.root / "rotz.zip", "w") as archive:
            archive.writestr("rotz", '#!/bin/sh\n[ "$#" -eq 1 ] && [ "$1" = "--version" ]\n')

        for arch in ("x86_64", "aarch64"):
            with self.subTest(arch=arch):
                result = self.shell('''
mkdir -p "$BIN" "$STATE"
RUST_ARCH=''' + arch + '''
release() {
    [[ $1 == volllly/rotz ]]
    VERSION=1.2.1
}
asset() {
    [[ $1 == "rotz-$RUST_ARCH-unknown-linux-musl.zip" ]]
    cp "$FIXTURE/rotz.zip" "$WORK/$1"
}
(set -Eeuo pipefail; install_tool rotz) &
wait $!
ready rotz
[[ -L $BIN/rotz ]]
"$BIN/rotz" --version
''')
                self.assert_ok(result)

    def test_dependency_closure_and_deduplication(self):
        result = self.cli("--only", "mcp,node,neovim", "--dry-run")
        self.assert_ok(result)
        plan = result.stdout.splitlines()[0].removeprefix("Install order: ").split()
        self.assertEqual(plan, ["fnm", "node", "uv", "python", "go", "mcp", "neovim"])

    def test_browser_opt_in(self):
        result = self.cli("--only", "fd", "--with-browser", "--upgrade", "--dry-run")
        self.assert_ok(result)
        self.assertIn("fd fnm node skills browser", result.stdout)
        self.assertIn("Mode: upgrade; browser downloads: yes", result.stdout)

    def test_rejects_bad_arguments_without_writes(self):
        for args in [("--only",), ("--wat",), ("--only", "fd,nope"), ("--only", "fd,,go"), ("--repo-dir", "--dry-run")]:
            with self.subTest(args=args):
                self.assertNotEqual(self.cli(*args).returncode, 0)
        self.assertEqual(list(self.home.iterdir()), [])

    def test_checksum_accepts_valid_and_rejects_tampered(self):
        file = self.root / "download"
        file.write_bytes(b"archive")
        good = hashlib.sha256(file.read_bytes()).hexdigest()
        self.assert_ok(self.shell(f'verify "$FIXTURE/download" {good}'))
        result = self.shell('verify "$FIXTURE/download" ' + "0" * 64)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("Checksum mismatch", result.stderr)

    def test_release_digest_and_published_checksum_fallback(self):
        (self.root / "tool.tar.gz").write_bytes(b"archive")
        good = hashlib.sha256(b"archive").hexdigest()
        for kind in ("digest", "SHA256SUMS", "tool.tar.gz.sha256"):
            with self.subTest(kind=kind):
                assets = [{"name": "tool.tar.gz", "browser_download_url": "https://test/tool.tar.gz", "digest": "sha256:" + good if kind == "digest" else None}]
                if kind != "digest":
                    (self.root / kind).write_text(good + "  tool.tar.gz\n")
                    assets.append({"name": kind, "browser_download_url": "https://test/" + kind})
                (self.root / "release.json").write_text(json.dumps({"assets": assets}))
                result = self.shell('''
WORK=$(mktemp -d); trap 'rm -rf "$WORK"' EXIT
cp "$FIXTURE/release.json" "$WORK/release.json"
fetch() { cp "$FIXTURE/${1##*/}" "$2"; }
asset tool.tar.gz
''')
                self.assert_ok(result)

    def test_published_checksum_mismatch_never_falls_back_to_https(self):
        (self.root / "tool").write_bytes(b"archive")
        (self.root / "checksums.txt").write_text("0" * 64 + "  tool\n")
        (self.root / "release.json").write_text(json.dumps({"assets": [
            {"name": "tool", "browser_download_url": "https://test/tool"},
            {"name": "checksums.txt", "browser_download_url": "https://test/checksums.txt"},
        ]}))
        result = self.shell('''
WORK=$(mktemp -d); trap 'rm -rf "$WORK"' EXIT
cp "$FIXTURE/release.json" "$WORK/release.json"
fetch() { cp "$FIXTURE/${1##*/}" "$2"; }
asset tool
''')
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("Checksum mismatch", result.stderr)

    def test_environment_file_handles_spaces_and_preserves_startup_files(self):
        startup = self.home / ".bashrc"
        startup.write_text("# untouched\n")
        self.assert_ok(self.shell('''
mkdir -p "$STATE"
write_env
source "$STATE/env.sh"
[[ $JAVA_HOME == "$ROOT/jdk/current" ]]
[[ $PATH == "$BIN:"* ]]
'''))
        self.assertEqual(startup.read_text(), "# untouched\n")
        self.assertFalse((self.home / ".config/nushell").exists())

    def test_activation_retains_old_release(self):
        self.assert_ok(self.shell('''
mkdir -p "$BIN" "$FIXTURE/tree"
printf old > "$FIXTURE/tree/tool"
activate demo "$FIXTURE/tree"
old=$(readlink "$ROOT/demo/current")
link_bin "$ROOT/demo/current/tool" demo
printf new > "$FIXTURE/tree/tool"
activate demo "$FIXTURE/tree"
[[ $(< "$old/tool") == old ]]
[[ $(< "$BIN/demo") == new ]]
'''))

    def test_unmanaged_binary_is_not_overwritten(self):
        result = self.shell('mkdir -p "$BIN"; printf keep > "$BIN/demo"; link_bin "$ROOT/demo/current/demo" demo')
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual((self.home / ".local/bin/demo").read_text(), "keep")

    def test_failed_task_stops_before_receipt(self):
        result = self.shell('''
mkdir -p "$STATE"
install_broken() { false; touch "$FIXTURE/should-not-exist"; }
(set -Eeuo pipefail; install_tool broken) &
pid=$!
if wait "$pid"; then exit 99; fi
[[ ! -e $STATE/broken.receipt ]]
[[ ! -e $FIXTURE/should-not-exist ]]
''')
        self.assert_ok(result)

    def test_successful_task_receipt_and_rerun_detection(self):
        result = self.shell('''
mkdir -p "$STATE" "$BIN"
install_demo() { printf '#!/bin/sh\nexit 0\n' > "$BIN/demo"; chmod +x "$BIN/demo"; VERSION=1.2.3; }
(set -Eeuo pipefail; install_tool demo) &
wait $!
ready demo
rm "$BIN/demo"
if ready demo; then exit 99; fi
''')
        self.assert_ok(result)

    def test_failure_blocks_dependents_but_continues_independent_tools(self):
        result = self.shell('''
mkdir -p "$STATE"
PLAN=(fnm node go)
ready() { return 1; }
install_tool() {
    if [[ $1 == fnm ]]; then false; fi
    touch "$FIXTURE/ran-$1"
}
run_plan
''')
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertRegex(result.stdout, r"fnm\s+failed")
        self.assertRegex(result.stdout, r"node\s+blocked")
        self.assertRegex(result.stdout, r"go\s+ok")
        self.assertFalse((self.root / "ran-node").exists())
        self.assertFalse((self.root / "ran-fnm").exists())
        self.assertTrue((self.root / "ran-go").exists())

    def test_plan_skips_satisfied_tools_unless_upgrading(self):
        for upgrade in (0, 1):
            with self.subTest(upgrade=upgrade):
                result = self.shell(f'''
mkdir -p "$STATE"
PLAN=(go)
UPGRADE={upgrade}
ready() {{ return 0; }}
install_tool() {{ touch "$FIXTURE/upgraded"; }}
run_plan
''')
                self.assert_ok(result)
                self.assertEqual((self.root / "upgraded").exists(), bool(upgrade))

    def test_standalone_skills_match_repo_manifest(self):
        result = self.shell('''
WORK=$FIXTURE
REPO_DIR=$FIXTURE/missing
skills_manifest
''')
        self.assert_ok(result)
        expected = SCRIPT.parents[1] / "common/ai/skills/skills.json"
        self.assertEqual(json.loads((self.root / "skills.json").read_text()), json.loads(expected.read_text()))


if __name__ == "__main__":
    unittest.main()
