# Copyright (c) Microsoft Corporation. All rights reserved.
# Licensed under the MIT License.

BeforeAll {
    $caseScript = Join-Path $PSScriptRoot 'RuleAssemblyDiscoveryTestAssets' 'Invoke-AnalysisCase.ps1'
    $pwsh = (Get-Process -Id $PID).Path

    # The analyzer needs these at run time, and its module layout does not ship them. Pass on the copies
    # this process loaded, or else take them from the NuGet package folder that restored the build.
    $dependencyNames = 'Microsoft.VisualStudio.Threading', 'Microsoft.VisualStudio.Validation'
    $preload = foreach ($name in $dependencyNames) {
        $loaded = [AppDomain]::CurrentDomain.GetAssemblies() | Where-Object { $_.GetName().Name -eq $name } | Select-Object -First 1
        if ($loaded) {
            $loaded.Location
            continue
        }
        $packageRoot = if ($env:NUGET_PACKAGES) { $env:NUGET_PACKAGES } else { Join-Path ([Environment]::GetFolderPath('UserProfile')) '.nuget' 'packages' }
        Get-ChildItem (Join-Path $packageRoot $name.ToLowerInvariant()) -Recurse -Filter "$name.dll" -ErrorAction Ignore |
            Where-Object { $_.Directory.Name -in 'net6.0', 'netstandard2.0' } |
            Sort-Object FullName -Descending |
            Select-Object -First 1 -ExpandProperty FullName
    }

    # A copy of the module whose binary folder also holds an assembly that derives from a type in an
    # assembly that is not there, as an application folder can when the analyzer is hosted in it.
    $module = Get-Module PSScriptAnalyzer
    $moduleCopy = Join-Path $TestDrive 'PSScriptAnalyzer'
    Copy-Item -LiteralPath $module.ModuleBase -Destination $moduleCopy -Recurse
    $binaryFolder = Split-Path (Get-ChildItem $moduleCopy -Recurse -Filter 'Microsoft.Windows.PowerShell.ScriptAnalyzer.dll' |
        Where-Object { $_.Directory.Name -eq "PSv$($PSVersionTable.PSVersion.Major)" } |
        Select-Object -First 1 -ExpandProperty FullName)
    $dependencyFolder = Join-Path $TestDrive 'MissingDependency'
    $null = New-Item -ItemType Directory -Path $dependencyFolder
    $dependencyPath = Join-Path $dependencyFolder 'PssaTestMissingDependency.dll'
    $neighbourPath = Join-Path $binaryFolder 'PssaTestNeighbour.dll'

    # Compiled in a child process, so this process loads neither assembly.
    & $pwsh -NoProfile -NonInteractive -Command {
        param($DependencyPath, $NeighbourPath)
        $ErrorActionPreference = 'Stop'
        Add-Type -TypeDefinition 'namespace PssaTestMissingDependency { public class Base { } }' -OutputAssembly $DependencyPath -OutputType Library
        Add-Type -TypeDefinition 'namespace PssaTestNeighbour { public class Neighbour : PssaTestMissingDependency.Base { } }' -ReferencedAssemblies $DependencyPath -OutputAssembly $NeighbourPath -OutputType Library
    } -args $dependencyPath, $neighbourPath
    if ($LASTEXITCODE -ne 0) { throw 'Could not compile the test assemblies.' }
    # Add-Type gives the assembly a generated name; read it without loading the file.
    $dependencyName = [System.Reflection.AssemblyName]::GetAssemblyName($dependencyPath).Name

    Add-Type -TypeDefinition 'public class UnrelatedDiscoveryFixture {}' -OutputAssembly (Join-Path $binaryFolder 'Unrelated.Host.dll')
    Set-Content (Join-Path $binaryFolder 'Invalid.Host.dll') 'Not a managed assembly'

    $json = & $pwsh -NoProfile -NonInteractive -File $caseScript -ModulePath (Join-Path $moduleCopy 'PSScriptAnalyzer.psd1') -NeighbourPath $neighbourPath -PreloadAssembly ($preload -join '|')
    if ($LASTEXITCODE -ne 0) { throw "The analysis case failed: $json" }
    $result = $json | Select-Object -Last 1 | ConvertFrom-Json
}

Describe 'Built-in rule discovery' {
    It 'cannot load the neighbour assembly (control)' {
        $result.NeighbourError | Should -Match 'FileNotFoundException'
        $result.NeighbourError | Should -Match ([regex]::Escape($dependencyName))
    }

    It 'analyses a script when the module folder also holds an assembly whose dependency is missing' {
        $result.AnalysisError | Should -BeNullOrEmpty
        $result.RuleNames | Should -Contain 'PSAvoidUsingCmdletAliases'
    }

    It 'leaves unrelated managed assemblies unloaded and formats with invalid DLLs present' {
        $result.UnrelatedLoaded | Should -BeFalse
        $result.Formatted | Should -BeExactly 'gci'
    }

    It 'honours custom rules with and without default rules' {
        $result.Custom | Should -Contain 'PSAvoidUsingCmdletAliases'
        $result.Custom | Should -Contain 'samplerule\Measure-RequiresRunAsAdministrator'
        $result.CustomOnly | Should -Be @('samplerule\Measure-RequiresRunAsAdministrator')
    }

    It 'lists the same rules as the module without that assembly' {
        $result.RuleListError | Should -BeNullOrEmpty
        $result.Rules | Should -Contain 'PSDSCUseIdenticalParametersForDSC'
        $result.Rules | Should -HaveCount 69
        $result.Rules | Should -Be @(Get-ScriptAnalyzerRule | Select-Object -ExpandProperty RuleName | Sort-Object)
    }
}
