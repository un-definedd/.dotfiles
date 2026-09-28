use std/util "path add"

if $nu.os-info.name == "linux" {
    $env.XDG_DATA_HOME = (
        $env.XDG_DATA_HOME?
        | default ($env.HOME | path join ".local" "share")
    )

    path add ($env.HOME | path join ".local" "bin")
    path add ($env.HOME | path join ".cargo" "bin")
    path add ($env.XDG_DATA_HOME | path join "npm" "bin")
    path add ($env.XDG_DATA_HOME | path join "wsl-tools" "go" "current" "bin")

    if ($env.FNM_DIR? | is-not-empty) {
        path add ($env.FNM_DIR | path join "aliases" "default" "bin")
    }

    if ($env.JAVA_HOME? | is-not-empty) {
        path add ($env.JAVA_HOME | path join "bin")
    }
}

zoxide init nushell | save -f ~/.zoxide.nu
source ~/.zoxide.nu

fnm env --json | from json | load-env
$env.PATH ++= [($env.FNM_MULTISHELL_PATH + "/bin")]

let secrets_dir = if $nu.os-info.name == "windows" {
  $nu.home-dir | path join "AppData" "Roaming" "nushell-local"
} else {
  $nu.home-dir | path join ".config" "nushell-local"
}

let secrets_file = $secrets_dir | path join "secrets.nu"
let secrets_template = $nu.default-config-dir | path join "secrets.example.nu"

if not ($secrets_file | path exists) {
  mkdir $secrets_dir
  cp $secrets_template $secrets_file
}

open --raw $secrets_file | from nuon | load-env
