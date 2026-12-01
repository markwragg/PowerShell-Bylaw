# Converted from Enforce-Guardrails-Compute.alz_policy_set_definition.json by ConvertTo-Bylaw.
Initiative 'Enforce-Guardrails-Compute' {

    Properties @{
        DisplayName = 'Enforce recommended guardrails for Compute'
        Description = 'This policy initiative is a group of policies that ensures Compute is compliant per regulated Landing Zones.'
        Category    = 'Compute'
        Version     = '1.2.0'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter AutoHotPatch @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Disabled', 'Deny')
        Default       = 'Deny'
    }
    Parameter DiskDoubleEncryption @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }
    Parameter VmAndVmssEncryptionHost @{
        Type          = 'string'
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
    }

    PolicyDefinition @{
        Id          = '6d02d2f7-e38b-4bdc-96f3-adc0a8726abc'
        ReferenceId = 'Deny-Windows-Vm-HotPatch'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param AutoHotPatch)
        }
    }

    PolicyDefinition @{
        Id          = 'fc4d8e41-e223-45ea-9bf5-eada37891d87'
        ReferenceId = 'Deny-VmAndVmss-Encryption-Host'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param VmAndVmssEncryptionHost)
        }
    }

    PolicyDefinition @{
        Id          = 'ca91455f-eace-4f96-be59-e6e2c35b4816'
        ReferenceId = 'Deny-Disk-Double-Encryption'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param DiskDoubleEncryption)
        }
    }
}
