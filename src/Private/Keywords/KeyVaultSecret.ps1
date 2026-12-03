function KeyVaultSecret {
    <#
    .SYNOPSIS
        A Key Vault secret passed to a DeployIfNotExists template parameter, e.g. a password.

    .DESCRIPTION
        Azure Resource Manager reads the secret from the vault when it runs the deployment, so the
        secret is never in the policy. Use it only as a value in Deployment -Parameters. -VaultId
        is the vault's resource ID, and -SecretName the secret's name; each is a string, Param or
        Arm. -SecretVersion selects a version of the secret; without it, the deployment uses the
        current one.

        Whoever deploys needs access to the secret: the vault must allow template deployment, and
        the policy assignment's managed identity needs permission to read it.

    .EXAMPLE
        Deployment -TemplateFile ./templates/domain-join.json -Parameters @{
            vmName         = (Arm "[field('name')]")
            domainPassword = (KeyVaultSecret -VaultId (Param KeyVaultResourceId) -SecretName (Param DomainPasswordSecret))
        }

    .EXAMPLE
        KeyVaultSecret -VaultId '/subscriptions/.../providers/Microsoft.KeyVault/vaults/contoso' -SecretName 'domain-password' -SecretVersion (Param SecretVersion)
    #>
    [CmdletBinding(PositionalBinding = $false)]
    param(
        # The vault's resource ID: a string, Param or Arm.
        [Parameter(Mandatory)]
        [object] $VaultId,

        # The secret's name: a string, Param or Arm.
        [Parameter(Mandatory)]
        [object] $SecretName,

        # The secret's version: a string, Param or Arm. Without it, the current version.
        [object] $SecretVersion
    )

    $location = [BylawSourceLocation]::FromInvocation($MyInvocation, 'KeyVaultSecret')
    if ($null -eq (Get-BylawCurrentFrame)) {
        Add-BylawDiagnostic -Severity Error -Code 'BYL1001' -Location $location -Message (
            "'KeyVaultSecret' can only be used inside a Policy block."
        )
        return
    }

    $secret = [BylawKeyVaultSecret]::new()
    $secret.Location = $location
    $valid = $true
    foreach ($part in 'VaultId', 'SecretName', 'SecretVersion') {
        if (-not $PSBoundParameters.ContainsKey($part)) {
            continue
        }
        $value = $PSBoundParameters[$part]
        $isText = $value -is [string] -and -not [string]::IsNullOrWhiteSpace($value)
        if (-not ($isText -or $value -is [BylawParamRef] -or $value -is [BylawExpr])) {
            Add-BylawDiagnostic -Severity Error -Code 'BYL1062' -Location $location -Message (
                "KeyVaultSecret -$part takes a string, a parameter or an Arm expression, e.g. -$part (Param $part)."
            )
            $valid = $false
            continue
        }
        $secret.$part = ConvertTo-BylawValue -Value $value -Location $location
    }
    if ($valid) {
        $secret
    }
}
