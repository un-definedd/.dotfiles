[console]::InputEncoding = [console]::OutputEncoding = New-Object System.Text.UTF8Encoding

Import-Module PSReadLine
Set-PSReadLineOption -PredictionSource History
Set-PSReadLineKeyHandler -Key UpArrow -Function HistorySearchBackward
Set-PSReadLineKeyHandler -Key DownArrow -Function HistorySearchForward
Set-PSReadLineOption -EditMode Vi
Set-PSReadlineKeyHandler -Key Tab -Function MenuComplete
Set-PSReadLineOption -BellStyle None
Set-PSReadLineOption -PredictionViewStyle ListView
Set-PSReadlineOption -HistoryNoDuplicates
Set-PSReadLineOption -HistorySearchCursorMovesToEnd
Set-PSReadLineOption -ShowToolTips
Set-PSReadLineOption -Colors @{ InlinePrediction = "`e[3;2;6m" }

Set-PSReadLineKeyHandler -Key Ctrl+V `
  -BriefDescription PasteAsHereString `
  -LongDescription "Paste the clipboard text as a here string" `
  -ScriptBlock {
  param($key, $arg)

  Add-Type -Assembly PresentationCore
  if ([System.Windows.Clipboard]::ContainsText()) {
    $text = ([System.Windows.Clipboard]::GetText() -replace "\p{Zs}*`r?`n", "`n").TrimEnd()
    [Microsoft.PowerShell.PSConsoleReadLine]::Insert("@'`n$text`n'@")
  }
  else {
    [Microsoft.PowerShell.PSConsoleReadLine]::Ding()
  }
}

$fzfOpts = Join-Path $HOME '.config/fzf/wallust'
if (Test-Path $fzfOpts) { $env:FZF_DEFAULT_OPTS_FILE = $fzfOpts }
$lazygitDir = Join-Path $env:LOCALAPPDATA 'lazygit'
if (Test-Path (Join-Path $lazygitDir 'wallust.yml')) {
  $env:LG_CONFIG_FILE = (Join-Path $lazygitDir 'config.yml') + ',' + (Join-Path $lazygitDir 'wallust.yml')
}

Import-Module PSFzf
Set-PsFzfOption -PSReadlineChordProvider 'Ctrl+f' -PSReadlineChordReverseHistory 'Ctrl+r'
Set-PsFzfOption -EnableFd:$true
Set-PsFzfOption -TabExpansion
Set-Alias -Name fcd -Value Invoke-FuzzySetLocation
Set-Alias -Name fe -Value Invoke-FuzzyEdit
Set-Alias -Name fh -Value Invoke-FuzzyHistory
Set-Alias -Name fkill -Value Invoke-FuzzyKillProcess

Invoke-Expression (& {
    $hook = if ($PSVersionTable.PSVersion.Major -lt 6) { 'prompt' } else { 'pwd' }
    (zoxide init --hook $hook powershell | Out-String)
  })
Set-Alias -Name cd -Value z -Force -Option AllScope

Register-ArgumentCompleter -Native -CommandName winget -ScriptBlock {
  param($wordToComplete, $commandAst, $cursorPosition)
  [Console]::InputEncoding = [Console]::OutputEncoding = $OutputEncoding = [System.Text.Utf8Encoding]::new()
  $Local:word = $wordToComplete.Replace('"', '""')
  $Local:ast = $commandAst.ToString().Replace('"', '""')
  winget complete --word="$Local:word" --commandline "$Local:ast" --position $cursorPosition | ForEach-Object {
    [System.Management.Automation.CompletionResult]::new($_, $_, 'ParameterValue', $_)
  }
}
Import-Module -Name Microsoft.WinGet.CommandNotFound

function which ($command) {
  Get-Command -Name $command -ErrorAction SilentlyContinue |
  Select-Object -ExpandProperty Path -ErrorAction SilentlyContinue
}

function export($name, $value) {
  Set-Item -Force -Path "env:$name" -Value $value
}

function pkill($name) {
  Get-Process $name -ErrorAction SilentlyContinue | Stop-Process
}

function pgrep($name) {
  Get-Process $name
}

function find-file($name) {
  Get-ChildItem -Recurse -Filter "*${name}*" -ErrorAction SilentlyContinue | ForEach-Object {
    Write-Output "${_}"
  }
}

function winGrep($regex, $dir) {
  if ($dir) {
    Get-ChildItem $dir | Select-String $regex
    return
  }
  $input | Select-String $regex
}

function add_to_path {
  param (
    [string]$addPath,
    [ValidateSet('Process', 'User', 'Machine')]
    [string]$Scope = 'Process'
  )
  if (Test-Path $addPath) {
    $regexAddPath = [regex]::Escape($addPath)
    $arrPath = [System.Environment]::GetEnvironmentVariable('PATH', $Scope) | Where-Object { $_ -notMatch "^$regexAddPath\\?" }
    $value = ($arrPath + $addPath) -join ';'
    [System.Environment]::SetEnvironmentVariable('PATH', $value, $Scope)
  }
  else {
    Throw "'$addPath' is not a valid path."
  }
}

function Set-Environment([String] $variable, [String] $value) {
  Set-ItemProperty "HKCU:\Environment" $variable $value
  Set-Item -Force -Path "env:$variable" -Value $value
}

function Clear-RecycleBin {
  $RecBin = (New-Object -ComObject Shell.Application).Namespace(0xA)
  $RecBin.Items() | ForEach-Object { Remove-Item $_.Path -Recurse -Confirm:$false }
}

function New-Dir([String] $path) {
  New-Item $path -ItemType Directory -ErrorAction SilentlyContinue
  Set-Location $path
}

if (Get-Command rg -ErrorAction SilentlyContinue) {
  Set-Alias grep rg
}
else {
  Set-Alias grep winGrep
}
Set-Alias -Name ff -Value find-file
Set-Alias -Name mkd -Value New-Dir
Set-Alias -Name trsh -Value Clear-RecycleBin

${function:admin} = { Start-Process wezterm-gui -Verb runAs }
${function:betterCat} = { bat -p $args }
${function:ll} = { lsd -l $args }
${function:open} = { explorer $args }
${function:touch} = { New-Item $args }
${function:Set-ParentLocation} = { Set-Location .. }
${function:gs} = { git status }

Set-Alias -Name cat -Value betterCat -Force
Set-Alias -Name copy -Value clip -Force -Option AllScope
Set-Alias -Name lg -Value lazygit
Set-Alias -Name g -Value git
Set-Alias -Name v -Value nvim
Set-Alias -Name su -Value admin
Set-Alias -Name sudo -Value admin
Set-Alias ".." Set-ParentLocation
