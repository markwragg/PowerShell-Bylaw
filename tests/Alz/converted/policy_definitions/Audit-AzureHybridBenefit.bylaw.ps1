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

    Resource 'Microsoft.Compute/virtualMachines', 'Microsoft.Compute/virtualMachineScaleSets' {

        When {
            Field imagePublisher | Must -Be 'MicrosoftWindowsServer'
            Field imageOffer | Must -Be 'WindowsServer'
            AnyOf {
                Field imageSku | Must -BeLike '2008-R2-SP1*'
                Field imageSku | Must -BeLike '2012-*'
                Field imageSku | Must -BeLike '2016-*'
                Field imageSku | Must -BeLike '2019-*'
                Field imageSku | Must -BeLike '2022-*'
            }
        }

        Require 'licenseType is Windows_Server' {
            Field licenseType | Must -Be 'Windows_Server'
        }
    }

    Effect (Param Effect)
}
