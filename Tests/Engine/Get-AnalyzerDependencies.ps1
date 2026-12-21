# Copyright (c) Microsoft Corporation. All rights reserved.
# Licensed under the MIT License.

# The analyzer needs these at run time, and its module layout does not ship them. Pass on the copies
# this process loaded, or else take them from the NuGet package folder that restored the build.
$dependencyNames = 'Microsoft.VisualStudio.Threading', 'Microsoft.VisualStudio.Validation'
foreach ($name in $dependencyNames) {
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
