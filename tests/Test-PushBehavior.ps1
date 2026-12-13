#requires -Version 7.3
<#
.SYNOPSIS
Verifies the input check and the logging of every verbosity level against local folder feeds.

.DESCRIPTION
Runs the Check inputs step of action.yml as written and push.ps1 directly, so rejection messages, resolved inputs,
the output of each verbosity level, failure output and API key redaction are asserted rather than only the outcome.
Every feed and file is created below a new temporary directory that is removed afterwards.
#>
param([Parameter(Mandatory)][string] $PackageDirectory)
$ErrorActionPreference = 'Stop'

$action = Split-Path -Parent $PSScriptRoot
$pushScript = Join-Path $action 'push.ps1'
$PackageDirectory = (Resolve-Path -LiteralPath $PackageDirectory).Path
$package = Get-ChildItem -LiteralPath $PackageDirectory -Filter '*.nupkg' -File | Select-Object -First 1
if (-not $package) { throw "No package was found in '$PackageDirectory'." }
$root = Join-Path ([IO.Path]::GetTempPath()) "nuget-push-behavior-$([guid]::NewGuid().ToString('N'))"
New-Item -ItemType Directory -Path $root | Out-Null
$failures = [Collections.Generic.List[string]]::new()
$secret = "fixture-secret-$([guid]::NewGuid().ToString('N'))"

function Assert-That([bool] $Condition, [string] $Message, [string] $Log = '') {
    if ($Condition) { Write-Host "  ok   $Message" }
    else { Write-Host "  FAIL $Message"; if ($Log) { Write-Host $Log }; $failures.Add($Message) }
}
function New-Feed([string] $Name) {
    (New-Item -ItemType Directory -Path (Join-Path $root "feed-$Name-$([guid]::NewGuid().ToString('N'))")).FullName
}
function Test-Pushed([string] $Feed) { [bool](Get-ChildItem -LiteralPath $Feed -Recurse -Filter '*.nupkg' -File) }

