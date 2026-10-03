param([string]$Path)
$ErrorActionPreference = 'Stop'

if (-not $Path) {
    [Console]::Error.WriteLine("Usage: set_wall <image>")
    exit 1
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

wallust run $Path -s -q -d (Join-Path $HOME '.config/wallust')
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

if (Get-Command yasbc -ErrorAction SilentlyContinue) {
    yasbc reload | Out-Null
}
