param([string]$Path, [switch]$Pick)
$ErrorActionPreference = 'Stop'

$theme = Get-Content (Join-Path $HOME '.local/state/theme') -ErrorAction SilentlyContinue
$dir = Join-Path $HOME ".local/share/wallpapers/$theme"
$walls = @()
if ($theme -and (Test-Path -LiteralPath $dir)) {
    $walls = @(Get-ChildItem -LiteralPath $dir -File | Sort-Object Name)
}
$random = 'random'

if ($Pick -or $Path -eq '--pick') {
    $Path = @($random) + @($walls | ForEach-Object Name) | fzf --height 40% --reverse --prompt 'wallpaper> '
    if (-not $Path) { exit 0 }
    $Path = if ($Path -eq $random) { '' } else { Join-Path $dir $Path }
}

if (-not $Path) {
    $Path = $walls | Get-Random | ForEach-Object FullName
    if (-not $Path) {
        [Console]::Error.WriteLine("No wallpapers for theme '$theme' in $dir")
        exit 1
    }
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
