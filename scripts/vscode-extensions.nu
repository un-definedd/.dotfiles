#!/usr/bin/env nu
def main [--save, --prune] {
  if $save and $prune {
    error make {msg: "--save and --prune cannot be used together"}
  }

  let list_file = $env.FILE_PWD | path dirname | path join "home" ".chezmoidata" "vscode.yaml"
  let data = open $list_file
  let lists = $data.vscode.extensions
  let machine = ^chezmoi data | from json
  if $machine.wsl and ($save or $prune) {
    error make {msg: "Run --save or --prune in Windows. WSL shares the Windows VS Code installation."}
  }
  let platform = if $machine.wsl or $nu.os-info.name == "windows" { "windows" } else { "arch" }
  let shared = if $platform == "windows" { $lists.common | append $lists.windows } else { $lists.common }
  let profile = [vscode extensions profiles $platform $machine.context] | into cell-path
  let wanted = $shared | append ($data | get $profile)
  let installed = ^code --list-extensions | lines | str lowercase

  let extra = $installed | where {|ext| $ext not-in $wanted }
  let missing = $wanted | where {|ext| $ext not-in $installed }

  for ext in $extra { print $"+ ($ext)" }
  for ext in $missing { print $"- ($ext)" }
  if ($extra | is-empty) and ($missing | is-empty) {
    print "in sync"
    return
  }

  if $save {
    let local = $installed | where {|ext| $ext not-in $shared } | uniq | sort
    $data
    | update $profile $local
    | to yaml
    | save -f $list_file
    print $"updated ($list_file)"
  }

  if $prune {
    for ext in $extra { ^code --uninstall-extension $ext }
  }
}
