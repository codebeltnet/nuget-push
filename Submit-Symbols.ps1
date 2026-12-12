$ErrorActionPreference = 'Stop'
if (!$env:SYMBOLS) { throw 'Missing symbol inventory.' }
$symbols = ConvertFrom-Json -InputObject $env:SYMBOLS -NoEnumerate
if ($symbols -isnot [array]) { throw 'Invalid symbol inventory.' }
if (!$symbols.Count) { return }
if (!$env:KEY) { throw 'Symbol submission requires an explicit or exchanged key.' }
$index = Invoke-RestMethod -Uri 'https://api.nuget.org/v3/index.json' -TimeoutSec 30 -MaximumRetryCount 2
$endpoint = ($index.resources | Where-Object { $_.'@type' -eq 'SymbolPackagePublish/4.9.0' } | Select-Object -First 1).'@id'
if ($endpoint -cne 'https://www.nuget.org/api/v2/symbolpackage') { throw 'Unrecognized NuGet symbol endpoint.' }
foreach ($symbol in $symbols) {
    $file = Get-Item -LiteralPath $symbol.Path
    if ((Get-FileHash -LiteralPath $file.FullName -Algorithm SHA512).Hash -cne $symbol.Sha512) {
        throw "Symbol archive changed: $($symbol.Id)"
    }
    for ($attempt = 0; $attempt -lt 6; $attempt++) {
        try {
            $response = Invoke-WebRequest -Method Put -Uri $endpoint -Headers @{ 'X-NuGet-ApiKey' = $env:KEY } -Form @{ package = $file } -MaximumRedirection 0 -TimeoutSec 60 -SkipHttpErrorCheck
            $status = [int]$response.StatusCode
        } catch [System.Net.Http.HttpRequestException], [System.Threading.Tasks.TaskCanceledException], [System.TimeoutException] {
            $status = 0
        }
        if ($status -eq 201) {
            "Symbol submission accepted for $($symbol.Id) $($symbol.Version) (HTTP 201)" | Tee-Object -FilePath $env:GITHUB_STEP_SUMMARY -Append
            break
        }
        Write-Warning "Symbol submission $($symbol.Id) returned $status on attempt $($attempt + 1)."
        if ($attempt -eq 5 -or ($status -lt 500 -and $status -notin 0,404,408,409,429)) {
            throw "Symbols unconfirmed for $($symbol.Id) ($status). Primary packages verified. Retry this job with the original artifact."
        }
        Start-Sleep -Seconds (2 -shl $attempt)
    }
}
