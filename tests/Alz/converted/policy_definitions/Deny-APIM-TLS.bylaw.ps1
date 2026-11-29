# Converted from Deny-APIM-TLS.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deny-APIM-TLS' {

    Properties @{
        DisplayName = 'API Management services should use TLS version 1.2'
        Description = 'Azure API Management service should use TLS version 1.2'
        Category    = 'API Management'
        Version     = '1.0.0'
        Mode        = 'All'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter Effect @{
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy'
    }

    Resource 'Microsoft.ApiManagement/service' {

        Require 'customProperties is as required' {
            Arm '[indexof(toLower(string(field(''Microsoft.ApiManagement/service/customProperties''))), ''"microsoft.windowsazure.apimanagement.gateway.security.protocols.tls10":"true"'')]' | Must -BeLessOrEqual 0
        }

        Require 'customProperties is as required' {
            Arm '[indexof(toLower(string(field(''Microsoft.ApiManagement/service/customProperties''))), ''"microsoft.windowsazure.apimanagement.gateway.security.protocols.tls10":true'')]' | Must -BeLessOrEqual 0
        }

        Require 'customProperties is as required' {
            Arm '[indexof(toLower(string(field(''Microsoft.ApiManagement/service/customProperties''))), ''"microsoft.windowsazure.apimanagement.gateway.security.protocols.tls11":"true"'')]' | Must -BeLessOrEqual 0
        }

        Require 'customProperties is as required' {
            Arm '[indexof(toLower(string(field(''Microsoft.ApiManagement/service/customProperties''))), ''"microsoft.windowsazure.apimanagement.gateway.security.protocols.tls11":true'')]' | Must -BeLessOrEqual 0
        }
    }

    Effect (Param Effect)
}
