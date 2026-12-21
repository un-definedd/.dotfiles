#!/usr/bin/env nu
def main [
  --prune # Remove skills not tracked in skills.yaml or home/dot_agents/skills
] {
  let root = $env.FILE_PWD | path dirname
  let list_file = $root | path join "home" ".chezmoidata" "skills.yaml"
  let local_dir = $root | path join "home" "dot_agents" "skills"
  let context = ^chezmoi data | from json | get context
  let remote = open $list_file | get skills | where {|s| ($s.context? | default $context) == $context } | each {|entry| $entry.skills | each {|name| {name: $name, source: $entry.repo} } } | flatten
  let local = if ($local_dir | path exists) {
    ls $local_dir | where type == dir | each {|d| {name: ($d.name | path basename), source: "local"} }
  } else { [] }
  let tracked = $remote | append $local
  let installed = ^bunx skills@latest ls --global --json | from json
  let present = $installed | where {|skill| ($skill.status? | default "") != "missing" }

  let untracked = $installed | where {|skill| $skill.name not-in $tracked.name }
  let missing = $tracked | where {|skill| $skill.name not-in $present.name }

  for skill in $untracked { print $"+ ($skill.name) \(($skill.source? | default 'untracked')\)" }
  for skill in $missing { print $"- ($skill.name) \(($skill.source)\)" }
  if ($untracked | is-empty) and ($missing | is-empty) {
    print "in sync"
    return
  }

  if $prune and ($untracked | is-not-empty) {
    ^bunx skills@latest remove --global --yes --skill ...($untracked | get name)
  }
}