try {
    # The Check inputs run block, taken from action.yml as written.
    $yaml = Get-Content -LiteralPath (Join-Path $action 'action.yml')
    $start = [Array]::FindIndex($yaml, [Predicate[string]] { $args[0] -eq '      name: Check inputs' })
    $runLine = [Array]::FindIndex($yaml, $start, [Predicate[string]] { $args[0] -eq '      run: |' })
    $end = [Array]::FindIndex($yaml, $runLine + 1, [Predicate[string]] { $args[0] -match '^\s{4}- ' })
    if ($start -lt 0 -or $runLine -lt 0 -or $end -lt 0) { throw 'The Check inputs step was not found in action.yml.' }
    $checkScript = Join-Path $root 'check-inputs.ps1'
    $yaml[($runLine + 1)..($end - 1)] | ForEach-Object { if ($_.Length -ge 8) { $_.Substring(8) } else { '' } } | Set-Content -LiteralPath $checkScript

    function Invoke-Check([hashtable] $Inputs) {
        $output = Join-Path $root "output-$([guid]::NewGuid().ToString('N')).txt"
        New-Item -ItemType File -Path $output | Out-Null
        $environment = @{
            VERBOSITY = 'quiet'; PACKAGE_DIRECTORY = $PackageDirectory; EXPECTED_COMMIT_SHA = ''; EXPECTED_PACKAGE_IDS = ''
            SOURCE = 'https://api.nuget.org/v3/index.json'; HAS_API_KEY = 'false'; TRUSTED_PUBLISHING_USER = ''
            VALIDATE_RELEASE = 'false'; RELEASE_VERSION = ''; GITHUB_OUTPUT = $output
        }
        foreach ($key in $Inputs.Keys) { $environment[$key] = $Inputs[$key] }
        $environment['EXPECTED'] = $environment.EXPECTED_COMMIT_SHA + $environment.EXPECTED_PACKAGE_IDS
        $saved = @{}
        foreach ($key in $environment.Keys) {
            $saved[$key] = [Environment]::GetEnvironmentVariable($key)
            [Environment]::SetEnvironmentVariable($key, $environment[$key])
        }
        try {
            $log = & pwsh -NoProfile -Command "& { `$ErrorActionPreference = 'Stop'; & '$checkScript' }" 2>&1 | ForEach-Object { "$_" }
            # Error output is colored and wraps at the console width, with a '| ' gutter on continuation lines,
            # so messages are matched on one plain line.
            $flat = ((($log -join ' ') -replace '\x1b\[[0-9;]*[A-Za-z]', '') -replace '\s+\|\s+', ' ') -replace '\s+', ' '
            [pscustomobject]@{ Exit = $LASTEXITCODE; Log = ($log -join "`n"); Flat = $flat; Output = (Get-Content -LiteralPath $output -Raw) }
        }
        finally {
            foreach ($key in $saved.Keys) { [Environment]::SetEnvironmentVariable($key, $saved[$key]) }
        }
    }

    Write-Host 'Input check'
    foreach ($pair in @(('', 'quiet'), ('q', 'quiet'), ('QUIET', 'quiet'), ('m', 'minimal'), ('Normal', 'normal'), ('d', 'detailed'), ('diag', 'diagnostic'), ('diagnostic', 'diagnostic'))) {
        $result = Invoke-Check @{ VERBOSITY = $pair[0] }
        Assert-That ($result.Exit -eq 0 -and $result.Output -match "verbosity=$($pair[1])") "verbosity '$($pair[0])' resolves to $($pair[1])" $result.Log
    }
    $result = Invoke-Check @{}
    Assert-That ($result.Exit -eq 0 -and $result.Output -match 'authentication=nuget-configuration') 'no credential input is accepted, as in v2' $result.Log
    $result = Invoke-Check @{ HAS_API_KEY = 'true' }
    Assert-That ($result.Output -match 'authentication=api-key') 'an API key is reported as api-key' $result.Log
    $result = Invoke-Check @{ TRUSTED_PUBLISHING_USER = 'codebelt' }
    Assert-That ($result.Output -match 'authentication=trusted-publishing') 'a Trusted Publishing user is reported as trusted-publishing' $result.Log
    $result = Invoke-Check @{ VALIDATE_RELEASE = 'true'; RELEASE_VERSION = '9.9.9'; HAS_API_KEY = 'true' }
    Assert-That ($result.Exit -eq 0) 'validation with an API key is accepted' $result.Log
    $result = Invoke-Check @{ VERBOSITY = 'detailed'; EXPECTED_PACKAGE_IDS = "A, B`nC"; VALIDATE_RELEASE = 'true'; RELEASE_VERSION = '9.9.9'; HAS_API_KEY = 'true' }
    Assert-That ($result.Log -match '::group::NuGet push inputs' -and $result.Log -match "Expected package IDs: 'A, B, C'") 'detailed logs the resolved inputs' $result.Log
    $result = Invoke-Check @{ VERBOSITY = 'normal'; HAS_API_KEY = 'true' }
    Assert-That ($result.Log -notmatch '::group::') 'normal does not log the resolved inputs' $result.Log

    $rejections = @(
        @{ Name = 'an unknown verbosity'; Inputs = @{ VERBOSITY = 'loud' }; Message = 'verbosity-level must be q\[uiet\]' }
        @{ Name = 'both credentials'; Inputs = @{ HAS_API_KEY = 'true'; TRUSTED_PUBLISHING_USER = 'codebelt' }; Message = 'Provide either api-key or trusted-publishing-user, not both' }
        @{ Name = 'Trusted Publishing to another source'; Inputs = @{ TRUSTED_PUBLISHING_USER = 'codebelt'; SOURCE = 'https://localhost:1/v3/index.json' }; Message = 'Trusted Publishing issues nuget.org API keys' }
        @{ Name = 'an invalid validate-release value'; Inputs = @{ HAS_API_KEY = 'true'; VALIDATE_RELEASE = 'yes' }; Message = "validate-release must be 'true' or 'false'" }
        @{ Name = 'release expectations without validation'; Inputs = @{ HAS_API_KEY = 'true'; EXPECTED_COMMIT_SHA = 'a' * 40 }; Message = 'apply only when validate-release is true' }
        @{ Name = 'validation without a version'; Inputs = @{ HAS_API_KEY = 'true'; VALIDATE_RELEASE = 'true' }; Message = 'version is required when validate-release is true' }
        @{ Name = 'validation without a credential input'; Inputs = @{ VALIDATE_RELEASE = 'true'; RELEASE_VERSION = '9.9.9' }; Message = 'validate-release requires api-key or trusted-publishing-user' }
        @{ Name = 'validation for another source'; Inputs = @{ HAS_API_KEY = 'true'; VALIDATE_RELEASE = 'true'; RELEASE_VERSION = '9.9.9'; SOURCE = 'https://localhost:1/v3/index.json' }; Message = 'Release validation checks nuget.org' }
    )
    foreach ($case in $rejections) {
        $result = Invoke-Check $case.Inputs
        Assert-That ($result.Exit -ne 0 -and $result.Flat -match $case.Message) "$($case.Name) is rejected with its own message" $result.Log
    }

    function Invoke-Push([string] $Verbosity, [string] $Source, [string] $Authentication = 'api-key', [string] $Key = $secret) {
        $env:NUGET_PUSH_API_KEY = $Key
        try {
            $log = & pwsh -NoProfile -File $pushScript -PackageDirectory $PackageDirectory -Source $Source -Verbosity $Verbosity -Authentication $Authentication 2>&1 | ForEach-Object { "$_" }
            [pscustomobject]@{ Exit = $LASTEXITCODE; Log = ($log -join "`n"); Lines = @($log | Where-Object { $_.Trim() }) }
        }
        finally { Remove-Item Env:NUGET_PUSH_API_KEY -ErrorAction SilentlyContinue }
    }

    Write-Host 'Push'
    foreach ($verbosity in 'quiet', 'minimal', 'normal', 'detailed', 'diagnostic') {
        $feed = New-Feed $verbosity
        $result = Invoke-Push $verbosity $feed
        Assert-That ($result.Exit -eq 0 -and (Test-Pushed $feed)) "$verbosity pushes the package" $result.Log
        Assert-That (-not $result.Log.Contains($secret)) "$verbosity never logs the API key"
        switch ($verbosity) {
            'quiet' { Assert-That ($result.Lines.Count -eq 0) 'quiet logs nothing on success' $result.Log }
            'minimal' {
                $other = @($result.Lines | Where-Object { $_ -notmatch '^\s*warn\s*:' -and $_ -notmatch '^Push completed for 1 package' })
                Assert-That ($result.Log -match 'Push completed for 1 package\(s\)' -and $other.Count -eq 0) 'minimal logs warnings and the summary only' $result.Log
            }
            'normal' {
                Assert-That ($result.Log -match 'Your package was pushed' -and $result.Log -match 'Authenticating with the provided API key' -and $result.Log -notmatch '::group::') 'normal logs authentication, native output and the summary' $result.Log
            }
            'detailed' {
                Assert-That ($result.Log -match '::group::NuGet push context' -and $result.Log -match '\.nupkg \([\d,.]+ bytes\), with .+\.snupkg' -and $result.Log -match 'Push completed in' -and $result.Log -notmatch 'dotnet --info') 'detailed logs context, sizes and timing' $result.Log
            }
            'diagnostic' {
                Assert-That ($result.Log -match '::group::dotnet --info' -and $result.Log -match 'Command: dotnet nuget push .* --api-key \*\*\*') 'diagnostic logs the .NET environment and the redacted command' $result.Log
            }
        }
    }
    $feed = New-Feed 'configuration'
    $result = Invoke-Push 'normal' $feed 'nuget-configuration' ''
    Assert-That ($result.Exit -eq 0 -and (Test-Pushed $feed) -and $result.Log -match 'No credential input') 'no credential input pushes and says where the key comes from' $result.Log
    $result = Invoke-Push 'normal' (New-Feed 'trusted') 'trusted-publishing'
    Assert-That ($result.Log -match 'short-lived NuGet Trusted Publishing key') 'Trusted Publishing names its method' $result.Log

    Write-Host 'Failure'
    foreach ($verbosity in 'quiet', 'minimal') {
        $result = Invoke-Push $verbosity 'https://localhost:1/v3/index.json'
        Assert-That ($result.Exit -ne 0 -and $result.Log -match 'localhost:1' -and $result.Log -match '::error::dotnet nuget push failed') "$verbosity replays the push output when the push fails" $result.Log
        Assert-That (-not $result.Log.Contains($secret)) "$verbosity never logs the API key on failure"
    }
    $result = Invoke-Push 'diagnostic' 'https://localhost:1/v3/index.json'
    Assert-That ($result.Exit -ne 0 -and $result.Log -match '\s+at [\w.]+') 'diagnostic shows NuGet stack traces' $result.Log
    Assert-That (-not $result.Log.Contains($secret)) 'diagnostic never logs the API key on failure'
}
finally {
    Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue
}

if ($failures.Count) { throw "$($failures.Count) nuget-push behavior check(s) failed: $($failures -join '; ')" }
Write-Host 'All nuget-push behavior checks passed.'
# Failures throw above; the last expected native failure must not become this script's exit code.
exit 0
