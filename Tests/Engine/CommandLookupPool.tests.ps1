# Copyright (c) Microsoft Corporation. All rights reserved.
# Licensed under the MIT License.

BeforeAll {
    $caseScript = Join-Path $PSScriptRoot 'CommandLookupPoolTestAssets' 'Invoke-LookupCase.ps1'
    $modulePath = (Get-Module PSScriptAnalyzer).Path
    $pwsh = (Get-Process -Id $PID).Path

    $preload = . (Join-Path $PSScriptRoot 'Get-AnalyzerDependencies.ps1')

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
