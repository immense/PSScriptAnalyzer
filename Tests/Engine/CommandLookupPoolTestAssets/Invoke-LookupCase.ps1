# Copyright (c) Microsoft Corporation. All rights reserved.
# Licensed under the MIT License.

# Runs one -CommandLookupPool case and writes its result as JSON. Each case runs in its own process,
# because the command cache that callers without a pool share is a process-wide singleton.
param(
    [Parameter(Mandatory)]
    [ValidateSet('Casing', 'ExplicitPool', 'CallerWithoutPool', 'StockThenExplicitThenStock', 'Formatter', 'SameThread', 'NestedCallWithoutPool')]
    [string] $Case,

    [Parameter(Mandatory)]
    [string] $ModulePath,

    # Assembly paths separated by '|' (pwsh -File passes one string per parameter).
    [string] $PreloadAssembly = ''
)

$ErrorActionPreference = 'Stop'
foreach ($assembly in $PreloadAssembly.Split('|', [StringSplitOptions]::RemoveEmptyEntries)) {
    Add-Type -Path $assembly
}

# A function only the caller's session state has: the pool's state answers for it, a default state does not.
$probeFunction = [System.Management.Automation.Runspaces.SessionStateFunctionEntry]::new('Get-PssaLookupProbe', 'param($Name) $Name')

function New-SessionState {
    param([switch] $WithProbe, [switch] $WithAnalyzer)
    $state = [System.Management.Automation.Runspaces.InitialSessionState]::CreateDefault()
    if ($WithProbe) { $state.Commands.Add($probeFunction) }
    if ($WithAnalyzer) { $state.ImportPSModule($ModulePath) }
    $state
}

function New-Pool {
    param($State, [int] $MaxRunspaces = 1)
    $pool = [runspacefactory]::CreateRunspacePool($State)
    $null = $pool.SetMaxRunspaces($MaxRunspaces)
    $pool.ThreadOptions = [System.Management.Automation.Runspaces.PSThreadOptions]::ReuseThread
    $pool.Open()
    $pool
}

function Invoke-InPool {
    param($Pool, [string] $Script, [hashtable] $Arguments = @{})
    $ps = [powershell]::Create()
    try {
        $ps.RunspacePool = $Pool
        $null = $ps.AddScript($Script)
        foreach ($name in $Arguments.Keys) { $null = $ps.AddParameter($name, $Arguments[$name]) }
        $output = $ps.Invoke()
        if ($ps.Streams.Error.Count -gt 0) { throw "Errors in pool: $($ps.Streams.Error -join '; ')" }
        , $output
    }
    finally {
        $ps.Dispose()
    }
}

# ChildItem is the control: Get-ChildItem resolves in every state, so its record shows the rule ran.
$analyzeScript = {
    param($LookupPool)
    $arguments = @{ ScriptDefinition = 'PssaLookupProbe; ChildItem'; IncludeRule = 'PSAvoidUsingCmdletAliases' }
    if ($LookupPool) { $arguments.CommandLookupPool = $LookupPool }
    Invoke-ScriptAnalyzer @arguments
}.ToString()

# True when the analyzer resolved Get-PssaLookupProbe: the rule then reports the missing Get- prefix.
function Test-ProbeRecords {
    param($Records)
    if (-not ($Records | Where-Object { $_.Message -like "*'Get-ChildItem'*" })) {
        throw "The control record is missing, so the rule did not run: $($Records | Out-String)"
    }
    [bool] ($Records | Where-Object { $_.RuleName -eq 'PSAvoidUsingCmdletAliases' -and $_.Message -like "*'Get-PssaLookupProbe'*" })
}

function Test-ProbeResolved {
    param($Pool, $LookupPool)
    Test-ProbeRecords (Invoke-InPool -Pool $Pool -Script $analyzeScript -Arguments @{ LookupPool = $LookupPool })
}

function Get-PipelineThreadId {
    param($Pool)
    (Invoke-InPool -Pool $Pool -Script '[System.Threading.Thread]::CurrentThread.ManagedThreadId')[0]
}

