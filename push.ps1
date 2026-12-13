#requires -Version 7.0
<#
.SYNOPSIS
Pushes the packages of a directory with dotnet nuget push and logs at the action's own verbosity level.

.DESCRIPTION
dotnet nuget push has no verbosity switch, so the levels follow the .NET CLI convention and are implemented here:
quiet logs nothing unless the push fails, minimal adds warnings and a summary, normal adds the native push output,
detailed adds the push context and timing, and diagnostic adds the .NET environment, the redacted command and
NuGet stack traces. The API key is read from NUGET_PUSH_API_KEY and is never written to the log.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string] $PackageDirectory,
    [Parameter(Mandatory)][string] $Source,
    [Parameter(Mandatory)][ValidateSet('quiet', 'minimal', 'normal', 'detailed', 'diagnostic')][string] $Verbosity,
    [Parameter(Mandatory)][ValidateSet('api-key', 'trusted-publishing', 'nuget-configuration')][string] $Authentication,
    [string] $TrustedPublishingUser = ''
)
$ErrorActionPreference = 'Stop'

$level = @{ quiet = 0; minimal = 1; normal = 2; detailed = 3; diagnostic = 4 }[$Verbosity]
$apiKey = $env:NUGET_PUSH_API_KEY
$packages = @(Get-ChildItem -LiteralPath $PackageDirectory -Filter '*.nupkg' -File -ErrorAction SilentlyContinue | Sort-Object Name)
$symbols = @($packages | ForEach-Object { Get-Item -LiteralPath ([IO.Path]::ChangeExtension($_.FullName, '.snupkg')) -ErrorAction SilentlyContinue })

$arguments = @('nuget', 'push', (Join-Path $PackageDirectory '*.nupkg'), '--source', $Source, '--skip-duplicate')
if ($level -eq 1) {
    # Minimal recognizes warnings by NuGet's English log prefix.
    $arguments += '--force-english-output'
}
$command = "dotnet $($arguments -join ' ')$(if ($apiKey) { ' --api-key ***' })"
if ($apiKey) {
    $arguments += '--api-key', $apiKey
}

if ($level -ge 2) {
    Write-Host $(switch ($Authentication) {
        'api-key' { 'Authenticating with the provided API key.' }
        'trusted-publishing' { "Authenticating with a short-lived NuGet Trusted Publishing key for nuget.org user '$TrustedPublishingUser'." }
        'nuget-configuration' { 'No credential input: dotnet nuget push reads the API key from NUGET_API_KEY or NuGet configuration, as v2 did.' }
    })
}
if ($level -ge 3) {
    Write-Host '::group::NuGet push context'
    Write-Host "Source: $Source"
    Write-Host "Package directory: $PackageDirectory"
    Write-Host ".NET SDK: $(dotnet --version)"
    foreach ($package in $packages) {
        $symbol = $symbols | Where-Object { $_.BaseName -eq $package.BaseName }
        Write-Host ('  {0} ({1:N0} bytes){2}' -f $package.Name, $package.Length, $(if ($symbol) { ', with {0} ({1:N0} bytes)' -f $symbol.Name, $symbol.Length }))
    }
    if ($level -ge 4) {
        Write-Host "Command: $command"
    }
    Write-Host '::endgroup::'
}
if ($level -ge 4) {
    Write-Host '::group::dotnet --info'
    dotnet --info | Write-Host
    Write-Host '::endgroup::'
    # NuGet writes full exception stack traces when this is set.
    $env:NUGET_SHOW_STACK = 'true'
}

$stopwatch = [Diagnostics.Stopwatch]::StartNew()
if ($level -ge 2) {
    & dotnet @arguments
    $exitCode = $LASTEXITCODE
}
else {
    $output = @(& dotnet @arguments 2>&1 | ForEach-Object { "$_" })
    $exitCode = $LASTEXITCODE
    if ($exitCode -ne 0) {
        $output | Write-Host
    }
    elseif ($level -eq 1) {
        $output | Where-Object { $_ -match '^\s*warn\s*:' } | Write-Host
    }
}
$stopwatch.Stop()

if ($exitCode -ne 0) {
    Write-Host "::error::dotnet nuget push failed with exit code $exitCode."
    exit $exitCode
}
if ($level -ge 1) {
    Write-Host ("Push completed for {0} package(s), with {1} symbol package(s) beside them, from '{2}' to '{3}'; versions that already existed were skipped." -f $packages.Count, $symbols.Count, $PackageDirectory, $Source)
}
if ($level -ge 3) {
    Write-Host ('Push completed in {0:N1} seconds.' -f $stopwatch.Elapsed.TotalSeconds)
}
exit 0
