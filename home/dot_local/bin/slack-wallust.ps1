param(
    [switch]$Sync,
    [switch]$EnsureShortcut,
    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$SlackArgs
)
$ErrorActionPreference = 'Stop'

if ($EnsureShortcut) {
    $scoop = if ($env:SCOOP) { $env:SCOOP } else { Join-Path $HOME 'scoop' }
    $slackExe = Join-Path $scoop 'apps/slack/current/slack.exe'
    $pwsh = (Get-Command pwsh -ErrorAction SilentlyContinue).Source
    if ((Test-Path -LiteralPath $slackExe) -and $pwsh) {
        $shortcutPath = Join-Path ([Environment]::GetFolderPath('Programs')) 'Scoop Apps\Slack.lnk'
        if (Test-Path -LiteralPath (Split-Path $shortcutPath)) {
            $expectedArgs = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$PSCommandPath`""
            $shell = New-Object -ComObject WScript.Shell
            $shortcut = $shell.CreateShortcut($shortcutPath)
            if ($shortcut.TargetPath -ne $pwsh -or $shortcut.Arguments -ne $expectedArgs) {
                $shortcut.TargetPath = $pwsh
                $shortcut.Arguments = $expectedArgs
                $shortcut.IconLocation = "$slackExe,0"
                $shortcut.WindowStyle = 7
                $shortcut.Save()
            }
        }
    }
    exit 0
}

$script = Join-Path $PSScriptRoot 'slack-wallust.mjs'
$runtime = Get-Command node -ErrorAction SilentlyContinue
if (-not $runtime) { $runtime = Get-Command bun -ErrorAction SilentlyContinue }
if (-not $runtime) {
    [Console]::Error.WriteLine('slack-wallust requires node or bun on PATH')
    exit 1
}

if ($Sync) {
    & $runtime.Source $script '--sync'
    exit $LASTEXITCODE
}

$argList = @($script) + ($SlackArgs | Where-Object { $_ })
Start-Process -FilePath $runtime.Source -ArgumentList $argList -WindowStyle Hidden
