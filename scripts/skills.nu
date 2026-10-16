#!/usr/bin/env nu
def main [] {
  let list_file = $env.FILE_PWD | path dirname | path join "home" ".chezmoidata" "skills.yaml"
  let tracked = open $list_file | get skills | each {|entry| $entry.skills | each {|name| {name: $name, source: $entry.repo} } } | flatten
  let installed = ^bunx skills@latest ls --global --json | from json

  let untracked = $installed | where {|skill| $skill.name not-in $tracked.name }
  let missing = $tracked | where {|skill| $skill.name not-in $installed.name }

  for skill in $untracked { print $"+ ($skill.name) \(($skill.source)\)" }
  for skill in $missing { print $"- ($skill.name) \(($skill.source)\)" }
  if ($untracked | is-empty) and ($missing | is-empty) { print "in sync" }
}
