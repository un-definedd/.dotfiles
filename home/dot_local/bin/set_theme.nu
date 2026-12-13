#!/usr/bin/env nu

def main [
  theme?: string
  wallpaper?: string
  --list
] {
  let config = $nu.home-dir | path join ".config" "wallust"
  let schemes = $config | path join "colorschemes"
  let state = $nu.home-dir | path join ".local" "state" "theme"

  # --list prints the themes as JSON for win-picker's th source: name, the
  # theme's first wallpaper, whether it's the one set, and its colors.
  if $list {
    let current = if ($state | path exists) {
      open --raw $state | lines | get 0? | default "" | str trim
    } else { "" }
    ls $schemes
    | where type == file and ($it.name | str ends-with ".json")
    | sort-by {|f| $f.name | path parse | get stem }
    | each {|f|
      let name = $f.name | path parse | get stem
      let scheme = open $f.name
      let wall_dir = $nu.home-dir | path join ".local" "share" "wallpapers" $name
      let wall = if ($wall_dir | path exists) {
        ls $wall_dir | where type == file | sort-by name | get 0?.name? | default ""
      } else { "" }
      {
        name: $name
        wallpaper: $wall
        current: ($name == $current)
        special: $scheme.special
        colors: $scheme.colors
      }
    }
    | to json --raw
    | print
    return
  }

  let theme = if ($theme | is-empty) {
    let picked = ls $schemes
      | where type == file and ($it.name | str ends-with ".json")
      | each {|f| $f.name | path parse | get stem }
      | sort
      | str join (char nl)
      | ^fzf --height 40% --reverse --prompt "theme> "
      | complete
    if $picked.exit_code != 0 or ($picked.stdout | str trim | is-empty) { return }
    $picked.stdout | str trim
  } else {
    $theme
  }

  let scheme = $schemes | path join $"($theme).json"
  if not ($scheme | path exists) {
    print -e $"Unknown theme: ($theme)"
    exit 1
  }

  ^wallust cs $scheme -s -q -d $config
  mkdir ($state | path dirname)
  $"($theme)\n" | save -f $state

  # Keep DBeaver's Wallust theme bundle registered in SimpleConfigurator's
  # bundles.info across scoop updates (DBeaver CE doesn't auto-start the
  # Equinox dropins reconciler, so dropins/*.link files are ignored).
  let scoop = $env.SCOOP? | default ($nu.home-dir | path join "scoop")
  let dbeaver_bundle = $nu.home-dir | path join ".local" "share" "dbeaver-wallust" "eclipse" "plugins" "io.github.wallust.dbeaver.theme_1.0.0"
  let bundles_info = $scoop | path join "apps" "dbeaver" "current" "configuration" "org.eclipse.equinox.simpleconfigurator" "bundles.info"
  if ($bundles_info | path exists) and ($dbeaver_bundle | path exists) {
    let uri_path = $dbeaver_bundle
      | str replace --all '\' '/'
      | str trim --right --char '/'
      | str replace --all '%' '%25'
      | str replace --all ' ' '%20'
      | str replace --all '#' '%23'
      | str replace --all '?' '%3F'
    let entry = $"io.github.wallust.dbeaver.theme,1.0.0,file:/($uri_path)/,4,false"
    let lines = open --raw $bundles_info | lines
    if $entry not-in $lines {
      $lines
      | where {|l| not ($l | str starts-with "io.github.wallust.dbeaver.theme,") }
      | append $entry
      | str join (char nl)
      | $"($in)(char nl)"
      | save -f $bundles_info
    }
  }

  # Keep Scoop's Slack Start Menu shortcut pointing at slack-wallust.ps1 across
  # scoop updates, and live-push the new CSS to any running Slack CDP session.
  let slack_exe = $scoop | path join "apps" "slack" "current" "slack.exe"
  let slack_script = $env.FILE_PWD | path join "slack-wallust.mjs"
  let slack_launcher = $env.FILE_PWD | path join "slack-wallust.ps1"
  if ($slack_exe | path exists) and ($slack_script | path exists) {
    if ($slack_launcher | path exists) and (which pwsh | is-not-empty) {
      ^pwsh -NoProfile -ExecutionPolicy Bypass -File $slack_launcher -EnsureShortcut | complete | ignore
    }
    let runtime = [node bun] | where {|r| which $r | is-not-empty } | get 0?
    if ($runtime != null) {
      ^$runtime $slack_script --sync | complete | ignore
    }
  }

  if (which wsl.exe | is-not-empty) {
    let lxss = ^reg query 'HKCU\Software\Microsoft\Windows\CurrentVersion\Lxss' | complete
    if $lxss.exit_code == 0 and ($lxss.stdout | lines | any {|l| $l | str starts-with 'HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Lxss\' }) {
      ^wsl.exe --exec sh -c '$HOME/.local/bin/wallust-sync' | complete | ignore
    }
  }

  let wall_args = if ($wallpaper | is-not-empty) { [$wallpaper] } else { [] }
  let wall = ^$nu.current-exe --no-config-file ($env.FILE_PWD | path join "set_wall.nu") ...$wall_args | complete
  if ($wall.stdout | is-not-empty) { print -n $wall.stdout }
  if ($wall.stderr | is-not-empty) { print -en $wall.stderr }

  # win-picker's th source marks the theme set, and its wp source lists this
  # theme's wallpapers (set_wall refreshes wp too; a second refresh while one
  # runs does nothing).
  let win_picker = $nu.home-dir | path join "bin" "win-picker.exe"
  if ($win_picker | path exists) and (ps | where name =~ '(?i)^win-picker(\.exe)?$' | is-not-empty) {
    ^$win_picker refresh th wp | complete | ignore
  }
  exit $wall.exit_code
}
