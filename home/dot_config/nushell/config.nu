$env.config.shell_integration.osc133 = false
$env.config.show_banner = false
$env.config.buffer_editor = "nvim"
$env.config.edit_mode = "vi"
$env.config.cursor_shape.vi_insert = "line"
$env.config.completions.algorithm = "fuzzy"
$env.config.cursor_shape.vi_normal = "block"
$env.config.rm.always_trash = true
$env.config.table.header_on_separator = false
$env.config.datetime_format.normal = "%d/%m/%y %I:%M:%S %p"
$env.config.datetime_format.table = "%d/%m/%y %I:%M:%S %p"
$env.config.table.mode = 'default'

if ($env.WSL_DISTRO_NAME? | is-not-empty) {
  let original_prompt = $env.PROMPT_COMMAND? | default {|| $env.PWD }
  $env.PROMPT_COMMAND = {|| $"[WSL] (do $original_prompt)" }
}

$env.config.hooks.pre_prompt = $env.config.hooks.pre_prompt | append {
  code: {||
    let file = $nu.default-config-dir | path join "wallust.nuon"
    if not ($file | path exists) { return }
    let modified = ls ($file | path expand) | get 0.modified
    if $modified == $env.WALLUST_MODIFIED? { return }
    let wal = open $file
    $env.WALLUST_MODIFIED = $modified
    $env.WALLUST_PROMPT = $wal.prompt
    $env.config.color_config = $env.config.color_config | merge $wal.color_config
    if ($env.TMUX? | is-not-empty) {
      ^tmux source-file -q ($nu.home-dir | path join ".config" "tmux" "wallust.conf")
    }
    $env.PROMPT_INDICATOR_VI_INSERT = $"(ansi $wal.prompt.indicator): (ansi reset)"
    $env.PROMPT_INDICATOR_VI_NORMAL = $"(ansi $wal.prompt.indicator)> (ansi reset)"
    $env.PROMPT_COMMAND = {||
      let p = $env.WALLUST_PROMPT
      let dir = if ($env.PWD | str starts-with $nu.home-dir) { $env.PWD | str replace $nu.home-dir "~" } else { $env.PWD }
      let sep = $"(ansi reset)(ansi $p.separator)/(ansi reset)(ansi $p.path)"
      let wsl = if ($env.WSL_DISTRO_NAME? | is-not-empty) { "[WSL] " } else { "" }
      $"($wsl)(ansi $p.path)($dir | str replace --all "/" $sep)(ansi reset)"
    }
  }
}

alias et = exit
alias ll = ls -l
alias lg = lazygit
alias cat = bat
alias copy = clip
alias v = nvim
alias vi = nvim
alias vim = nvim
alias g = git
alias gs = git status
alias gc = git commit -m
alias ga = git add
alias gl = git log --oneline
alias man = help
alias reload = exec nu

def o [target: string = "."] {
  if ($env.WSL_DISTRO_NAME? | is-empty) {
    start $target
  } else {
    let arg = if ($target =~ '^[a-z]+://') { $target } else { ^wslpath -w ($target | path expand) }
    ^/mnt/c/Windows/explorer.exe $arg | complete | ignore
  }
}

source ($nu.default-config-dir | path join zoxide.nu)

alias cd = z

use ($nu.default-config-dir | path join mise.nu)
