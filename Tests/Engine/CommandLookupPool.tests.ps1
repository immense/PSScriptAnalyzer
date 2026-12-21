# Copyright (c) Microsoft Corporation. All rights reserved.
# Licensed under the MIT License.

BeforeAll {
    $caseScript = Join-Path $PSScriptRoot 'CommandLookupPoolTestAssets' 'Invoke-LookupCase.ps1'
    $modulePath = (Get-Module PSScriptAnalyzer).Path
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

    function Invoke-LookupCase([string] $Case) {
        $json = & $pwsh -NoProfile -NonInteractive -File $caseScript -Case $Case -ModulePath $modulePath -PreloadAssembly ($preload -join '|')
        if ($LASTEXITCODE -ne 0) { throw "Case $Case failed: $json" }
        $json | Select-Object -Last 1 | ConvertFrom-Json
    }
}

Describe 'CommandLookupPool' {
    It 'resolves a command that only the pool''s session state has, from a rule running on a worker thread' {
        (Invoke-LookupCase 'ExplicitPool').Resolved | Should -BeTrue
    }

    It 'keeps stock lookups for a caller that passes no pool, although the caller''s runspace has the command' {
        (Invoke-LookupCase 'CallerWithoutPool').Resolved | Should -BeFalse
    }

    It 'gives a pool its own cache after a caller without a pool built the shared cache, and leaves the shared cache stock' {
        $result = Invoke-LookupCase 'StockThenExplicitThenStock'
        $result.StockBefore | Should -BeFalse
        $result.Explicit | Should -BeTrue
        $result.StockAfter | Should -BeFalse
    }

    It 'suggests the exact casing of a function found only in the lookup pool' {
        $result = Invoke-LookupCase 'Casing'
        $result.StockCount | Should -Be 0
        $result.Count | Should -Be 1
        $result.Correction | Should -BeExactly 'Get-PssaLookupProbe'
    }

    It 'reuses the analyzer pool in Invoke-Formatter and leaves it open' {
        $result = Invoke-LookupCase 'Formatter'
        $result.State | Should -Be 'Opened'
        $result.Formatted | Should -BeExactly 'Get-PssaLookupProbe'
    }

    It 'keeps stock lookups for a call without a pool that runs inside a call with a pool' {
        (Invoke-LookupCase 'NestedCallWithoutPool').NestedResolved | Should -BeFalse
    }

    It 'restores stock lookups for the next call on the same pipeline thread' {
        $result = Invoke-LookupCase 'SameThread'
        $result.SameThread | Should -BeTrue
        $result.Explicit | Should -BeTrue
        $result.StockAfter | Should -BeFalse
    }
}

Describe 'CommandLookupPool validation' {
    It 'rejects a closed pool before analysis' {
        foreach ($assembly in $preload) { Add-Type -Path $assembly }
        $pool = [runspacefactory]::CreateRunspacePool()
        try {
            $pool.Open()
            $pool.Close()
            { Invoke-ScriptAnalyzer -ScriptDefinition '1' -CommandLookupPool $pool -ErrorAction Stop } |
                Should -Throw '*CommandLookupPool*Opened*Closed*'
        }
        finally {
            $pool.Dispose()
        }
    }
}
