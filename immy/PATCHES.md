# Analyzer patches

| Commit subject | Purpose | Kind | Upstream PR |
|---|---|---|---|
| Time out each rule and wait for results without blocking (JoinableTaskContext) | Limit each rule to ten seconds | behaviour change | — |
| Make CommandInfoCache and CommandLookupKey public | Allow runtime hooks | seam | — |
| Analyze in a runspace without a FileSystem provider | Support restricted runspaces | fix | — |
| Use Newtonsoft.Json 13.0.3 | Update the JSON dependency | build/security | — |
| Build only net6, with reference assemblies | Target the hosted runtime | build | — |
| Look commands up in a caller-owned runspace pool (-CommandLookupPool) | Resolve commands in the host session | seam | — |
| Discover built-in rules only in the analyzer's own assemblies | Avoid loading unrelated DLLs | fix | — |
