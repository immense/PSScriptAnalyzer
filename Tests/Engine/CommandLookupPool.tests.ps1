# Copyright (c) Microsoft Corporation. All rights reserved.
# Licensed under the MIT License.

Describe 'Caller-owned command lookup pool' {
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