# The caller's analysis runspaces carry the probe too, as an editor's (or a metascript's) runspaces do.
$callerPool = New-Pool -State (New-SessionState -WithProbe -WithAnalyzer)
$lookupPool = New-Pool -State (New-SessionState -WithProbe) -MaxRunspaces 10

$result = switch ($Case) {
    'ExplicitPool' {
        @{ Resolved = Test-ProbeResolved -Pool $callerPool -LookupPool $lookupPool }
    }
    'CallerWithoutPool' {
        @{ Resolved = Test-ProbeResolved -Pool $callerPool -LookupPool $null }
    }
    'StockThenExplicitThenStock' {
        $editorPool = New-Pool -State (New-SessionState -WithProbe -WithAnalyzer)
        @{
            StockBefore = Test-ProbeResolved -Pool $callerPool -LookupPool $null
            Explicit = Test-ProbeResolved -Pool $editorPool -LookupPool $lookupPool
            StockAfter = Test-ProbeResolved -Pool $callerPool -LookupPool $null
        }
    }
    'Casing' {
        Import-Module $ModulePath
        $analysis = @{
            ScriptDefinition = 'get-pssalookupprobe'
            IncludeRule = 'PSUseCorrectCasing'
            Settings = @{ Rules = @{ PSUseCorrectCasing = @{ Enable = $true } } }
        }
        $stock = @(Invoke-ScriptAnalyzer @analysis)
        $diagnostics = @(Invoke-ScriptAnalyzer @analysis -CommandLookupPool $lookupPool)
        @{
            StockCount = $stock.Count
            Count = $diagnostics.Count
            Correction = $diagnostics[0].SuggestedCorrections[0].Text
        }
    }
    'Formatter' {
        $settings = @{ IncludeRules = @('PSUseCorrectCasing'); Rules = @{ PSUseCorrectCasing = @{ Enable = $true } } }
        $formatScript = { param($LookupPool, $Settings) Invoke-Formatter -ScriptDefinition 'get-pssalookupprobe' -Settings $Settings -CommandLookupPool $LookupPool }.ToString()
        $null = Test-ProbeResolved -Pool $callerPool -LookupPool $lookupPool
        $formatted = (Invoke-InPool -Pool $callerPool -Script $formatScript -Arguments @{ LookupPool = $lookupPool; Settings = $settings })[0]
        @{ Formatted = $formatted; State = $lookupPool.RunspacePoolStateInfo.State.ToString() }
    }
    'NestedCallWithoutPool' {
        # The inner call runs on the same thread while the outer call, which has a pool, writes its output.
        $nestedScript = {
            param($LookupPool)
            $nested = $null
            Invoke-ScriptAnalyzer -ScriptDefinition 'PssaLookupProbe; ChildItem' -IncludeRule PSAvoidUsingCmdletAliases -CommandLookupPool $LookupPool |
                ForEach-Object {
                    if ($null -eq $nested) {
                        $nested = @(Invoke-ScriptAnalyzer -ScriptDefinition 'PssaLookupProbe; ChildItem' -IncludeRule PSAvoidUsingCmdletAliases)
                    }
                }
            $nested
        }.ToString()
        @{ NestedResolved = Test-ProbeRecords (Invoke-InPool -Pool $callerPool -Script $nestedScript -Arguments @{ LookupPool = $lookupPool }) }
    }
    'SameThread' {
        $threadBefore = Get-PipelineThreadId -Pool $callerPool
        $explicit = Test-ProbeResolved -Pool $callerPool -LookupPool $lookupPool
        $stockAfter = Test-ProbeResolved -Pool $callerPool -LookupPool $null
        @{
            Explicit = $explicit
            StockAfter = $stockAfter
            SameThread = $threadBefore -eq (Get-PipelineThreadId -Pool $callerPool)
        }
    }
}

$result | ConvertTo-Json -Compress
