use std/util "path add"

let is_windows = $nu.os-info.name == "windows"
let is_linux = $nu.os-info.name == "linux"
let is_wsl = $is_linux and (
  ($env.WSL_DISTRO_NAME? | is-not-empty) or ($env.WSL_INTEROP? | is-not-empty) or (
    try { (open --raw /proc/sys/kernel/osrelease) =~ '(?i)microsoft' } catch { false }
  )
)

let secrets_dir = if $is_windows {
  $nu.home-dir | path join "AppData" "Roaming" "nushell-local"
} else {
  $nu.home-dir | path join ".config" "nushell-local"
}

let secrets_file = $secrets_dir | path join "secrets.nu"
let secrets_template = $nu.default-config-dir | path join "secrets.example.nu"

if not ($secrets_file | path exists) {
  mkdir $secrets_dir
  if ($secrets_template | path exists) {
    cp $secrets_template $secrets_file
  } else {
    '{}' | save -f $secrets_file
  }
}

open --raw $secrets_file | from nuon | load-env

if $is_linux {
  $env.XDG_DATA_HOME = ($env.XDG_DATA_HOME? | default ($nu.home-dir | path join ".local" "share"))
  $env.XDG_CACHE_HOME = ($env.XDG_CACHE_HOME? | default ($nu.home-dir | path join ".cache"))
  $env.XDG_STATE_HOME = ($env.XDG_STATE_HOME? | default ($nu.home-dir | path join ".local" "state"))
  $env.FNM_DIR = ($env.FNM_DIR? | default ($env.XDG_DATA_HOME | path join "fnm"))
  path add $env.FNM_DIR

  if $is_wsl {
    let tools = $env.XDG_DATA_HOME | path join "wsl-tools"
    $env.JAVA_HOME = ($env.JAVA_HOME? | default ($tools | path join "jdk" "current"))
    $env.GOPATH = ($env.GOPATH? | default ($env.XDG_DATA_HOME | path join "go"))
    $env.GOBIN = ($env.GOBIN? | default ($nu.home-dir | path join ".local" "bin"))
    $env.UV_TOOL_BIN_DIR = ($env.UV_TOOL_BIN_DIR? | default ($nu.home-dir | path join ".local" "bin"))
    $env.UV_PYTHON_BIN_DIR = ($env.UV_PYTHON_BIN_DIR? | default ($nu.home-dir | path join ".local" "bin"))
    $env.npm_config_prefix = ($env.npm_config_prefix? | default ($env.XDG_DATA_HOME | path join "npm"))
    $env.npm_config_cache = ($env.npm_config_cache? | default ($env.XDG_CACHE_HOME | path join "npm"))
    path add ($tools | path join "go" "current" "bin")
  } else if ($env.JAVA_HOME? | is-empty) and ("/usr/lib/jvm/java-11-openjdk" | path exists) {
    $env.JAVA_HOME = "/usr/lib/jvm/java-11-openjdk"
  }
} else if $is_windows {
  $env.SCOOP = ($env.SCOOP? | default ($nu.home-dir | path join "scoop"))
  $env.FNM_DIR = ($env.FNM_DIR? | default ($env.SCOOP | path join "apps" "fnm" "current"))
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

if (which fnm | is-not-empty) {
  ^fnm env --json | from json | load-env
  let node_bin = if $is_windows {
    $env.FNM_MULTISHELL_PATH
  } else {
    $env.FNM_MULTISHELL_PATH | path join "bin"
  }
  path add $node_bin
}

let npm_prefix = if ($env.npm_config_prefix? | is-not-empty) {
  $env.npm_config_prefix
} else if (which npm | is-not-empty) {
  try { ^npm config get prefix | str trim } catch { "" }
} else {
  ""
}

if ($npm_prefix | is-not-empty) {
  path add (if $is_windows { $npm_prefix } else { $npm_prefix | path join "bin" })
}

let zoxide_init = if (which zoxide | is-not-empty) {
  ^zoxide init nushell
} else {
  'def --env z [directory?: path] { if $directory == null { cd } else { cd $directory } }'
}
$zoxide_init | save -f ~/.zoxide.nu
