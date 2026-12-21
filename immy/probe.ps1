param([Parameter(Mandatory)][string]$Package)
$ErrorActionPreference = 'Stop'
$dir = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid())
try {
    [IO.Compression.ZipFile]::ExtractToDirectory((Resolve-Path $Package).Path, $dir)
    & ./Tests/Engine/Get-AnalyzerDependencies.ps1 | ForEach-Object { Add-Type -Path $_ }
    Import-Module "$dir/PSScriptAnalyzer/PSScriptAnalyzer.psd1"
    if (!(Invoke-ScriptAnalyzer -ScriptDefinition 'gci' -IncludeRule PSAvoidUsingCmdletAliases)) {
        throw 'Expected an alias diagnostic'
    }
} finally {
    Remove-Item $dir -Recurse -Force
}
