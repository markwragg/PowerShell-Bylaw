# Converted from Deploy-Windows-DomainJoin.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deploy-Windows-DomainJoin' {

    Properties @{
        DisplayName = 'Deploy Windows Domain Join Extension with keyvault configuration'
        Description = 'Deploy Windows Domain Join Extension with keyvault configuration when the extension does not exist on a given windows Virtual Machine'
        Category    = 'Guest Configuration'
        Version     = '1.1.0'
        Mode        = 'Indexed'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter DomainFQDN @{
        Type        = 'String'
        DisplayName = 'domainFQDN'
    }
    Parameter DomainOUPath @{
        Type        = 'String'
        DisplayName = 'domainOUPath'
    }
    Parameter DomainPassword @{
        Type        = 'String'
        DisplayName = 'domainPassword'
    }
    Parameter DomainUsername @{
        Type        = 'String'
        DisplayName = 'domainUsername'
    }
    Parameter Effect @{
        AllowedValues = @('DeployIfNotExists', 'Disabled')
        Default       = 'DeployIfNotExists'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy'
    }
    Parameter KeyVaultResourceId @{
        Type        = 'String'
        DisplayName = 'keyVaultResourceId'
    }

    Resource 'Microsoft.Compute/virtualMachines' {

        When {
            Field 'Microsoft.Compute/imagePublisher' | Must -Be 'MicrosoftWindowsServer'
            Field 'Microsoft.Compute/imageOffer' | Must -Be 'WindowsServer'
        }

        Require 'Microsoft.Compute/imageSku does not satisfy: is like 2008-R2-SP1*' {
            Field 'Microsoft.Compute/imageSku' | Must -Not -BeLike '2008-R2-SP1*' -IfPresent
        }

        Require 'Microsoft.Compute/imageSku does not satisfy: is like 2012-*' {
            Field 'Microsoft.Compute/imageSku' | Must -Not -BeLike '2012-*' -IfPresent
        }

        Require 'Microsoft.Compute/imageSku does not satisfy: is like 2016-*' {
            Field 'Microsoft.Compute/imageSku' | Must -Not -BeLike '2016-*' -IfPresent
        }

        Require 'Microsoft.Compute/imageSku does not satisfy: is like 2019-*' {
            Field 'Microsoft.Compute/imageSku' | Must -Not -BeLike '2019-*' -IfPresent
        }

        Require 'Microsoft.Compute/imageSku does not satisfy: is like 2022-*' {
            Field 'Microsoft.Compute/imageSku' | Must -Not -BeLike '2022-*' -IfPresent
        }

        Require 'Microsoft.Compute/imageSku does not satisfy: is like 2025-*' {
            Field 'Microsoft.Compute/imageSku' | Must -Not -BeLike '2025-*' -IfPresent
        }
    }

    DeployIfNotExists 'Microsoft.Compute/virtualMachines/extensions' -Role 'Virtual Machine Contributor', '4633458b-17de-408a-b874-0445c86b69e6' -Effect (Param Effect) {
        Require 'Requirement 1' {
            Field 'Microsoft.Compute/virtualMachines/extensions/type' | Must -Be 'JsonADDomainExtension'
            Field publisher | Must -Be 'Microsoft.Compute'
        }
        Deployment -TemplateFile './templates/Deploy-Windows-DomainJoin.json' -Parameters ([ordered]@{
                domainFQDN         = (Param DomainFQDN)
                domainOUPath       = (Param DomainOUPath)
                domainPassword     = (KeyVaultSecret -VaultId (Param KeyVaultResourceId) -SecretName (Param DomainPassword))
                domainUsername     = (KeyVaultSecret -VaultId (Param KeyVaultResourceId) -SecretName (Param DomainUsername))
                keyVaultResourceId = (Param KeyVaultResourceId)
                location           = (Arm '[field(''location'')]')
                vmName             = (Arm '[field(''name'')]')
            })
    }
}
