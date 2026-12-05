#!/usr/bin/env nu
def main [] {
  let root = $env.FILE_PWD | path dirname
  let list_file = $root | path join "home" ".chezmoidata" "skills.yaml"
  let local_dir = $root | path join "home" "dot_agents" "skills"
  let remote = open $list_file | get skills | each {|entry| $entry.skills | each {|name| {name: $name, source: $entry.repo} } } | flatten
  let local = if ($local_dir | path exists) {
    ls $local_dir | where type == dir | each {|d| {name: ($d.name | path basename), source: "local"} }
  } else { [] }
  let tracked = $remote | append $local
  let installed = ^bunx skills@latest ls --global --json | from json

  let untracked = $installed | where {|skill| $skill.name not-in $tracked.name }
  let missing = $tracked | where {|skill| $skill.name not-in $installed.name }

  for skill in $untracked { print $"+ ($skill.name) \(($skill.source)\)" }
  for skill in $missing { print $"- ($skill.name) \(($skill.source)\)" }
  if ($untracked | is-empty) and ($missing | is-empty) { print "in sync" }
}
