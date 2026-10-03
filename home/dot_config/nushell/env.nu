use std/util "path add"

let is_windows = $nu.os-info.name == "windows"
let is_linux = $nu.os-info.name == "linux"

let secrets_dir = if $is_windows {
  $nu.home-dir | path join "AppData" "Roaming" "nushell-local"
} else {
  $nu.home-dir | path join ".config" "nushell-local"
}

# Uncommitted; chezmoi creates it once as `{}` and never overwrites it.
let secrets_file = $secrets_dir | path join "secrets.nu"
if ($secrets_file | path exists) {
  open --raw $secrets_file | from nuon | load-env
}

if $is_linux {
  $env.XDG_DATA_HOME = ($env.XDG_DATA_HOME? | default ($nu.home-dir | path join ".local" "share"))
  $env.XDG_CACHE_HOME = ($env.XDG_CACHE_HOME? | default ($nu.home-dir | path join ".cache"))
  $env.XDG_STATE_HOME = ($env.XDG_STATE_HOME? | default ($nu.home-dir | path join ".local" "state"))
  # mise is not active yet while env.nu runs; shims expose its tools (e.g. zoxide below).
  path add ($env.XDG_DATA_HOME | path join "mise" "shims")
} else if $is_windows {
  $env.SCOOP = ($env.SCOOP? | default ($nu.home-dir | path join "scoop"))
  $env.JAVA_HOME = ($env.JAVA_HOME? | default ($env.SCOOP | path join "apps" "openjdk11" "current"))
  path add ($env.SCOOP | path join "shims")
  path add (($env.APPDATA? | default ($nu.home-dir | path join "AppData" "Roaming")) | path join "npm")
}

$env.CARGO_HOME = ($env.CARGO_HOME? | default ($nu.home-dir | path join ".cargo"))
$env.BUN_INSTALL = ($env.BUN_INSTALL? | default ($nu.home-dir | path join ".bun"))
$env.GOPATH = ($env.GOPATH? | default ($nu.home-dir | path join "go"))
let user_bin = $env.XDG_BIN_HOME? | default ($nu.home-dir | path join ".local" "bin")
$env.UV_TOOL_BIN_DIR = ($env.UV_TOOL_BIN_DIR? | default $user_bin)
$env.UV_PYTHON_BIN_DIR = ($env.UV_PYTHON_BIN_DIR? | default $user_bin)

path add ($nu.home-dir | path join ".local" "bin")
path add ($env.CARGO_HOME | path join "bin")
path add ($env.BUN_INSTALL | path join "bin")
path add $env.UV_TOOL_BIN_DIR
path add $env.UV_PYTHON_BIN_DIR

for workspace in ($env.GOPATH | split row (if $is_windows { ";" } else { ":" }) | where { $in != "" }) {
  path add ($workspace | path join "bin")
}

if ($env.GOBIN? | is-not-empty) { path add $env.GOBIN }
if ($env.JAVA_HOME? | is-not-empty) { path add ($env.JAVA_HOME | path join "bin") }

let zoxide_init = if (which zoxide | is-not-empty) {
  ^zoxide init nushell
} else {
  'def --env z [directory?: path] { if $directory == null { cd } else { cd $directory } }'
}
$zoxide_init | save -f ~/.zoxide.nu

# Written empty on Windows (mise prompt hook is too slow there) so config.nu's `use` still works.
let mise_nu = $nu.default-config-dir | path join "mise.nu"
if $is_linux and (which mise | is-not-empty) {
  ^mise activate nu | save -f $mise_nu
} else {
  "" | save -f $mise_nu
}
