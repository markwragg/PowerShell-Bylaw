# Converted from Append-KV-SoftDelete.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Append-KV-SoftDelete' {

    Properties @{
        DisplayName = 'KeyVault SoftDelete should be enabled'
        Description = 'This policy enables you to ensure when a Key Vault is created with out soft delete enabled it will be added.'
        Category    = 'Key Vault'
        Version     = '1.0.0'
        Mode        = 'Indexed'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Resource 'Microsoft.KeyVault/vaults' {

        Require 'enableSoftDelete is true' {
            Field enableSoftDelete | Must -Be $true
        }
    }

    Append {
        Field enableSoftDelete | Add $true
    }
}
