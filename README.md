# NuGet Push from Codebelt

Uses the .NET SDK `dotnet nuget push` [command](https://learn.microsoft.com/en-us/dotnet/core/tools/dotnet-nuget-push) to push NuGet packages, and the symbol packages beside them, to a package source. Versions that already exist are always skipped with `--skip-duplicate`. It authenticates with either a static API key or [NuGet Trusted Publishing](https://learn.microsoft.com/en-us/nuget/nuget-org/trusted-publishing), and can validate a release with [nuget-release-validate](https://github.com/codebeltnet/nuget-release-validate) before it authenticates.

> This action is part of the Codebelt umbrella and ensures a consistent way of: 
> 
> - Defining your CI/CD pipeline 
> - Structuring your repository
> - Keeping your codebase small and feasible
> - Writing clean and maintainable code
> - Deploying your code to different environments
> - Automating as much as possible
>
> A paved path to excel as a DevSecOps Engineer.

## Usage

To use this action in your GitHub repository, you can follow these steps:

```yaml
uses: codebeltnet/nuget-push@v3
```

### Inputs

```yaml
with:
  # The NuGet package source URL. Default is https://api.nuget.org/v3/index.json.
  source: 'https://api.nuget.org/v3/index.json'
  # Directory containing the .nupkg files to push; .snupkg files beside them are pushed with them.
  # Default is the workspace.
  package-directory: ''
  # A static NuGet API key, passed from a secret.
  # Provide either api-key or trusted-publishing-user.
  api-key: ''
  # The nuget.org profile name that owns the Trusted Publishing policy for the calling workflow.
  # Requires the id-token write permission. Provide either api-key or trusted-publishing-user.
  trusted-publishing-user: ''
  # When true, validates the packages with nuget-release-validate before authenticating and pushing.
  # Requires version and the nuget.org source. Default is false.
  validate-release: 'false'
  # The release version without the v prefix. Required when validate-release is true.
  version: ''
  # Optional full Git commit SHA every package must declare as its repository commit.
  expected-commit-sha: ''
  # Optional comma- or newline-separated NuGet package IDs the release must contain.
  expected-package-ids: ''
```

### Outputs

This action has no outputs.

The composite action uses PowerShell 7 and the .NET SDK, both preinstalled on GitHub-hosted runners, so it runs on Linux, Windows, and macOS. Release validation requires the .NET 10 SDK or newer. Only `.nupkg` files directly inside `package-directory` are pushed, and the official NuGet tooling pushes each matching `.snupkg` with its package. The action fails when `dotnet nuget push` fails; it does not retry, poll, or confirm indexing.

Exactly one authentication method is accepted. Trusted Publishing never falls back to an API key, and its short-lived key is only sent to nuget.org. Run it from the caller repository's own publication job, because the nuget.org policy binds the repository, workflow file, and environment of that job. When `validate-release` is true, packages are validated before any credential is requested, and validation and publication both target nuget.org.

### Upgrading from v2

v3 replaces the standalone NuGet CLI with `dotnet nuget push`, requires `api-key` or `trusted-publishing-user`, pushes from `package-directory` (the workspace by default), and removes `verbosity-level`.

## Examples

### Deploy to nuget&#46;org with an API key

```yaml
steps:
  - name: Push packages to NuGet
    uses: codebeltnet/nuget-push@v3
    with:
      api-key: ${{ secrets.NUGET_TOKEN }}
```

### Deploy a validated release with Trusted Publishing

```yaml
jobs:
  publish:
    runs-on: ubuntu-latest
    environment: nuget-org
    permissions:
      contents: read
      id-token: write
    steps:
      - uses: actions/download-artifact@v8
        with:
          name: NuGet-Release
          digest-mismatch: error
          path: ${{ runner.temp }}/packages
      - uses: codebeltnet/nuget-push@v3
        with:
          trusted-publishing-user: ${{ vars.NUGET_USER }}
          package-directory: ${{ runner.temp }}/packages
          validate-release: 'true'
          version: ${{ needs.preflight.outputs.version }}
          expected-commit-sha: ${{ needs.preflight.outputs.sha }}
          expected-package-ids: ${{ needs.verification.outputs.package-ids }}
```

> [!TIP]
> To have a complete experience for pushing NuGet packages to a feed, consider using the [jobs-nuget-push](https://github.com/codebeltnet/jobs-nuget-push) reusable workflow.

## Caller workflows to showcase the Codebelt experience

### Basic CI/CD Pipeline

- Bootstrapper API - https://github.com/codebeltnet/bootstrapper/blob/main/.github/workflows/pipelines.yml
- Extensions for Asp.Versioning API - https://github.com/codebeltnet/asp-versioning/blob/main/.github/workflows/pipelines.yml
- Extensions for AWS Signature Version 4 API - https://github.com/codebeltnet/aws-signature-v4/blob/main/.github/workflows/pipelines.yml
- Extensions for Globalization API - https://github.com/codebeltnet/globalization/blob/main/.github/workflows/pipelines.yml
- Extensions for Newtonsoft.Json API - https://github.com/codebeltnet/newtonsoft-json/blob/main/.github/workflows/pipelines.yml
- Extensions for Swashbuckle.AspNetCore API - https://github.com/codebeltnet/swashbuckle-aspnetcore/blob/main/.github/workflows/pipelines.yml
- Extensions for xUnit API - https://github.com/codebeltnet/xunit/blob/main/.github/workflows/pipelines.yml
- Extensions for YamlDotNet API - https://github.com/codebeltnet/yamldotnet/blob/main/.github/workflows/pipelines.yml
- Shared Kernel API - https://github.com/codebeltnet/shared-kernel/blob/main/.github/workflows/pipelines.yml
- Unitify API - https://github.com/codebeltnet/unitify/blob/main/.github/workflows/pipelines.yml

### Intermediate CI/CD Pipeline

- Savvy I/O - https://github.com/codebeltnet/savvyio/blob/main/.github/workflows/pipelines.yml

### Advanced CI/CD Pipeline

- Cuemon for .NET - https://github.com/gimlichael/Cuemon/blob/main/.github/workflows/pipelines.yml

## Contributing to NuGet Push from Codebelt

Contributions are welcome! 
Feel free to submit issues, feature requests, or pull requests to help improve this action.

### License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.

> [!TIP]
> To learn more about the Codebelt experience and offerings, visit our [organization page](https://github.com/codebeltnet) on GitHub.
