// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License.

using System;
using System.Management.Automation.Runspaces;
using System.Runtime.CompilerServices;
using System.Threading;

namespace Microsoft.Windows.PowerShell.ScriptAnalyzer
{
    internal static class CommandLookupScope
    {
        private static readonly ConditionalWeakTable<RunspacePool, CommandInfoCache> s_caches = new();
        // Helper is a singleton. Flow the selection to rule tasks without changing other sessions.
        internal static readonly AsyncLocal<RunspacePool> Current = new();

        internal static void WithPool(RunspacePool pool, Action body)
        {
            RunspacePool previous = Current.Value;
            try
            {
                Current.Value = pool;
                body();
            }
            finally
            {
                Current.Value = previous;
            }
        }

        internal static CommandInfoCache GetCache(RunspacePool pool) =>
            s_caches.GetValue(pool, key => new CommandInfoCache(key));
    }
}
