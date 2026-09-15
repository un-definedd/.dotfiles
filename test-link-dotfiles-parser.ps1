$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2.0

# Load only parser helpers: never execute the script's linking entry point.
$tokens = $null
$parseErrors = $null
$scriptPath = Join-Path $PSScriptRoot 'link-dotfiles.ps1'
$ast = [System.Management.Automation.Language.Parser]::ParseFile($scriptPath, [ref]$tokens, [ref]$parseErrors)
if ($parseErrors.Count) { throw ($parseErrors | Out-String) }
foreach ($name in @('Remove-YamlComment', 'Unquote-YamlValue', 'Read-WindowsLinks')) {
    $fn = $ast.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $name }, $true)
    . ([scriptblock]::Create($fn.Extent.Text))
}

$temp = [IO.Path]::GetTempFileName()
try {
    foreach ($header in @('windows:', 'windows|linux:', 'linux|windows:', '"windows|linux":', "'linux | windows':")) {
        [IO.File]::WriteAllText($temp, @"
${header} # platform comment
  links:
    settings.json: '~/settings.json'
    snippets:
      - '~/one'
      - '~/two'
linux:
  links:
    excluded: '~/excluded'
"@)
        $links = @(Read-WindowsLinks $temp)
        if ($links.Count -ne 3 -or $links[0].Source -ne 'settings.json' -or $links[0].Destination -ne '~/settings.json' -or $links[2].Destination -ne '~/two') {
            throw "Unexpected parser result for $header"
        }
    }
    foreach ($header in @('linux:', 'darwin|linux:', 'notwindows:', 'windows-extra:')) {
        [IO.File]::WriteAllText($temp, "${header}`n  links:`n    excluded: '~/excluded'`n")
        if (@(Read-WindowsLinks $temp).Count -ne 0) { throw "Unexpected Windows match: $header" }
    }
    $aiLinks = @(Read-WindowsLinks (Join-Path $PSScriptRoot 'common/ai/dot.yaml'))
    if ($aiLinks.Count -ne 3) { throw 'Expected three AI mappings' }
    Write-Host 'PASS: 9 platform-header cases and repository AI mappings; no links created.'
}
finally {
    Remove-Item -LiteralPath $temp -Force
}
