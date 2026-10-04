[CmdletBinding()]
param([switch]$Apply, [string]$HomeDir = $HOME)

$ErrorActionPreference = 'Stop'

$paths = @(
    '.gitconfig'
    '.ideavimrc'
    '.wezterm.lua'
    '.config/cava/config'
    '.config/kanata/kanata.kbd'
    '.config/komorebi/applications.json'
    '.config/komorebi/komorebi.bar.json'
    '.config/komorebi/komorebi.json'
    '.config/mcp/mcp.json'
    '.config/whkdrc'
    '.config/winfetch/config.ps1'
    '.config/yasb/config.yaml'
    '.config/yasb/styles.css'
    '.pi/agent/keybindings.json'
    '.pi/agent/mcp.json'
    '.pi/agent/settings.json'
    'Documents/PowerShell/Microsoft.PowerShell_profile.ps1'
    'AppData/Local/lazygit/config.yml'
    'AppData/Roaming/Code/User/keybindings.json'
    'AppData/Roaming/Code/User/settings.json'
    'AppData/Roaming/nushell/config.nu'
    'AppData/Roaming/nushell/env.nu'
    'AppData/Roaming/nushell-local/secrets.example.nu'
    'AppData/Roaming/Microsoft/Windows/Start Menu/Programs/Startup/komorebi.ahk'
) | ForEach-Object { Join-Path $HomeDir $_ }

$count = 0
foreach ($path in $paths) {
    $item = Get-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue
    if (-not $item) { continue }
    if (-not $item.LinkType) {
        Write-Host "kept (regular file)  $path"
        continue
    }
    $count++
    $type = $item.LinkType
    if ($Apply) {
        if ($item.PSIsContainer) { [IO.Directory]::Delete($path, $false) } else { [IO.File]::Delete($path) }
        Write-Host "removed  [$type] $path"
    }
    else {
        Write-Host "would remove  [$type] $path"
    }
}

if ($count -eq 0) { Write-Host 'no rotz links found' }
elseif (-not $Apply) { Write-Host "$count link(s); re-run with -Apply to remove them" }
