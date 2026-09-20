[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [string]$Root,
    [string]$Profile = $env:ROTZ_PROFILE,
    [switch]$Force,
    [switch]$NoFallback
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

function Expand-DotPath {
    param([Parameter(Mandatory = $true)][string]$Path)

    $Path = [Environment]::ExpandEnvironmentVariables($Path)
    if ($Path -eq '~') { return $HOME }
    if ($Path.StartsWith('~/') -or $Path.StartsWith('~\')) {
        return Join-Path $HOME $Path.Substring(2)
    }
    return $Path
}

function Remove-YamlComment {
    param([string]$Line)

    $single = $false
    $double = $false
    for ($i = 0; $i -lt $Line.Length; $i++) {
        $c = $Line[$i]
        if ($c -eq "'" -and -not $double) { $single = -not $single }
        elseif ($c -eq '"' -and -not $single) { $double = -not $double }
        elseif ($c -eq '#' -and -not $single -and -not $double) {
            return $Line.Substring(0, $i)
        }
    }
    return $Line
}

function Unquote-YamlValue {
    param([string]$Value)

    $Value = $Value.Trim()
    if ($Value.Length -ge 2) {
        if (($Value[0] -eq "'" -and $Value[$Value.Length - 1] -eq "'") -or
            ($Value[0] -eq '"' -and $Value[$Value.Length - 1] -eq '"')) {
            return $Value.Substring(1, $Value.Length - 2)
        }
    }
    return $Value
}

function Test-WindowsSelectorHeader {
    param([Parameter(Mandatory = $true)][string]$Header)

    $profileVariable = Get-Variable -Name Profile -Scope Script -ErrorAction SilentlyContinue
    $selectedProfile = if ($profileVariable) { $profileVariable.Value } else { $null }

    foreach ($part in @($Header -split '\|' | ForEach-Object { $_.Trim() })) {
        $platform = $part -replace '\[.*$', ''
        if ($platform -ne 'windows') { continue }

        $profileMatch = [regex]::Match($part, '\[\s*config\.variables\.profile\s*=\s*(["''])(.*?)\1\s*\]')
        if (-not $profileMatch.Success) { return $true }
        if ($selectedProfile -and $selectedProfile -eq $profileMatch.Groups[2].Value) { return $true }
    }

    return $false
}

function Read-WindowsLinks {
    param([Parameter(Mandatory = $true)][string]$YamlPath)

    # This small parser intentionally handles only the part of rotz dot.yaml files
    # needed here: OS alternatives containing windows -> links -> source:
    # destination (or a destination list). This is not a general YAML parser.
    # It understands the config.variables.profile selector used by this repo.
    $inWindows = $false
    $inLinks = $false
    $currentSource = $null

    foreach ($rawLine in [IO.File]::ReadAllLines($YamlPath)) {
        $line = Remove-YamlComment $rawLine
        if ([string]::IsNullOrWhiteSpace($line)) { continue }

        $indent = $line.Length - $line.TrimStart().Length
        $text = $line.Trim()

        if ($indent -eq 0) {
            $inWindows = $false
            if ($text.EndsWith(':')) {
                $platforms = Unquote-YamlValue $text.Substring(0, $text.Length - 1)
                $inWindows = Test-WindowsSelectorHeader $platforms
            }
            $inLinks = $false
            $currentSource = $null
            continue
        }
        if (-not $inWindows) { continue }

        if ($indent -eq 2) {
            $inLinks = ($text -eq 'links:')
            $currentSource = $null
            continue
        }
        if (-not $inLinks) { continue }

        if ($indent -eq 4) {
            if ($text -notmatch '^(.+?):(?:\s*(.*))?$') {
                throw "Unsupported link entry in ${YamlPath}: $text"
            }
            $currentSource = Unquote-YamlValue $Matches[1]
            $destination = Unquote-YamlValue $Matches[2]
            if ($destination) {
                [pscustomobject]@{ Source = $currentSource; Destination = $destination }
                $currentSource = $null
            }
            continue
        }

        if ($indent -ge 6 -and $currentSource -and $text -match '^-\s+(.+)$') {
            [pscustomobject]@{
                Source = $currentSource
                Destination = (Unquote-YamlValue $Matches[1])
            }
        }
    }
}

function Test-ReparsePoint {
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) { return $false }
    return [bool]((Get-Item -LiteralPath $Path -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)
}

function New-DotLink {
    param(
        [Parameter(Mandatory = $true)][string]$Source,
        [Parameter(Mandatory = $true)][string]$Destination
    )

    if (-not (Test-Path -LiteralPath $Source)) {
        Write-Warning "Source does not exist: $Source"
        return
    }

    $destinationExists = Test-Path -LiteralPath $Destination
    if ($destinationExists) {
        if (-not $Force) {
            Write-Warning "Destination exists, skipping: $Destination (use -Force to replace it)"
            return
        }
        if ($PSCmdlet.ShouldProcess($Destination, 'Remove existing destination')) {
            Remove-Item -LiteralPath $Destination -Recurse -Force
        }
    }

    $parent = Split-Path -Parent $Destination
    if ($parent -and -not (Test-Path -LiteralPath $parent)) {
        if ($PSCmdlet.ShouldProcess($parent, 'Create parent directory')) {
            New-Item -ItemType Directory -Path $parent -Force | Out-Null
        }
    }

    if (-not $PSCmdlet.ShouldProcess($Destination, "Link to $Source")) { return }

    try {
        New-Item -ItemType SymbolicLink -Path $Destination -Target $Source -ErrorAction Stop | Out-Null
        Write-Host "symlink  $Destination -> $Source"
        return
    }
    catch {
        if ($NoFallback) { throw }
        Write-Verbose "Symbolic link failed: $($_.Exception.Message)"
    }

    # Creating symlinks without elevation requires Windows Developer Mode. These
    # fallbacks need no admin rights and behave like links for normal file access.
    $sourceItem = Get-Item -LiteralPath $Source -Force
    if ($sourceItem.PSIsContainer) {
        New-Item -ItemType Junction -Path $Destination -Target $Source | Out-Null
        Write-Host "junction $Destination -> $Source"
    }
    else {
        try {
            New-Item -ItemType HardLink -Path $Destination -Target $Source | Out-Null
            Write-Host "hardlink $Destination -> $Source"
        }
        catch {
            throw "Could not link '$Destination'. Symlinks require Developer Mode, and hard links require source and destination to be on the same drive. $($_.Exception.Message)"
        }
    }
}

# The linker lives under windows/, but common dots also contain Windows links.
if ([string]::IsNullOrWhiteSpace($Root)) {
    $Root = Split-Path -Parent $PSScriptRoot
}

$rootPath = (Resolve-Path -LiteralPath $Root).Path
$yamlFiles = Get-ChildItem -LiteralPath $rootPath -Filter dot.yaml -File -Recurse
if (-not $yamlFiles) { throw "No dot.yaml files found below $rootPath" }

$count = 0
foreach ($yaml in $yamlFiles) {
    foreach ($link in Read-WindowsLinks $yaml.FullName) {
        $source = [IO.Path]::GetFullPath((Join-Path $yaml.DirectoryName $link.Source))
        $destination = Expand-DotPath $link.Destination
        if (-not [IO.Path]::IsPathRooted($destination)) {
            $destination = [IO.Path]::GetFullPath((Join-Path $yaml.DirectoryName $destination))
        }
        New-DotLink -Source $source -Destination $destination
        $count++
    }
}

Write-Host "Processed $count Windows link entries from $($yamlFiles.Count) dot.yaml file(s)."
