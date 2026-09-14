zoxide init nushell | save -f ~/.zoxide.nu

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
