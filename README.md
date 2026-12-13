# NuGet Push from Codebelt

Uses the .NET SDK `dotnet nuget push` [command](https://learn.microsoft.com/en-us/dotnet/core/tools/dotnet-nuget-push) to push NuGet packages, and the symbol packages beside them, to a package source. Versions that already exist are always skipped with `--skip-duplicate`. It authenticates with a static API key, [NuGet Trusted Publishing](https://learn.microsoft.com/en-us/nuget/nuget-org/trusted-publishing) or, as in v2, the API key in the caller's environment, logs every stage at its own verbosity level, and can validate a release with [nuget-release-validate](https://github.com/codebeltnet/nuget-release-validate) before it authenticates.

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
uses: codebeltnet/nuget-push@v2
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
  # Provide at most one of api-key and trusted-publishing-user. Without either, dotnet nuget push
  # reads the API key from NUGET_API_KEY or NuGet configuration, as in v2.
  api-key: ''
  # The nuget.org profile name that owns the Trusted Publishing policy for the calling workflow.
  # Requires the id-token write permission.
  trusted-publishing-user: ''
  # Sets the verbosity level of the action's own logging, following the .NET CLI convention.
  # Allowed values are q[uiet], m[inimal], n[ormal], d[etailed] and diag[nostic]. Default is quiet.
  verbosity-level: 'quiet'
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

At most one authentication method is accepted. Trusted Publishing never falls back to an API key, and its short-lived key is only sent to nuget.org. Run it from the caller repository's own publication job, because the nuget.org policy binds the repository, workflow file, and environment of that job. When `validate-release` is true, `api-key` or `trusted-publishing-user` is required, packages are validated before any credential is requested, and validation and publication both target nuget.org. Requiring a credential means an empty value, such as an unset repository variable, never publishes a validated release with an API key found elsewhere in the environment.

### Verbosity

`dotnet nuget push` has no verbosity switch, so `verbosity-level` controls the action's own logging. Its values follow the [.NET CLI convention](https://learn.microsoft.com/en-us/dotnet/core/tools/dotnet), and the v2 values `quiet`, `normal` and `detailed`, inspired by the [NuGet CLI](https://learn.microsoft.com/en-us/nuget/reference/cli-reference/cli-ref-search), keep their meaning. Each level adds to the one before it, and the API key is never logged.

| Level | Logs |
| --- | --- |
| `q[uiet]` | Nothing unless the push fails; then the complete push output. This is the default. |
| `m[inimal]` | Push warnings and a one-line summary. |
| `n[ormal]` | The authentication method and the native `dotnet nuget push` output. |
| `d[etailed]` | The resolved inputs, the package and symbol package files with their sizes, the .NET SDK version and the push duration. |
| `diag[nostic]` | `dotnet --info`, the command with its API key redacted, and NuGet exception stack traces. |

Release validation reports its result at every level, because it is the evidence the release is checked against.

### What's new in v2.1

v2.1 pushes with `dotnet nuget push` instead of the standalone NuGet CLI, and adds `package-directory` (the workspace by default), `api-key`, Trusted Publishing and release validation. v2 calls keep working: without a credential input, the API key comes from the caller's environment as before, and `verbosity-level` accepts the v2 values with `quiet` as the default.

## Examples

### Deploy to nuget&#46;org with an API key

```yaml
steps:
  - name: Push packages to NuGet
    uses: codebeltnet/nuget-push@v2
    with:
      api-key: ${{ secrets.NUGET_TOKEN }}
```

### Deploy a validated release with Trusted Publishing

```yaml
jobs:
  publish:
    needs: [preflight, verification]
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
      - uses: codebeltnet/nuget-push@v2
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
