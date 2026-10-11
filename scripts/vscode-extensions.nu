#!/usr/bin/env nu
def main [--save, --prune] {
  if $save and $prune {
    error make {msg: "--save and --prune cannot be used together"}
  }

  let list_file = $env.FILE_PWD | path dirname | path join "home" ".chezmoidata" "vscode.yaml"
  let data = open $list_file
  let lists = $data.vscode.extensions
  let wanted = if $nu.os-info.name == "windows" { $lists.common | append $lists.windows } else { $lists.common }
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
    let common = $lists.common | where {|ext| $ext not-in $missing } | append $extra | sort
    let windows = $lists.windows | where {|ext| $ext not-in $missing and $ext not-in $common }
    $data
    | update vscode.extensions.common $common
    | update vscode.extensions.windows $windows
    | to yaml
    | save -f $list_file
    print $"updated ($list_file)"
  }

  if $prune {
    for ext in $extra { ^code --uninstall-extension $ext }
  }
}
