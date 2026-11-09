param([string]$Theme, [string]$Wallpaper)
$ErrorActionPreference = 'Stop'

$config = Join-Path $HOME '.config/wallust'
$schemes = Join-Path $config 'colorschemes'
$state = Join-Path $HOME '.local/state/theme'

if (-not $Theme) {
    $Theme = Get-ChildItem -LiteralPath $schemes -Filter *.json | ForEach-Object BaseName | fzf --height 40% --reverse --prompt 'theme> '
    if (-not $Theme) { exit 0 }
}
$scheme = Join-Path $schemes "$Theme.json"
if (-not (Test-Path -LiteralPath $scheme)) {
    [Console]::Error.WriteLine("Unknown theme: $Theme")
    exit 1
}

wallust cs $scheme -s -q -d $config
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
New-Item -ItemType Directory -Force -Path (Split-Path $state) | Out-Null
Set-Content -LiteralPath $state -Value $Theme

if (Get-ChildItem 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Lxss' -ErrorAction SilentlyContinue) {
    Start-Process wsl.exe -ArgumentList '--exec', 'sh', '-c', '$HOME/.local/bin/wallust-sync' -WindowStyle Hidden
}

if ((Get-Command yasbc -ErrorAction SilentlyContinue) -and (Get-Process yasb -ErrorAction SilentlyContinue)) {
    yasbc stop | Out-Null
    for ($i = 0; $i -lt 50 -and (Get-Process yasb -ErrorAction SilentlyContinue); $i++) {
        Start-Sleep -Milliseconds 100
    }
    yasbc start --silent | Out-Null
}

& (Join-Path $PSScriptRoot 'set_wall.ps1') $Wallpaper
