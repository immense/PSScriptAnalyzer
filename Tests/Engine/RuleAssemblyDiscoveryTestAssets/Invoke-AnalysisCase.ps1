# Copyright (c) Microsoft Corporation. All rights reserved.
# Licensed under the MIT License.

# Imports the module from the given path, runs one analysis and one rule listing, and writes the results
# as JSON. It runs in its own process, so the assemblies it loads cannot change the caller's results.
param(
    [Parameter(Mandatory)]
    [string] $ModulePath,

    # An assembly in the module's folder whose dependency is missing.
    [Parameter(Mandatory)]
    [string] $NeighbourPath,

    # Assembly paths separated by '|' (pwsh -File passes one string per parameter).
    [string] $PreloadAssembly = ''
)

$ErrorActionPreference = 'Stop'
foreach ($assembly in $PreloadAssembly.Split('|', [StringSplitOptions]::RemoveEmptyEntries)) {
    Add-Type -Path $assembly
}
Import-Module $ModulePath

$result = [ordered]@{}

try {
    $diagnostics = Invoke-ScriptAnalyzer -ScriptDefinition 'gci' -IncludeRule 'PSAvoidUsingCmdletAliases'
    $result.RuleNames = @($diagnostics.RuleName)
}
catch {
    $result.AnalysisError = $_.Exception.ToString()
}

try {
    $result.RuleCount = @(Get-ScriptAnalyzerRule).Count
}
catch {
    $result.RuleListError = $_.Exception.ToString()
}

# Control: the neighbour cannot be loaded, so a passing analysis did not just meet a loadable assembly.
try {
    $null = [System.Reflection.Assembly]::LoadFrom($NeighbourPath).GetExportedTypes()
}
catch {
    $result.NeighbourError = $_.Exception.ToString()
}

$result | ConvertTo-Json -Compress
