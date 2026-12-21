$ErrorActionPreference = 'Stop'
# The host supplies these assemblies. Stage them only after packing for child pwsh processes.
$module = Get-Item ./out/PSScriptAnalyzer/*/PSScriptAnalyzer.psd1
& ./Tests/Engine/Get-AnalyzerDependencies.ps1 | Copy-Item -Destination "$($module.Directory)/PSv7"
$env:PSModulePath = "$PWD/out$([IO.Path]::PathSeparator)$env:PSModulePath"
Import-Module $module.FullName
# Cold profile loading can exceed the analyzer's 10-second per-rule timeout on CI.
# Populate the shared cache before the command and type rules run.
$profiles = Get-Item "$($module.Directory)/compatibility_profiles"
Add-Type -Path "$($module.Directory)/PSv7/Microsoft.PowerShell.CrossCompatibility.dll"
$loader = [Microsoft.PowerShell.CrossCompatibility.Retrieval.CompatibilityProfileLoader]::StaticInstance
$union = $null
$null = $loader.GetProfilesWithUnion($profiles, [string[]]@(), [ref]$union)

$config = New-PesterConfiguration
$config.Run.Path = 'Tests/Build','Tests/Engine','Tests/Rules','Tests/Documentation'
$config.Run.Exit = $true
Invoke-Pester -Configuration $config
