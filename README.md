# NuGet Push from Codebelt

Requires PowerShell Core and the .NET SDK. The workspace, source, verbosity-level and configured credentials remain supported. The dotnet CLI uses normal output for both normal and detailed. Set api-key for explicit credentials. Omit version for legacy feed behavior (duplicates skipped without reconciliation).

For protected nuget.org publication use SDK 10 or later, version, package-directory, expected-sha and expected-ids. The validator checks the complete inventory before any push. The action rechecks original file SHA-256 values, publishes only absent packages without automatic symbol uploads, and requires final reconciliation even after a duplicate response. Rerun the failed job with the original immutable artifact after partial failure.

For Trusted Publishing pass nuget-user (profile name), grant id-token write on the calling job and configure the caller repository, workflow and environment on nuget.org. Never pass an API key alongside nuget-user. Login occurs only when a push is needed. A failed exchange cannot fall back to a persistent key.
