param([string]$Theme, [string]$Wallpaper, [switch]$List)
$ErrorActionPreference = 'Stop'

$config = Join-Path $HOME '.config/wallust'
$schemes = Join-Path $config 'colorschemes'
$state = Join-Path $HOME '.local/state/theme'

# -List prints the themes as JSON for win-picker's th source: name, the
# theme's first wallpaper, whether it's the one set, and its colors.
if ($List) {
    $current = Get-Content -LiteralPath $state -TotalCount 1 -ErrorAction SilentlyContinue
    Get-ChildItem -LiteralPath $schemes -Filter *.json | Sort-Object BaseName | ForEach-Object {
        $scheme = Get-Content -LiteralPath $_.FullName -Raw | ConvertFrom-Json
        $wall = Get-ChildItem -LiteralPath (Join-Path $HOME ".local/share/wallpapers/$($_.BaseName)") -File -ErrorAction SilentlyContinue |
            Sort-Object Name | Select-Object -First 1
        [ordered]@{
            name      = $_.BaseName
            wallpaper = if ($wall) { $wall.FullName } else { '' }
            current   = $_.BaseName -eq $current
            special   = $scheme.special
            colors    = $scheme.colors
        }
    } | ConvertTo-Json -AsArray -Depth 4 -Compress
    exit 0
}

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

# Keep DBeaver's dropins link intact across scoop updates (UTF-8 without BOM
# so Eclipse's Java properties reader parses the `path=` key cleanly).
$scoop = if ($env:SCOOP) { $env:SCOOP } else { Join-Path $HOME 'scoop' }
$dbeaverCurrent = Join-Path $scoop 'apps/dbeaver/current'
$dbeaverPlugin = Join-Path $HOME '.local/share/dbeaver-wallust'
if ((Test-Path -LiteralPath $dbeaverCurrent) -and (Test-Path -LiteralPath $dbeaverPlugin)) {
    $dropins = Join-Path $dbeaverCurrent 'dropins'
    $linkFile = Join-Path $dropins 'wallust.link'
    $expected = "path=$($dbeaverPlugin -replace '\\', '/')`n"
    if (-not (Test-Path -LiteralPath $linkFile) -or ([System.IO.File]::ReadAllText($linkFile) -ne $expected)) {
        New-Item -ItemType Directory -Force -Path $dropins | Out-Null
        [System.IO.File]::WriteAllText($linkFile, $expected, [System.Text.UTF8Encoding]::new($false))
    }
}

if (Get-ChildItem 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Lxss' -ErrorAction SilentlyContinue) {
    Start-Process wsl.exe -ArgumentList '--exec', 'sh', '-c', '$HOME/.local/bin/wallust-sync' -WindowStyle Hidden
}

& (Join-Path $PSScriptRoot 'set_wall.ps1') $Wallpaper
$wallExit = $LASTEXITCODE

# win-picker's th source marks the theme set, and its wp source lists this
# theme's wallpapers (set_wall refreshes wp too; a second refresh while one
# runs does nothing).
$winPicker = Join-Path $HOME 'bin\win-picker.exe'
if ((Test-Path -LiteralPath $winPicker) -and (Get-Process win-picker -ErrorAction SilentlyContinue)) {
    & $winPicker refresh th wp 2>$null
}
exit $wallExit
