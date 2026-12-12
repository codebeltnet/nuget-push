$ErrorActionPreference = 'Stop'
# Shadow the CLI so no request can leave the test process.
function dotnet {
    $global:calls += ,$args
    $global:LASTEXITCODE = $global:code
}
$global:calls = @()
$global:code = 0
$env:VERSION = '1.0.0'
$env:FEED = 'https://fixture.invalid'
$env:KEY = 'fake'
$env:USER_NAME = ''
$env:PLAN = '[]'
& "$PSScriptRoot/Push-Packages.ps1"
if ($calls.Count) { throw 'Unexpected publication' }
$path = "$PSScriptRoot/action.yml"
$item = @{ Path = $path; Sha256 = (Get-FileHash $path).Hash }
$env:PLAN = ConvertTo-Json -InputObject @($item, @{Path=$path; Sha256='bad'})
try { & "$PSScriptRoot/Push-Packages.ps1"; throw 'Accepted modified artifact' }
catch { if ($_.Exception.Message -notlike 'Package changed*') { throw } }
if ($calls.Count) { throw 'Pushed before all digests were checked' }
$env:PLAN = ConvertTo-Json -InputObject @($item)
& "$PSScriptRoot/Push-Packages.ps1"
if ($calls.Count -ne 1 -or $calls[0][2] -ne $path -or '--skip-duplicate' -notin $calls[0]) { throw 'Incorrect selection' }
$global:code = 1
try { & "$PSScriptRoot/Push-Packages.ps1"; throw 'Ignored failure' }
catch { if ($_.Exception.Message -notlike 'Push failed*') { throw } }
Write-Host 'Publication selection and failure checks passed.'
function Invoke-RestMethod { @{ resources = @(@{'@type'='SymbolPackagePublish/4.9.0'; '@id'='https://www.nuget.org/api/v2/symbolpackage'}) } }
function Invoke-WebRequest { @{ StatusCode = $global:statuses.Dequeue() } }
function Start-Sleep {}
$env:SYMBOLS = ConvertTo-Json -InputObject @(@{Id='Fixture'; Version='1.0.0'; Path=$path; Sha512=(Get-FileHash $path -Algorithm SHA512).Hash})
$env:GITHUB_STEP_SUMMARY = [IO.Path]::GetTempFileName()
try {
    $global:statuses = [Collections.Queue]::new(@(409,503,201))
    & "$PSScriptRoot/Submit-Symbols.ps1"
    if ($statuses.Count -or $calls.Count -ne 2) { throw 'Incorrect independent symbol retry' }
    foreach ($sequence in @(@(409,409,409,409,409,409),@(401,201))) {
        $global:statuses = [Collections.Queue]::new($sequence)
        try { & "$PSScriptRoot/Submit-Symbols.ps1"; throw 'Unconfirmed symbols accepted' }
        catch { if ($_.Exception.Message -notlike 'Symbols unconfirmed*') { throw } }
    }
    Write-Host 'Symbol submission checks passed.'
} finally { Remove-Item -LiteralPath $env:GITHUB_STEP_SUMMARY }
