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
source ~/.zoxide.nu

alias cd = z

let mise_path = $nu.default-config-dir | path join mise.nu
^mise activate nu | save $mise_path --force
