# Several resource types in a policy (ADR-0055).

# Several types in one Resource: type in [ ... ], and short names that resolve to the alias every
# type has, such as Microsoft.Compute/licenseType, from the Azure Landing Zones Library's
# Audit-AzureHybridBenefit.
Policy 'golden-several-types' {

    Properties @{
        DisplayName = 'Golden: Windows Server VMs and scale sets use Azure Hybrid Benefit'
        Category    = 'Cost Optimization'
        Version     = '1.0.0'
        Mode        = 'Indexed'
    }

    Resource 'Microsoft.Compute/virtualMachines', 'Microsoft.Compute/virtualMachineScaleSets' {
        When {
            Field imagePublisher | Must -Be 'MicrosoftWindowsServer'
            Field imageOffer | Must -Be 'WindowsServer'
        }
        Require 'Azure Hybrid Benefit' {
            Field licenseType | Must -Be 'Windows_Server'
        }
    }

    Effect Audit
}

# Several Resource blocks: an anyOf with a branch for each, each resolved against its own type, as
# the built-in "Virtual machines and virtual machine scale sets should have encryption at host
# enabled" is written.
Policy 'golden-several-blocks' {

    Properties @{
        DisplayName = 'Golden: VMs and scale sets encrypt at host'
        Category    = 'Compute'
        Version     = '1.0.0'
        Mode        = 'Indexed'
    }

    Resource 'Microsoft.Compute/virtualMachines' {
        Require 'Encryption at host' {
            Field securityProfile.encryptionAtHost | Must -Be $true
        }
    }

    Resource 'Microsoft.Compute/virtualMachineScaleSets' {
        Require 'Encryption at host' {
            Field virtualMachineProfile.securityProfile.encryptionAtHost | Must -Be $true
        }
    }

    Effect Deny
}

# Several Resource blocks sharing an AuditIfNotExists: the existence condition resolves against the
# related type, whichever block matched. One block has a When, the other none.
Policy 'golden-several-blocks-related' {

    Properties @{
        DisplayName = 'Golden: premium key vaults and event hub namespaces send logs to a workspace'
        Category    = 'Monitoring'
        Version     = '1.0.0'
        Mode        = 'Indexed'
    }

    Parameter WorkspaceId -Type String -Description 'The Log Analytics workspace resource ID.'

    Resource 'Microsoft.KeyVault/vaults' {
        When {
            Field sku.name | Must -Be 'premium'
        }
    }

    Resource 'Microsoft.EventHub/namespaces'

    AuditIfNotExists -Type 'Microsoft.Insights/diagnosticSettings' {
        Require 'Logs go to the workspace' {
            Field workspaceId | Must -Be (Param WorkspaceId)
        }
    }
}
