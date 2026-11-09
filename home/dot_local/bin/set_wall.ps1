param([string]$Path)
$ErrorActionPreference = 'Stop'

$theme = Get-Content (Join-Path $HOME '.local/state/theme') -ErrorAction SilentlyContinue
$dir = Join-Path $HOME ".local/share/wallpapers/$theme"
$saved = Join-Path $HOME ".local/state/wallpapers/$(if ($theme) { $theme } else { 'none' })"
if (-not $Path -and (Test-Path -LiteralPath $saved -PathType Leaf)) {
    $Path = Get-Content -LiteralPath $saved -TotalCount 1
    if (-not $Path -or -not (Test-Path -LiteralPath $Path -PathType Leaf)) { $Path = $null }
}
if (-not $Path) {
    if ($theme -and (Test-Path -LiteralPath $dir)) {
        $Path = Get-ChildItem -LiteralPath $dir -File | Get-Random | ForEach-Object FullName
    }
    if (-not $Path) {
        [Console]::Error.WriteLine("No wallpapers for theme '$theme' in $dir")
        exit 1
    }
} elseif (-not (Test-Path -LiteralPath $Path -PathType Leaf) -and (Test-Path -LiteralPath (Join-Path $dir $Path) -PathType Leaf)) {
    $Path = Join-Path $dir $Path
}
if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
    [Console]::Error.WriteLine("Wallpaper not found: $Path")
    exit 1
}
$Path = (Resolve-Path -LiteralPath $Path).Path

Add-Type -TypeDefinition @'
using System.Runtime.InteropServices;
public static class Wallpaper {
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    public static extern int SystemParametersInfo(int action, int param, string value, int flags);
}
'@
if ([Wallpaper]::SystemParametersInfo(20, 0, $Path, 3) -eq 0) {
    [Console]::Error.WriteLine("Could not set wallpaper: $Path")
    exit 1
}
New-Item -ItemType Directory -Force -Path (Split-Path $saved) | Out-Null
Set-Content -LiteralPath $saved -Value $Path
