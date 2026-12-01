# Converted from Enforce-ACSB.alz_policy_set_definition.json by ConvertTo-Bylaw.
Initiative 'Enforce-ACSB' {

    Properties @{
        DisplayName = 'Enforce Azure Compute Security Benchmark compliance auditing'
        Description = 'Enforce Azure Compute Security Benchmark compliance auditing for Windows and Linux virtual machines.'
        Category    = 'Guest Configuration'
        Version     = '1.1.0'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter Effect @{
        AllowedValues = @('AuditIfNotExists', 'Disabled')
        Default       = 'AuditIfNotExists'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy'
    }
    Parameter IncludeArcMachines @{
        AllowedValues = @('true', 'false')
        Default       = 'true'
        DisplayName   = 'Include Arc connected servers'
        Description   = 'By selecting this option, you agree to be charged monthly per Arc connected machine.'
    }

    PolicyDefinition -Id '3cf2ab00-13f1-4d0c-8971-2ac904541a7e' -ReferenceId 'GcIdentity' -Version '4.*.*'

    PolicyDefinition -Id '331e8ea8-378a-410f-a2e5-ae22f38bb0da' -ReferenceId 'GcLinux' -Version '3.*.*'

    PolicyDefinition -Id '385f5831-96d4-41db-9a3c-cd3af78aaae6' -ReferenceId 'GcWindows' -Version '1.*.*'

    PolicyDefinition @{
        Id          = '72650e9f-97bc-4b2a-ab5f-9781a9fcecbc'
        ReferenceId = 'WinAcsb'
        Version     = '2.*.*'
        Parameters  = [ordered]@{
            IncludeArcMachines = (Param IncludeArcMachines)
            effect             = (Param Effect)
        }
    }

    PolicyDefinition @{
        Id          = 'fc9b3da7-8347-4380-8e70-0a0361d8dedd'
        ReferenceId = 'LinAcsb'
        Version     = '2.*.*'
        Parameters  = [ordered]@{
            IncludeArcMachines = (Param IncludeArcMachines)
            effect             = (Param Effect)
        }
    }
}
