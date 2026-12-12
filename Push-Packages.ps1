$ErrorActionPreference = 'Stop'
if ($env:VERSION) {
    if (!$env:PLAN) { throw 'Missing reconciliation output.' }
    $packages = ConvertFrom-Json -InputObject $env:PLAN -NoEnumerate
    if ($packages -isnot [array]) { throw 'Invalid reconciliation output.' }
    foreach ($package in $packages) {
        if ((Get-FileHash -LiteralPath $package.Path -Algorithm SHA256).Hash -cne $package.Sha256) {
            throw "Package changed after validation: $($package.Id)"
        }
    }
    $paths = @($packages | ForEach-Object { $_.Path })
} else {
    $paths = @(Get-ChildItem -LiteralPath $env:DIRECTORY_PATH -File -Filter '*.nupkg' | ForEach-Object FullName)
    if (!$paths.Count) { throw 'No packages to publish.' }
}
if ($paths.Count -and $env:USER_NAME -and !$env:KEY) { throw 'NuGet token exchange returned no key.' }
$options = @('--source', $env:FEED, '--skip-duplicate')
if ($env:VERSION) { $options += '--no-symbols' }
if ($env:KEY) { $options += @('--api-key', $env:KEY) }
foreach ($path in $paths) {
    Write-Host "Publishing $([IO.Path]::GetFileName($path))"
    if ($env:VERBOSITY -eq 'quiet') {
        dotnet nuget push $path @options | Out-Null
    } else {
        dotnet nuget push $path @options
    }
    if ($LASTEXITCODE) { throw "Push failed for $path. Reconcile from the original artifact." }
}
