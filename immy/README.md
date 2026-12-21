# PSScriptAnalyzer for ImmyBot

The public fork's 1.21 line starts at the upstream main commit in BASE, 26 commits
after 1.21.0. The tag predates the .NET 6 build. Revision 1 was used locally.

## Build and test

Use the SDK from global.json, platyPS 0.14.2 and Pester 5.7.1. Start with a clean
checkout. From the repository root run the following commands in bash.

```bash
pwsh -NoProfile -File build.ps1 -Configuration Release -PSVersion 7
version=1.21.0.$(cat immy/REVISION)-local.$(git rev-parse --short HEAD)
dotnet pack immy/packaging/*/*.csproj -c Release -p:PackageVersion="$version" -o ../packages
pwsh -NoProfile -File immy/probe.ps1 "../packages/PSScriptAnalyzer.$version.nupkg"
# Use PowerShell 7.2.24 for the suite. Later versions add ProgressAction to cmdlet help.
pwsh -NoProfile -File immy/test.ps1
```

Run tests last. The test script copies host dependencies into the build output
for child processes. Clean that output before packing again. The probe loads
those dependencies separately. Compare two archives with
`immy/compare-packages.sh old.nupkg new.nupkg`.

## Patches and releases

Merge PRs into immy/1.21 with merge commits. Keep one commit per patch.
Use the exact commit subject in PATCHES.md. Commit that table and allowed-paths.txt
separately. Limit merge edits to conflict resolution. Adopt a new upstream version
by merging its numeric tag, updating BASE and resetting REVISION to 1.
Otherwise raise REVISION in a revision-only PR. Never reuse a published version.

| Build | Version |
|---|---|
| Local | 1.21.0.2-local.COMMIT |
| CI | 1.21.0.2-ci.COMMIT |
| Release | 1.21.0.2 |

Before releasing, restrict the immy-editor-feed environment to immy/v* tags
and require reviewer approval. Allow self-approval. Protect line branches
from deletion and force pushes and release tags from deletion and updates.
After checks pass, push a lightweight tag such as immy/v1.21.0.2 at the reviewed
line commit. Only tag builds may publish. Review the artifact before approving.
The job checks the downloaded feed bytes and attaches the package to the GitHub
release. Retry with the same artifact. If the feed bytes differ, retire the version.
