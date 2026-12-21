$ErrorActionPreference = 'Stop'
# The host supplies these assemblies. Stage them only after packing for child pwsh processes.
$module = Get-Item ./out/PSScriptAnalyzer/*/PSScriptAnalyzer.psd1
& ./Tests/Engine/Get-AnalyzerDependencies.ps1 | Copy-Item -Destination "$($module.Directory)/PSv7"
$env:PSModulePath = "$PWD/out$([IO.Path]::PathSeparator)$env:PSModulePath"
Import-Module $module.FullName
$config = New-PesterConfiguration
$config.Run.Path = 'Tests/Build','Tests/Engine','Tests/Rules','Tests/Documentation'
$config.Run.Exit = $true
Invoke-Pester -Configuration $config
