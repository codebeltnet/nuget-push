$ErrorActionPreference = 'Stop'

$actionText = Get-Content -LiteralPath (Join-Path $PSScriptRoot '..' 'action.yml') -Raw

function Assert-Contains {
  param([string] $Expected, [string] $Message)
  if (-not $actionText.Contains($Expected)) { throw "$Message Expected to find: $Expected" }
}

function Assert-DoesNotContain {
  param([string] $Unexpected, [string] $Message)
  if ($actionText.Contains($Unexpected)) { throw "$Message Found unexpected text: $Unexpected" }
}

$steps = 'name: Check inputs', 'name: Validate release packages', 'name: Authenticate with NuGet Trusted Publishing', 'name: Push packages'
$positions = $steps | ForEach-Object { $actionText.IndexOf($_) }
if ($positions -contains -1 -or (Compare-Object $positions ($positions | Sort-Object) -SyncWindow 0)) {
  throw 'Inputs must be checked, then packages validated, before short-lived credentials are requested and packages pushed.'
}
Assert-Contains -Expected 'dotnet nuget push' -Message 'Packages must be published with the .NET SDK.'
Assert-Contains -Expected '--skip-duplicate' -Message 'Publication must always skip versions that already exist.'
Assert-Contains -Expected 'uses: NuGet/login@' -Message 'Trusted Publishing must use the official NuGet/login action.'
Assert-Contains -Expected 'uses: codebeltnet/nuget-release-validate@' -Message 'Release validation must be delegated to nuget-release-validate.'
Assert-DoesNotContain -Unexpected '--no-symbols' -Message 'Symbol packages must travel with their packages.'
Assert-DoesNotContain -Unexpected '--verbosity' -Message 'dotnet nuget push has no verbosity switch; logging stays at its default.'

Write-Host 'NuGet push action contract passed.'
