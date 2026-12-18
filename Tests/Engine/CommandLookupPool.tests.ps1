# Copyright (c) Microsoft Corporation. All rights reserved.
# Licensed under the MIT License.

Describe 'Caller-owned command lookup pool' {
    It 'checks the casing of a function defined only in the caller pool' {
        $state = [System.Management.Automation.Runspaces.InitialSessionState]::CreateDefault2()
        $state.Commands.Add([System.Management.Automation.Runspaces.SessionStateFunctionEntry]::new(
            'Get-PssaPoolOnlyItem', 'return 1'))
        $pool = [runspacefactory]::CreateRunspacePool($state)
        try {
            $pool.Open()
            $analysis = @{
                ScriptDefinition = 'get-pssapoolonlyitem'
                IncludeRule = 'PSUseCorrectCasing'
                Settings = @{ Rules = @{ PSUseCorrectCasing = @{ Enable = $true } } }
            }
            @(Invoke-ScriptAnalyzer @analysis).Count | Should -Be 0
            $diagnostics = @(Invoke-ScriptAnalyzer @analysis -CommandLookupPool $pool)
            $diagnostics.Count | Should -Be 1
            $diagnostics[0].SuggestedCorrections[0].Text | Should -BeExactly 'Get-PssaPoolOnlyItem'
        }
        finally {
            $pool.Dispose()
        }
    }

    It 'supports both commands and leaves the pool open for subsequent calls' {
        $pool = [runspacefactory]::CreateRunspacePool(1, 2)
        try {
            $pool.Open()
            $diagnostics = Invoke-ScriptAnalyzer -ScriptDefinition 'gci' -IncludeRule PSAvoidUsingCmdletAliases -CommandLookupPool $pool
            $diagnostics.RuleName | Should -Be PSAvoidUsingCmdletAliases
            Invoke-Formatter -ScriptDefinition '1+2' -CommandLookupPool $pool | Should -Be '1 + 2'
            $pool.RunspacePoolStateInfo.State.ToString() | Should -Be Opened
            @(Invoke-ScriptAnalyzer -ScriptDefinition 'gci' -IncludeRule PSAvoidUsingCmdletAliases).Count | Should -Be 1
        }
        finally {
            $pool.Dispose()
        }
    }
}
