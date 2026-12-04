# Pipelines

This page builds a pipeline that compiles your policies on every pull request, fails when anything is wrong, and deploys the definitions to Azure when a change reaches `main`. There is an example for GitHub Actions and one for Azure DevOps. Both run the same two scripts, so the work is the same in each.

The pipeline follows [Bylaw in a pipeline](building.md#bylaw-in-a-pipeline): compiling a policy file runs it, so the build has no Azure credentials, and the deployment only reads the build's output.

## The project

```text
bylaw.json
policies/                 the .bylaw.ps1 sources
definitions/
  policies/               compiled policy definitions, committed
  initiatives/            compiled initiatives, committed
pipeline/
  Build-Policies.ps1
  Deploy-Definitions.ps1
.gitattributes            *.json text eol=lf
```

The compiled JSON is committed, so a reviewer sees in the pull request's diff what a change does to each definition. `bylaw.json` sets the management group the definitions are deployed to, so initiatives reference their policies there:

```json
{
  "definitionScope": "/providers/Microsoft.Management/managementGroups/contoso"
}
```

To change a policy, edit its source, rebuild into `definitions`, and commit both:

```powershell
Build-Bylaw ./policies -OutputPath ./definitions/policies -InitiativeOutputPath ./definitions/initiatives
```

## What fails the build

`pipeline/Build-Policies.ps1` builds every policy into an empty folder, and then compares the result with the committed definitions:

```powershell
# pipeline/Build-Policies.ps1
param(
    [Parameter(Mandatory)] [string] $OutputPath
)
$ErrorActionPreference = 'Stop'

Build-Bylaw -Path ./policies -OutputPath "$OutputPath/policies" -InitiativeOutputPath "$OutputPath/initiatives" -Restricted -WarningsAsErrors

# The committed definitions must be exactly what the sources build to.
git diff --no-index --exit-code -- ./definitions $OutputPath
if ($LASTEXITCODE -ne 0) {
    throw 'The committed definitions differ from what the sources build to. Rebuild them into ./definitions and commit the result.'
}
```

The build fails, and nothing is deployed, when:

- **A policy has an error**: a misspelled alias, an invalid operator, an undeclared parameter, or anything else Azure would reject. Each one is reported with its file, line and diagnostic code, which links to how to fix it.
- **A warning remains**, because of `-WarningsAsErrors`. [Suppress](building.md#suppressing-a-diagnostic) a warning you've read and accepted, with the reason, and the build passes.
- **A file does more than use Bylaw's keywords**, because of `-Restricted`: a function, a loop or another command fails with BYL1068 before the file runs. If your policies use PowerShell helpers, drop `-Restricted`, and build only branches you trust.
- **The committed definitions are out of date**: a source was changed without rebuilding, a definition was edited by hand, or a policy was deleted and its JSON left behind. Because the build starts from an empty folder, the diff shows each of these.

Add your [tests](testing.md) after the build, such as `Invoke-Pester ./tests -CI`, to fail it on those too.

Pin the Bylaw version, as the examples below do. A new release may add warnings, which `-WarningsAsErrors` turns into failures (see [Compatibility](../compatibility.md)), so upgrade on a branch of its own.

## Deploying the definitions

`pipeline/Deploy-Definitions.ps1` creates or updates each definition in a management group with the Azure CLI, policies first, since initiatives refer to them:

```powershell
# pipeline/Deploy-Definitions.ps1
param(
    [Parameter(Mandatory)] [string] $Path,
    [Parameter(Mandatory)] [string] $ManagementGroup
)
$ErrorActionPreference = 'Stop'

$scope = "https://management.azure.com/providers/Microsoft.Management/managementGroups/$ManagementGroup"
$kinds = @(
    @{ Folder = 'policies'; Resource = 'policyDefinitions' }
    @{ Folder = 'initiatives'; Resource = 'policySetDefinitions' }
)

foreach ($kind in $kinds) {
    $folder = Join-Path $Path $kind.Folder
    if (-not (Test-Path $folder)) { continue }

    foreach ($file in Get-ChildItem -Path $folder -Filter *.json -Recurse) {
        $name = (Get-Content -Path $file.FullName -Raw | ConvertFrom-Json).name
        Write-Host "Deploying $($kind.Resource)/$name"
        $url = "$scope/providers/Microsoft.Authorization/$($kind.Resource)/${name}?api-version=2023-04-01"
        az rest --method put --url $url --body "@$($file.FullName)" --output none
        if ($LASTEXITCODE -ne 0) { throw "Deploying $name failed." }
    }
}
```

Each file is the `{ "name", "properties" }` body that Azure's REST API takes, so it is sent as it is. The management group must be the one in `definitionScope`.

The identity that deploys needs the **Resource Policy Contributor** role on the management group, and nothing more. It never needs access to the build.

The script creates and updates definitions; it doesn't delete one whose policy you've removed, or assign anything. To manage the whole lifecycle, with assignments and exemptions, use [EPAC](#deploying-with-epac).

## GitHub Actions

The `deploy` job runs only on a push to `main`, and is the only job that can sign in to Azure. It signs in with OpenID Connect, so there is no secret to store or rotate.

```yaml
# .github/workflows/policy.yml
name: Policy

on:
  pull_request:
    branches: [main]
  push:
    branches: [main]

permissions:
  contents: read

env:
  BYLAW_VERSION: '0.10.0-alpha'

jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4

      - name: Install Bylaw
        shell: pwsh
        run: Install-PSResource -Name Bylaw -Version $env:BYLAW_VERSION -Prerelease -TrustRepository

      - name: Build policies
        shell: pwsh
        run: ./pipeline/Build-Policies.ps1 -OutputPath "$env:RUNNER_TEMP/definitions"

      - uses: actions/upload-artifact@v4
        with:
          name: definitions
          path: ${{ runner.temp }}/definitions

  deploy:
    needs: build
    if: github.event_name == 'push' && github.ref == 'refs/heads/main'
    runs-on: ubuntu-latest
    environment: production
    concurrency: policy-deploy
    permissions:
      contents: read
      id-token: write
    steps:
      - uses: actions/checkout@v4

      - uses: actions/download-artifact@v4
        with:
          name: definitions
          path: ${{ runner.temp }}/definitions

      - uses: azure/login@v2
        with:
          client-id: ${{ vars.AZURE_CLIENT_ID }}
          tenant-id: ${{ vars.AZURE_TENANT_ID }}
          allow-no-subscriptions: true

      - name: Deploy definitions
        shell: pwsh
        run: ./pipeline/Deploy-Definitions.ps1 -Path "$env:RUNNER_TEMP/definitions" -ManagementGroup '${{ vars.AZURE_MANAGEMENT_GROUP }}'
```

To set it up:

1. Create an app registration or a user-assigned managed identity in Entra ID, and give it **Resource Policy Contributor** on the management group.
2. Add a federated credential to it for GitHub Actions, with the subject `repo:<owner>/<repo>:environment:production`, so only the `production` environment can sign in as it.
3. In the repository's settings, create the `production` environment, and add the variables `AZURE_CLIENT_ID`, `AZURE_TENANT_ID` and `AZURE_MANAGEMENT_GROUP`. They are identifiers, not secrets. Add required reviewers to the environment if deployments should wait for approval.
4. Protect `main` with a branch rule that requires the `build` check, so a pull request that fails it can't be merged.

## Azure DevOps

The `Deploy` stage runs only for `main`, not for pull requests, and is the only stage that uses the service connection.

```yaml
# azure-pipelines.yml
trigger:
  branches:
    include: [main]

pr:
  branches:
    include: [main]

variables:
  BYLAW_VERSION: '0.10.0-alpha'
  managementGroup: 'contoso'

stages:
  - stage: Build
    jobs:
      - job: Build
        pool:
          vmImage: ubuntu-latest
        steps:
          - checkout: self

          - pwsh: Install-PSResource -Name Bylaw -Version $env:BYLAW_VERSION -Prerelease -TrustRepository
            displayName: Install Bylaw

          - pwsh: ./pipeline/Build-Policies.ps1 -OutputPath "$(Build.ArtifactStagingDirectory)/definitions"
            displayName: Build policies

          - publish: $(Build.ArtifactStagingDirectory)/definitions
            artifact: definitions

  - stage: Deploy
    dependsOn: Build
    condition: and(succeeded(), eq(variables['Build.SourceBranch'], 'refs/heads/main'), ne(variables['Build.Reason'], 'PullRequest'))
    jobs:
      - deployment: Deploy
        pool:
          vmImage: ubuntu-latest
        environment: production
        strategy:
          runOnce:
            deploy:
              steps:
                - checkout: self

                - download: current
                  artifact: definitions

                - task: AzureCLI@2
                  displayName: Deploy definitions
                  inputs:
                    azureSubscription: policy-deployment
                    scriptType: pscore
                    scriptLocation: scriptPath
                    scriptPath: pipeline/Deploy-Definitions.ps1
                    arguments: -Path $(Pipeline.Workspace)/definitions -ManagementGroup $(managementGroup)
```

To set it up:

1. Create an Azure Resource Manager service connection named `policy-deployment`, using workload identity federation, scoped to the management group. Give its identity **Resource Policy Contributor** there.
2. Restrict the service connection to this pipeline, and add approvals to the `production` environment if deployments should wait for them.
3. In Azure Repos, the `pr` trigger is ignored: add a build validation policy to `main` that runs this pipeline, so a pull request must pass the `Build` stage before it is merged. In GitHub repositories, the `pr` trigger works as written.

## Deploying with EPAC

With [EPAC](https://github.com/Azure/enterprise-azure-policy-as-code), build with `"format": "Epac"` into EPAC's `Definitions/policyDefinitions` and `Definitions/policySetDefinitions` folders, and keep the build stage above, with those paths. Replace the deployment with EPAC's own, `Build-DeploymentPlans` and then `Deploy-PolicyPlan` and `Deploy-RolesPlan`, which also manage assignments and exemptions, and can remove definitions that are no longer in the repository. EPAC's documentation has starter pipelines for GitHub Actions and Azure DevOps that run them.
