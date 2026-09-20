[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidateSet('windows-personal', 'windows-work')]
    [string]$Profile,

    [ValidateSet('common', 'ai', 'desktop')]
    [string[]]$Groups = @('common', 'ai', 'desktop')
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

$script:Skipped = @()
$script:Failed = @()

$Repo = Split-Path $PSScriptRoot -Parent

function Invoke-Checked {
    param([string]$Command, [string[]]$Arguments)

    $global:LASTEXITCODE = 0
    & $Command @Arguments

    if ($LASTEXITCODE -ne 0) { throw "$Command failed ($LASTEXITCODE)" }
}

function Install-Packages {
    param([string[]]$Packages)

    foreach ($package in $Packages) {
        $bucket, $name = $package.Split('/')

        if (Test-Path "$script:ScoopRoot/apps/$name/current") { continue }

        try {
            if (-not (Test-Path "$script:ScoopRoot/buckets/$bucket")) {
                Invoke-Checked scoop @('bucket', 'add', $bucket)
            }

            Invoke-Checked scoop @('install', $package)

            if (-not (Test-Path "$script:ScoopRoot/apps/$name/current")) {
                throw 'Scoop did not produce an installed application'
            }
        } catch {
            $script:Failed += "${package}: $_"
            Write-Warning "$package failed; continuing without elevation. $_"
        }
    }
}

$script:ScoopRoot = if ($env:SCOOP) { $env:SCOOP } else { Join-Path $HOME 'scoop' }

if (-not (Get-Command scoop -ErrorAction SilentlyContinue)) {
    # Respect execution policy; never bypass machine policy or elevate.
    Set-ExecutionPolicy RemoteSigned -Scope CurrentUser -Force
    Invoke-RestMethod https://get.scoop.sh | Invoke-Expression
    $env:PATH = "$script:ScoopRoot/shims;$env:PATH"
}

# Git is needed before adding buckets on a new machine.
Install-Packages @('main/git')

foreach ($group in ($Groups | Select-Object -Unique)) {
    switch ($group) {
        common {
            Install-Packages @(
                'main/fd', 'main/jq', 'main/fzf', 'main/eza', 'main/ripgrep',
                'main/zoxide', 'main/nu', 'main/gh', 'main/bat', 'extras/lazygit',
                'main/winfetch', 'main/lf', 'main/neovim', 'main/unzip',
                'main/trashy', 'main/lsd', 'java/openjdk11', 'main/go',
                'main/rust', 'main/fnm', 'main/uv', 'main/gcc', 'main/curl',
                'main/make', 'main/mingw', 'extras/idea', 'extras/vscode',
                'extras/wezterm', 'nerd-fonts/JetBrainsMono-NF', 'main/pwsh'
            )
        }

        desktop {
            Install-Packages @(
                'extras/komorebi', 'extras/whkd', 'extras/kanata', 'extras/yasb',
                'extras/autohotkey', 'extras/powertoys', 'extras/winmerge'
            )

            if ($Profile -eq 'windows-personal') {
                Install-Packages @('extras/brave', 'extras/wiztree')
                $script:Skipped += 'Cava: no verified official Scoop manifest; install manually.'
            } else {
                Install-Packages @('extras/dbeaver', 'extras/sqldeveloper', 'extras/bruno', 'extras/altair')

                # Nonportable installers are not safe to assume elevation-free.
                $script:Skipped += 'pgAdmin: nonportable installer excluded on work; arrange manual/IT installation.'
            }
        }

        ai {
            try {
                # Pi has a standalone Scoop package; do not also install it through npm.
                Install-Packages @('main/fnm', 'main/pi-coding-agent', 'main/uv', 'main/go')

                $fnmEnv = & fnm env --shell powershell | Out-String
                if ($LASTEXITCODE -ne 0) { throw 'fnm env failed' }
                Invoke-Expression $fnmEnv

                $releases = Invoke-RestMethod https://nodejs.org/dist/index.json
                $version = ($releases | Where-Object { $_.lts -is [string] } | Select-Object -First 1).version
                if ($version -notmatch '^v\d+\.\d+\.\d+$') { throw 'Invalid Node LTS version' }

                Invoke-Checked fnm @('install', $version)
                Invoke-Checked fnm @('use', $version)
                Invoke-Checked fnm @('default', $version)

                Invoke-Checked npm @('install', '--global', '--ignore-scripts', 'context-mode')

                $settings = Get-Content "$Repo/common/ai/pi/settings.json" -Raw | ConvertFrom-Json
                $packages = @($settings.packages | ForEach-Object {
                    if ($_ -notlike 'npm:*') { throw "Unsupported Pi package: $_" }
                    $_.Substring(4)
                })
                Invoke-Checked npm (@('install', '--prefix', "$HOME/.pi/agent/npm", '--ignore-scripts', '--no-audit', '--no-fund') + $packages)

                Invoke-Checked uv @('tool', 'install', 'markitdown-mcp')
                Invoke-Checked uv @('tool', 'install', 'markitdown')

                foreach ($entry in (Get-Content "$Repo/common/ai/skills/skills.json" -Raw | ConvertFrom-Json)) {
                    Invoke-Checked npx (@('--yes', 'skills@latest', 'add', $entry.repo, '--global', '--yes', '--copy', '--agent', 'pi', '--skill') + $entry.skills)
                }

                $script:Skipped += 'Forgejo MCP: manual Windows build/install required; credentials are always local.'
            } catch {
                $script:Failed += "AI tooling: $_"
            }
        }
    }
}

Write-Host "Profile: $Profile"
foreach ($item in $script:Skipped) { Write-Warning "SKIPPED: $item" }
foreach ($item in $script:Failed) { Write-Warning "FAILED: $item" }

if ($script:Failed.Count) { exit 1 }
