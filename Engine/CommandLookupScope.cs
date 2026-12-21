// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License.

using System;
using System.Management.Automation.Runspaces;
using System.Runtime.CompilerServices;
using System.Threading;

namespace Microsoft.Windows.PowerShell.ScriptAnalyzer
{
    /// <summary>
    /// Makes command lookups of one cmdlet call use a caller-owned runspace pool. The cache flows
    /// through an <see cref="AsyncLocal{T}"/>, so rule tasks started on worker threads see it.
    /// Dispose restores the previous value, so nothing leaks to a later call on the same thread.
    /// Script rules can keep using the pool after their 10-second timeout and after the call returns.
    /// Keep the pool open until they finish and allow spare runspaces for concurrent calls.
    /// </summary>
    internal sealed class CommandLookupScope : IDisposable
    {
        private static readonly AsyncLocal<CommandInfoCache> s_current = new AsyncLocal<CommandInfoCache>();

        // One cache per pool, so a caller's lookups are memoised across its calls. The entry lives
        // as long as the caller keeps the pool.
        private static readonly ConditionalWeakTable<RunspacePool, CommandInfoCache> s_caches =
            new ConditionalWeakTable<RunspacePool, CommandInfoCache>();

        private readonly CommandInfoCache _previous;

        private CommandLookupScope(CommandInfoCache cache)
        {
            _previous = s_current.Value;
            s_current.Value = cache;
        }

        /// <summary>The cache of the innermost active scope, or null outside any scope.</summary>
        internal static CommandInfoCache Current => s_current.Value;

        /// <summary>
        /// Without a <paramref name="pool"/>, the scope still clears the current cache, so a call with no pool gets
        /// stock lookups even when it runs inside another call's scope (a nested pipeline on the same thread).
        /// </summary>
        internal static CommandLookupScope Enter(RunspacePool pool)
        {
            if (pool == null)
            {
                return new CommandLookupScope(null);
            }

            var state = pool.RunspacePoolStateInfo.State;
            if (state != RunspacePoolState.Opened)
            {
                throw new InvalidOperationException($"CommandLookupPool must be Opened. Current state: {state}.");
            }

            return new CommandLookupScope(s_caches.GetValue(pool, callerPool => new CommandInfoCache(callerPool)));
        }

        public void Dispose() => s_current.Value = _previous;
    }
}
