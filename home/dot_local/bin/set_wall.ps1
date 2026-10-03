param([string]$Path)
$ErrorActionPreference = 'Stop'

$wallDir = Join-Path $HOME 'Sync/wallpapers'
$apply = $true

if (-not $Path -and (Test-Path $wallDir)) {
    $Path = Get-ChildItem $wallDir -Recurse -File -Include *.jpg, *.jpeg, *.png, *.webp |
        Where-Object { $_.FullName -notmatch '[\\/](mobile|pfp)[\\/]' } |
        Get-Random |
        Select-Object -ExpandProperty FullName
}

if (-not $Path) {
    $apply = $false
    $Path = (Get-ItemProperty 'HKCU:\Control Panel\Desktop').WallPaper
    if (-not $Path -or -not (Test-Path $Path)) {
        $Path = Join-Path $env:APPDATA 'Microsoft/Windows/Themes/TranscodedWallpaper'
    }
}

if (-not (Test-Path $Path)) {
    Write-Error "No wallpaper found."
    exit 1
}
$Path = (Resolve-Path $Path).Path

if ($apply) {
    Add-Type -TypeDefinition @'
using System.Runtime.InteropServices;
public static class Wallpaper {
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    public static extern int SystemParametersInfo(int action, int param, string value, int flags);
}
'@
    [Wallpaper]::SystemParametersInfo(20, 0, $Path, 3) | Out-Null
}

wallust run $Path -s -q -d (Join-Path $HOME '.config/wallust')
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

if (Get-Command yasbc -ErrorAction SilentlyContinue) {
    yasbc reload | Out-Null
}

$stage = Join-Path $HOME '.cache/wallust-wsl'
if ((Test-Path $stage) -and (Get-Command wsl.exe -ErrorAction SilentlyContinue)) {
    wsl.exe -e sh -c 'cp -r "$(wslpath -a "$1")/." "$HOME/" && { tmux source-file -q "$HOME/.config/tmux/wallust.conf" 2>/dev/null || true; }' sh $stage
    if ($LASTEXITCODE -ne 0) { Write-Warning "Could not sync colours into WSL." }
}
