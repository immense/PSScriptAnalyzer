#!/usr/bin/env bash
set -euo pipefail
tag=${GITHUB_REF_NAME:?}
[[ $GITHUB_REF == refs/tags/immy/v* && $tag =~ ^immy/v[0-9]+\.[0-9]+\.[0-9]+\.[1-9][0-9]*$ ]]
version=${tag#immy/v}
name=PSScriptAnalyzer.$version.nupkg
file=packages/$name
feed=https://nuget.pkg.github.com/immense/index.json
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
# Push from outside the checkout: its global.json pins an SDK this job does not install.
(cd "$work" && dotnet nuget push "$OLDPWD/$file" --source "$feed" --api-key "$FEED_TOKEN" --skip-duplicate)
base=$(curl -fsSL -u "immy:$FEED_TOKEN" "$feed" |
  jq -er 'first(.resources[] | select(."@type" | startswith("PackageBaseAddress/3.0.0")) | ."@id")')
curl -fsSL --retry 6 --retry-all-errors -u "immy:$FEED_TOKEN" -o "$work/feed" \
  "${base%/}/psscriptanalyzer/$version/psscriptanalyzer.$version.nupkg"
cmp "$file" "$work/feed" || { echo "Feed bytes differ. Retire $version." >&2; exit 1; }
gh release view "$tag" --repo "$GITHUB_REPOSITORY" >/dev/null ||
  gh release create "$tag" --repo "$GITHUB_REPOSITORY" --verify-tag --title "$tag" --notes "$(sha256sum "$file")"
if gh release view "$tag" --repo "$GITHUB_REPOSITORY" --json assets --jq '.assets[].name' | grep -Fxq "$name"; then
  gh release download "$tag" --repo "$GITHUB_REPOSITORY" --pattern "$name" --dir "$work"
  cmp "$file" "$work/$name"
else
  gh release upload "$tag" --repo "$GITHUB_REPOSITORY" "$file"
fi
