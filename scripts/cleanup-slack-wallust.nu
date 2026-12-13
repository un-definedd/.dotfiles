#!/usr/bin/env nu

# One-time cleanup for the removed slack-wallust CDP wrapper on Windows.
# Restores stock Scoop Slack shortcut, removes wrapper files & Slack-Wallust
# profile, and resets the slack:// protocol handler if it pointed at the wrapper.
def main [] {
  if $nu.os-info.name != "windows" {
    print "Nothing to clean up on non-Windows."
    return
  }

  let files = [
    ($nu.home-dir | path join ".local" "bin" "slack-wallust.mjs")
    ($nu.home-dir | path join ".local" "bin" "slack-wallust.ps1")
    ($nu.home-dir | path join ".local" "bin" "slack-wallust.cmd")
    ($nu.home-dir | path join ".cache" "wallust" "slack.css")
    ($nu.home-dir | path join ".config" "wallust" "templates" "slack.css")
  ]
  for f in $files {
    if ($f | path exists) {
      rm -f $f
      print $"removed ($f)"
    }
  }

  let appdata = $env.APPDATA? | default ($nu.home-dir | path join "AppData" "Roaming")
  let profile = $appdata | path join "Slack-Wallust"
  if ($profile | path exists) {
    try {
      rm -rf $profile
      print $"removed ($profile)"
    } catch {
      print -e $"could not remove ($profile) — quit Slack completely (including system tray) and re-run this script"
    }
  }

  let scoop = $env.SCOOP? | default ($nu.home-dir | path join "scoop")
  let slack_exe = $scoop | path join "apps" "slack" "current" "slack.exe"
  if ($slack_exe | path exists) and (which scoop | is-not-empty) {
    print "restoring Scoop Slack shortcut via `scoop reset slack`..."
    ^scoop reset slack
  }

  let cmd_key = 'HKCU\Software\Classes\slack\shell\open\command'
  let cur = ^reg query $cmd_key /ve | complete
  if $cur.exit_code == 0 and ($cur.stdout | str contains "slack-wallust") {
    if ($slack_exe | path exists) {
      ^reg add $cmd_key /ve /t REG_SZ /d $'"($slack_exe)" "%1"' /f | complete | ignore
      print $"restored slack:// protocol handler to ($slack_exe)"
    } else {
      ^reg delete $cmd_key /f | complete | ignore
      print "removed slack-wallust slack:// protocol handler"
    }
  }

  let theme_file = $nu.home-dir | path join ".cache" "wallust" "slack-theme.txt"
  if ($theme_file | path exists) {
    let hex = open --raw $theme_file | str trim
    print $"\nCurrent Slack custom theme string \(($theme_file)\):\n  ($hex)"
  }
}
