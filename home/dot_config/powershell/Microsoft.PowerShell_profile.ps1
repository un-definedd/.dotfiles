[console]::InputEncoding = [console]::OutputEncoding = New-Object System.Text.UTF8Encoding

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

${function:admin} = { Start-Process wezterm-gui -Verb runAs }
${function:betterCat} = { bat -p $args }
${function:ezaLs} = { eza --icons --group-directories-first $args }
${function:ll} = { eza -l --icons --git --group-directories-first $args }
${function:la} = { eza -la --icons --git --group-directories-first $args }
${function:touch} = { New-Item $args }

Set-Alias grep rg
Set-Alias -Name cat -Value betterCat -Force
Set-Alias -Name ls -Value ezaLs -Force -Option AllScope
Set-Alias -Name su -Value admin
Set-Alias -Name sudo -Value admin
