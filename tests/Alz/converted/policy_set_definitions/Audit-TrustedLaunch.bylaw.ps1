# Converted from Audit-TrustedLaunch.1.0.0.alz_policy_set_definition.json by ConvertTo-Bylaw.
Initiative 'Audit-TrustedLaunch' {

    Properties @{
        DisplayName   = 'Audit virtual machines for Trusted Launch support'
        Description   = 'Trusted Launch improves security of a Virtual Machine which requires VM SKU, OS Disk & OS Image to support it (Gen 2). To learn more about Trusted Launch, visit https://aka.ms/trustedlaunch.'
        Category      = 'Trusted Launch'
        Version       = '1.1.0'
        PolicyVersion = '1.0.0'
        Metadata      = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter Effect @{
        AllowedValues = @('Audit', 'Disabled')
        Default       = 'Audit'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy'
    }

    PolicyDefinition @{
        Id          = 'b03bb370-5249-4ea4-9fce-2552e87e45fa'
        ReferenceId = 'AuditDisksOsTrustedLaunch'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param Effect)
        }
    }

    PolicyDefinition @{
        Id          = 'c95b54ad-0614-4633-ab29-104b01235cbf'
        ReferenceId = 'AuditTrustedLaunchEnabled'
        Version     = '1.*.*'
        Parameters  = @{
            effect = (Param Effect)
        }
    }
}
