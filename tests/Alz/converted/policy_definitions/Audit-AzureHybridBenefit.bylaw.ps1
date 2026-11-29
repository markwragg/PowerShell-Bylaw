# Converted from Audit-AzureHybridBenefit.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Audit-AzureHybridBenefit' {

    Properties @{
        DisplayName = 'Audit AHUB for eligible VMs'
        Description = 'Optimize cost by enabling Azure Hybrid Benefit. Leverage this Policy definition as a cost control to reveal Virtual Machines not using AHUB.'
        Category    = 'Cost Optimization'
        Version     = '1.0.0'
        Mode        = 'All'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter Effect @{
        AllowedValues = @('Audit', 'Disabled')
        Default       = 'Audit'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy'
    }

    Resource * {

        When {
            Field type | Must -BeIn @('Microsoft.Compute/virtualMachines', 'Microsoft.Compute/virtualMachineScaleSets')
            Field 'Microsoft.Compute/imagePublisher' | Must -Be 'MicrosoftWindowsServer'
            Field 'Microsoft.Compute/imageOffer' | Must -Be 'WindowsServer'
            AnyOf {
                Field 'Microsoft.Compute/imageSKU' | Must -BeLike '2008-R2-SP1*'
                Field 'Microsoft.Compute/imageSKU' | Must -BeLike '2012-*'
                Field 'Microsoft.Compute/imageSKU' | Must -BeLike '2016-*'
                Field 'Microsoft.Compute/imageSKU' | Must -BeLike '2019-*'
                Field 'Microsoft.Compute/imageSKU' | Must -BeLike '2022-*'
            }
        }

        Require 'Microsoft.Compute/licenseType is Windows_Server' {
            Field 'Microsoft.Compute/licenseType' | Must -Be 'Windows_Server'
        }
    }

    Effect (Param Effect)
}
