# Converted from DenyAction-DeleteResources.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'DenyAction-DeleteResources' {

    Properties @{
        DisplayName = 'Do not allow deletion of specified resource and resource type'
        Description = 'This policy enables you to specify the resource and resource type that your organization can protect from accidentals deletion by blocking delete calls using the deny action effect.'
        Category    = 'General'
        Version     = '1.0.0'
        Mode        = 'All'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter Effect @{
        AllowedValues = @('DenyAction', 'Disabled')
        Default       = 'DenyAction'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy'
    }
    Parameter ResourceName @{
        Type        = 'String'
        DisplayName = 'Resource Name'
        Description = 'Provide the name of the resource that you want to protect from accidental deletion.'
    }
    Parameter ResourceType @{
        Type        = 'String'
        DisplayName = 'Resource Type'
        Description = 'Provide the resource type that you want to protect from accidental deletion.'
    }

    Resource * {

        When {
            Field type | Must -Be (Param ResourceType)
        }

        Require 'name does not satisfy: is like (Param ResourceName)' {
            Field name | Must -Not -BeLike (Param ResourceName) -IfPresent
        }
    }

    DenyAction Delete -Effect (Param Effect)
}
