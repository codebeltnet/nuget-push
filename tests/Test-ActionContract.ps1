$ErrorActionPreference = 'Stop'

$actionText = Get-Content -LiteralPath (Join-Path $PSScriptRoot '..' 'action.yml') -Raw
$pushText = Get-Content -LiteralPath (Join-Path $PSScriptRoot '..' 'push.ps1') -Raw

function Assert-Contains {
  param([string] $Text, [string] $Expected, [string] $Message)
  if (-not $Text.Contains($Expected)) { throw "$Message Expected to find: $Expected" }
}

function Assert-DoesNotContain {
  param([string] $Text, [string] $Unexpected, [string] $Message)
  if ($Text.Contains($Unexpected)) { throw "$Message Found unexpected text: $Unexpected" }
}

$steps = 'name: Check inputs', 'name: Validate release packages', 'name: Authenticate with NuGet Trusted Publishing', 'name: Push packages'
$positions = $steps | ForEach-Object { $actionText.IndexOf($_) }
if ($positions -contains -1 -or (Compare-Object $positions ($positions | Sort-Object) -SyncWindow 0)) {
  throw 'Inputs must be checked, then packages validated, before short-lived credentials are requested and packages pushed.'
}
Assert-Contains $actionText 'uses: NuGet/login@' 'Trusted Publishing must use the official NuGet/login action.'
Assert-Contains $actionText 'uses: codebeltnet/nuget-release-validate@' 'Release validation must be delegated to nuget-release-validate.'
Assert-Contains $actionText "verbosity-level:`n    description: Sets the verbosity level of the action's own logging" 'verbosity-level must remain an input, as in v2.'
Assert-Contains $actionText "default: 'quiet'" 'quiet must remain the default verbosity, as in v2.'
Assert-Contains $actionText 'NUGET_PUSH_API_KEY:' 'The key must reach the push under its own name, so a caller''s NUGET_API_KEY is never replaced.'
Assert-DoesNotContain $actionText 'NUGET_API_KEY: ${{' 'The push step must not override the caller''s NUGET_API_KEY.'
Assert-Contains $actionText 'validate-release requires api-key or trusted-publishing-user' 'A validated release must name its credential.'

Assert-Contains $pushText "'nuget', 'push'" 'Packages must be published with dotnet nuget push.'
Assert-Contains $pushText "'--skip-duplicate'" 'Publication must always skip versions that already exist.'
Assert-Contains $pushText "' --api-key ***'" 'The logged command must redact the API key.'
Assert-Contains $pushText "NUGET_SHOW_STACK = 'true'" 'Diagnostic verbosity must show NuGet stack traces.'
Assert-DoesNotContain $pushText '--no-symbols' 'Symbol packages must travel with their packages.'
Assert-DoesNotContain $pushText "'--verbosity'" 'dotnet nuget push has no verbosity switch; the action logs at its own levels.'

Write-Host 'NuGet push action contract passed.'
