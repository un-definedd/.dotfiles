#!/usr/bin/env nu
# Compare names only. Dependencies satisfy declarations without counting as extras.
def report [label: string, wanted: list, installed: list, explicit?: list] {
  let missing = $wanted | where {|x| $x not-in $installed } | uniq | sort
  let extra = $explicit | default $installed | where {|x| $x not-in $wanted } | uniq | sort
  print $"($label)  missing ($missing | length)  extra ($extra | length)"
  if ($missing | is-not-empty) { print $"  - ($missing | str join ' ')" }
  if ($extra | is-not-empty) { print $"  + ($extra | str join ' ')" }
}

def main [] {
  let home = $env.FILE_PWD | path dirname | path join home
  let data = ^chezmoi data | from json
  if $data.context != personal or $data.wsl or $nu.os-info.name != linux or (which pacman | is-empty) {
    error make {msg: "This audit targets personal Arch installations."}
  }
  let personal = ^chezmoi execute-template '{{ includeTemplate "personal-arch" . }}' | from json
  let p = $data.packages
  let system = [
    ...(if ($personal.provision.limineTargets | is-not-empty) { [limine] } else { [] })
    ...(if $personal.provision.sddm { [sddm] } else { [] })
  ]
  report Arch ($p.arch.common | append $p.arch.personal | append $system | append paru) (^pacman -Qq | lines) (^pacman -Qqe | lines)
  report Flatpak $p.flatpak.personal (^flatpak list --system --app --columns=application | lines)

  let global = ^chezmoi cat ($nu.home-dir | path join .config mise config.toml) | from toml | get tools | columns
  let projects = ^mise config ls --tracked-configs | lines
    | where {|f| ($f | path exists) and ($f | str ends-with '.toml') and ($f != ($nu.home-dir | path join .config mise config.toml)) }
    | each {|f| open $f | get -o tools | default {} | columns } | flatten
  let installed = ^mise ls --installed --json | from json | columns
  report mise $global $installed ($installed | where {|x| $x not-in $projects })

  let remote = $data.skills | where {|s| ($s.context? | default $data.context) == $data.context } | get skills | flatten
  let local = glob ($home | path join dot_agents skills '*' SKILL.md) | each { path dirname | path basename }
  let skills = glob ($nu.home-dir | path join .agents skills '*' SKILL.md) | each { path dirname | path basename }
  report skills ($remote | append $local) $skills
  for dir in $data.skillLinks.personal {
    let visible = $remote | where {|name| $nu.home-dir | path join $dir $name SKILL.md | path exists }
    report $dir $remote $visible
  }
  let pi = $nu.home-dir | path join .pi agent settings.json
  let wanted = $data.pi.personal.packages? | default $data.pi.common.packages
  report 'Pi packages' $wanted (if ($pi | path exists) { open $pi | get -o packages | default [] } else { [] })
  let plugins = $nu.home-dir | path join .claude plugins installed_plugins.json
  let enabled = $personal.agents.claude.enabledPlugins | transpose name enabled | where enabled | get name
  report 'Claude plugins' $enabled (if ($plugins | path exists) { open $plugins | get plugins | columns } else { [] })
  report VSCode ($data.vscode.extensions.common | append $data.vscode.extensions.profiles.arch.personal) (^code --list-extensions | lines | str lowercase)

  let npm = ^npm ls --global --depth=0 --json | from json | get -o dependencies | default {} | columns
  report npm [npm] $npm
  let bun = ($env.BUN_INSTALL? | default ($nu.home-dir | path join .bun)) | path join install global package.json
  report Bun [] (if ($bun | path exists) { open $bun | get -o dependencies | default {} | columns } else { [] })
  let commands = $p.uv.personal | columns
  let available = $commands | where {|cmd| (which $cmd | is-not-empty) }
  let tools = ^uv tool list | lines | parse -r '^(?<name>[^ ]+) v' | get -o name | default []
  let sources = $p.uv.personal | values | each { path basename }
  report 'Python tools' $commands $available ($tools | where {|x| $x not-in $sources })
  print 'Chezmoi status'
  ^chezmoi status
}
