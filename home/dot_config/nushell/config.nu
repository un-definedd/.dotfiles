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
if "status_line" in $env.config { $env.config.status_line.signature = false }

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
    $env.PROMPT_INDICATOR_VI_INSERT = $"(ansi $wal.prompt.indicator): (ansi reset)"
    $env.PROMPT_INDICATOR_VI_NORMAL = $"(ansi $wal.prompt.indicator)> (ansi reset)"
    $env.PROMPT_COMMAND = {||
      let p = $env.WALLUST_PROMPT
      let dir = if ($env.PWD | str starts-with $nu.home-dir) { $env.PWD | str replace $nu.home-dir "~" } else { $env.PWD }
      let sep = $"(ansi reset)(ansi $p.separator)/(ansi reset)(ansi $p.path)"
      let wsl = if ($env.WSL_DISTRO_NAME? | is-not-empty) { $"(ansi ($p.wsl? | default $p.indicator))[WSL](ansi reset) " } else { "" }
      $"($wsl)(ansi $p.path)($dir | str replace --all "/" $sep)(ansi reset)"
    }
  }
}

alias et = exit
alias nls = ls
alias ls = eza --icons --group-directories-first
alias ll = eza -l --icons --git --group-directories-first
alias la = eza -la --icons --git --group-directories-first
alias lg = lazygit
alias cat = bat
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

def copy [] {
  if $nu.os-info.name == "windows" {
    $in | ^clip
  } else if ($env.WSL_DISTRO_NAME? | is-not-empty) {
    $in | ^/mnt/c/Windows/System32/clip.exe
  } else {
    $in | ^wl-copy
  }
}

def cwd [--windows (-w)] {
  if $windows { ^wslpath -w $env.PWD | str trim | copy } else { $env.PWD | copy }
}

def fzf-history [] {
  let pick = history
    | get command
    | reverse
    | uniq
    | str join (char nul)
    | ^fzf --read0 --scheme=history --height=40% --query (commandline)
    | complete
  if $pick.exit_code == 0 {
    commandline edit --replace ($pick.stdout | str trim --right)
  }
}

$env.config.keybindings = $env.config.keybindings | append {
  name: fzf_history
  modifier: control
  keycode: char_r
  mode: [vi_insert vi_normal]
  event: { send: executehostcommand cmd: "fzf-history" }
}

def o [target: string = "."] {
  if ($env.WSL_DISTRO_NAME? | is-empty) {
    start $target
  } else {
    let arg = if ($target =~ '^[a-z]+://') { $target } else { ^wslpath -w ($target | path expand) }
    ^/mnt/c/Windows/explorer.exe $arg | complete | ignore
  }
}

def --env z [directory?: path] { if $directory == null { cd } else { cd $directory } }
const zoxide_file = $nu.default-config-dir | path join zoxide.nu
const zoxide_source = if ($zoxide_file | path exists) { $zoxide_file } else { null }
source $zoxide_source

alias cd = z
