#!/usr/bin/env nu

def main [
  path?: string
  --list
] {
  let theme_file = $nu.home-dir | path join ".local" "state" "theme"
  let theme = if ($theme_file | path exists) {
    open --raw $theme_file | lines | get 0? | default "" | str trim
  } else { "" }
  let dir = $nu.home-dir | path join ".local" "share" "wallpapers" $theme
  let saved = $nu.home-dir | path join ".local" "state" "wallpapers" (if ($theme | is-empty) { "none" } else { $theme })

  # --list prints the current theme's wallpapers as JSON for win-picker's wp
  # source: name (the file name without its number), path, and whether it's
  # the one set.
  if $list {
    let current = if ($saved | path type) == "file" {
      open --raw $saved | lines | get 0? | default "" | str trim
    } else { "" }
    if ($theme | is-not-empty) and ($dir | path exists) {
      ls $dir
      | where type == file
      | where {|f| ($f.name | path parse | get extension | str lowercase) in ["jpg" "jpeg" "png"] }
      | sort-by name
      | each {|f|
        {
          name: ($f.name | path parse | get stem | str replace -r '^\d+-' '')
          path: $f.name
          current: ($f.name == $current)
        }
      }
      | to json --raw
      | print
    }
    return
  }

  mut target = $path | default ""
  if ($target | is-empty) and (($saved | path type) == "file") {
    let candidate = open --raw $saved | lines | get 0? | default "" | str trim
    if ($candidate | is-not-empty) and (($candidate | path type) == "file") {
      $target = $candidate
    }
  }
  if ($target | is-empty) {
    if ($theme | is-not-empty) and ($dir | path exists) {
      let files = ls $dir | where type == file
      if ($files | is-not-empty) {
        $target = $files | shuffle | get 0.name
      }
    }
    if ($target | is-empty) {
      print -e $"No wallpapers for theme '($theme)' in ($dir)"
      exit 1
    }
  } else if (($target | path type) != "file") and ((($dir | path join $target) | path type) == "file") {
    $target = $dir | path join $target
  }
  if (($target | path type) != "file") {
    print -e $"Wallpaper not found: ($target)"
    exit 1
  }
  $target = $target | path expand

  let ps = [pwsh powershell] | where {|c| which $c | is-not-empty } | get 0?
  if $ps == null {
    print -e "Could not set wallpaper: pwsh/powershell not found"
    exit 1
  }
  let cmd = r#'Add-Type -TypeDefinition 'using System.Runtime.InteropServices; public static class Wallpaper { [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int SystemParametersInfo(int a, int p, string v, int f); }'; if ([Wallpaper]::SystemParametersInfo(20, 0, $env:WALLPAPER_PATH, 3) -eq 0) { exit 1 }'#
  let res = with-env { WALLPAPER_PATH: $target } { ^$ps -NoLogo -NoProfile -NonInteractive -Command $cmd | complete }
  if $res.exit_code != 0 {
    print -e $"Could not set wallpaper: ($target)"
    exit 1
  }

  mkdir ($saved | path dirname)
  $"($target)\n" | save -f $saved

  # win-picker's wp source lists the wallpapers with the one set marked.
  let win_picker = $nu.home-dir | path join "bin" "win-picker.exe"
  if ($win_picker | path exists) and (ps | where name =~ '(?i)^win-picker(\.exe)?$' | is-not-empty) {
    ^$win_picker refresh wp | complete | ignore
  }
}
