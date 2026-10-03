# Removes links under the rotz/link-windows-dotfiles.ps1 destinations that point into this
# repo (symlinks, junctions, and hard links from the linker's fallback) so chezmoi can write
# real files. Only the link entry is removed; the repo file or directory is never touched.
[CmdletBinding()]
param([switch]$Apply, [string]$HomeDir = $HOME)

$ErrorActionPreference = 'Stop'

$sep = [IO.Path]::DirectorySeparatorChar
$repo = (Resolve-Path -LiteralPath (Split-Path -Parent $PSScriptRoot)).Path.TrimEnd($sep)
# fsutil prints hard link names without the drive letter.
$repoNoDrive = $repo.Substring(2)

$roots = @(
    @{ Path = $HomeDir; Recurse = $false }
    @{ Path = (Join-Path $HomeDir '.config'); Recurse = $true }
    @{ Path = (Join-Path $HomeDir '.pi'); Recurse = $true }
    @{ Path = (Join-Path $HomeDir 'Documents\PowerShell'); Recurse = $true }
    @{ Path = (Join-Path $HomeDir 'Documents\WindowsPowerShell'); Recurse = $true }
    @{ Path = (Join-Path $env:APPDATA 'nushell'); Recurse = $true }
    @{ Path = (Join-Path $env:APPDATA 'nushell-local'); Recurse = $true }
    @{ Path = (Join-Path $env:APPDATA 'Code\User'); Recurse = $true }
    @{ Path = (Join-Path $env:APPDATA 'Cursor\User'); Recurse = $true }
    @{ Path = (Join-Path $env:LOCALAPPDATA 'lazygit'); Recurse = $true }
    @{ Path = (Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs\Startup'); Recurse = $false }
)

function Test-InRepo([string]$Path) {
    $p = $Path.TrimEnd($sep)
    return $p.Equals($repo, 'OrdinalIgnoreCase') -or $p.StartsWith("$repo$sep", 'OrdinalIgnoreCase')
}

function Get-RepoLinkTarget($Item) {
    if ($Item.Attributes -band [IO.FileAttributes]::ReparsePoint) {
        $target = @($Item.Target)[0]
        if (-not $target) { return $null }
        if (-not [IO.Path]::IsPathRooted($target)) { $target = Join-Path (Split-Path -Parent $Item.FullName) $target }
        $target = [IO.Path]::GetFullPath($target)
        if (Test-InRepo $target) { return $target }
        return $null
    }
    if (-not $Item.PSIsContainer -and $Item.LinkType -eq 'HardLink') {
        foreach ($name in (fsutil hardlink list $Item.FullName 2>$null)) {
            if ($name.StartsWith("$repoNoDrive\", 'OrdinalIgnoreCase')) { return "$($repo.Substring(0, 2))$name" }
        }
    }
    return $null
}

function Find-Links([string]$Dir, [bool]$Recurse) {
    foreach ($item in (Get-ChildItem -LiteralPath $Dir -Force -ErrorAction SilentlyContinue)) {
        if (Test-InRepo $item.FullName) { continue }
        $target = Get-RepoLinkTarget $item
        if ($target) {
            [pscustomobject]@{ Item = $item; Target = $target }
        }
        elseif ($Recurse -and $item.PSIsContainer -and -not ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            Find-Links $item.FullName $true
        }
    }
}

$found = foreach ($root in $roots) {
    if (Test-Path -LiteralPath $root.Path) { Find-Links $root.Path $root.Recurse }
}

foreach ($link in $found) {
    $kind = if ($link.Item.LinkType) { $link.Item.LinkType } else { 'link' }
    if ($Apply) {
        # Non-recursive delete removes a directory symlink/junction without following it.
        if ($link.Item.PSIsContainer) { [IO.Directory]::Delete($link.Item.FullName, $false) }
        else { [IO.File]::Delete($link.Item.FullName) }
        Write-Host "removed  [$kind] $($link.Item.FullName) -> $($link.Target)"
    }
    else {
        Write-Host "would remove  [$kind] $($link.Item.FullName) -> $($link.Target)"
    }
}

$count = @($found).Count
if ($count -eq 0) { Write-Host "no links into $repo" }
elseif (-not $Apply) { Write-Host "$count link(s); re-run with -Apply to remove them" }
