# NuGet Push from Codebelt

Requires PowerShell Core and the .NET SDK. The workspace, source, verbosity-level and configured credentials remain supported. The dotnet CLI uses normal output for both normal and detailed. Set api-key for explicit credentials. Omit version for legacy feed behavior (duplicates skipped without reconciliation).

For protected nuget.org publication use SDK 10 or later, version, package-directory, expected-sha and expected-ids. The validator checks the complete inventory before any push. The action rechecks original file SHA-256 values, publishes only absent packages without automatic symbol uploads, and requires final reconciliation even after a duplicate response. Rerun the failed job with the original immutable artifact after partial failure.

For Trusted Publishing pass nuget-user (profile name), grant id-token write on the calling job and configure the caller repository, workflow and environment on nuget.org. Never pass an API key alongside nuget-user. Login occurs only when a push is needed. A failed exchange cannot fall back to a persistent key.

Use trusted-publishing: true to require a nonempty profile and reject static fallback. Invoke directly from the protected job in the policy repository, with the workflow filename and environment specified by the policy. Supply expected-manifest from preflight. With expected-sha, GitHub CLI and contents read are required for live tag verification.

For reconciled releases, automatic symbol upload is disabled on primary pushes. After final primary verification each original symbol archive is submitted separately to NuGet V3 SymbolPackagePublish using the same API key or exchanged credential. Only 201 proves submission. Pending 409, propagation and transient errors have six attempts. A retry can resubmit already accepted symbols. NuGet permits resubmission and provides no equivalent archive comparison here. Acceptance does not prove indexing or remote content identity.
