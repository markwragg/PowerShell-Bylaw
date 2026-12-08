# Common patterns

Whole files for the common kinds of policy. Each compiles in restricted mode with no errors or warnings: copy the nearest one, then change the type, fields and names. Check the fields with `Get-BylawAlias '<type>' -Name '*text*'`.

## Deny a setting, with the effect as a parameter

The usual shape: one resource type, a requirement, and an effect the assignment can choose.

```powershell
Policy 'storage-deny-public-network-access' {

    Properties @{
        DisplayName = 'Storage accounts should disable public network access'
        Description = 'Denies storage accounts that allow public network access.'
        Category    = 'Storage'
        Version     = '1.0.0'
        Mode        = 'Indexed'
    }

    Parameter Effect -AllowedValues Audit, Deny, Disabled -Default Deny

    Resource 'Microsoft.Storage/storageAccounts' {
        Require 'Public network access is disabled' {
            Field publicNetworkAccess | Must -Be 'Disabled'
        }
    }

    Effect (Param Effect)
}
```

## Several requirements, some optional

Each `Require` must hold. `-IfPresent` lets a property be missing; without it, a missing property is a violation.

```powershell
Policy 'storage-require-secure-settings' {

    Properties @{
        DisplayName = 'Storage accounts should use secure settings'
        Category    = 'Storage'
        Version     = '1.0.0'
        Mode        = 'Indexed'
    }

    Resource 'Microsoft.Storage/storageAccounts' {
        Require 'TLS 1.2 or later' {
            Field minimumTlsVersion | Must -Be 'TLS1_2'
        }
        Require 'Only HTTPS traffic' {
            Field supportsHttpsTrafficOnly | Must -Be $true
        }
        Require 'Blobs are not public, when the setting is given' {
            Field allowBlobPublicAccess | Must -Be $false -IfPresent
        }
    }

    Effect Audit
}
```

## Only some resources: When

`When` selects the resources the policy applies to. Here, only StorageV2 accounts.

```powershell
Policy 'storage-v2-require-tls' {

    Properties @{
        DisplayName = 'StorageV2 accounts should require TLS 1.2'
        Category    = 'Storage'
        Version     = '1.0.0'
        Mode        = 'Indexed'
    }

    Resource 'Microsoft.Storage/storageAccounts' {
        When {
            Field kind | Must -Be 'StorageV2'
        }
        Require 'TLS 1.2 or later' {
            Field minimumTlsVersion | Must -Be 'TLS1_2'
        }
    }

    Effect Deny
}
```

## Allowed values on every type

`Resource *` applies to every resource type, so only standard fields such as `location`, or full aliases.

```powershell
Policy 'general-allowed-locations' {

    Properties @{
        DisplayName = 'Resources should be deployed to allowed locations'
        Category    = 'General'
        Version     = '1.0.0'
        Mode        = 'Indexed'
    }

    Parameter Effect -AllowedValues Audit, Deny, Disabled -Default Deny
    Parameter AllowedLocations -Type Array -Default uksouth, ukwest -DisplayName 'Allowed locations'

    Resource * {
        When {
            Field location | Must -Not -Be 'global'
        }
        Require 'The location is allowed' {
            Field location | Must -BeIn (Param AllowedLocations)
        }
    }

    Effect (Param Effect)
}
```

## A required tag

```powershell
Policy 'general-require-tag' {

    Properties @{
        DisplayName = 'Resources should have a required tag'
        Category    = 'Tags'
        Version     = '1.0.0'
        Mode        = 'Indexed'
    }

    Parameter Effect -AllowedValues Audit, Deny, Disabled -Default Audit
    Parameter TagName -Type String -Default 'CostCenter' -DisplayName 'Tag name'

    Resource * {
        Require 'The tag is present' {
            Field tags | Must -ContainKey (Param TagName)
        }
    }

    Effect (Param Effect)
}
```

## Arrays: every element, some elements, how many

`Each` with `-Where` checks only the elements that match. Field names inside are the element's. `Element` is an element of an array of plain values.

Security rules can also be created on their own, as `Microsoft.Network/networkSecurityGroups/securityRules` resources, which a policy on the security group doesn't see, so the file has a second policy for them. Bylaw warns when it is missing (BYL3145).

```powershell
Policy 'network-deny-inbound-from-internet' {

    Properties @{
        DisplayName = 'Network security groups should not allow inbound traffic from the internet'
        Category    = 'Network'
        Version     = '1.0.0'
        Mode        = 'Indexed'
    }

    Parameter Effect -AllowedValues Audit, Deny, Disabled -Default Deny

    Resource 'Microsoft.Network/networkSecurityGroups' {
        Require 'No rule allows inbound traffic from the internet' {
            Each securityRules[*] -Where {
                Field direction | Must -Be 'Inbound'
                Field access | Must -Be 'Allow'
            } {
                Field sourceAddressPrefix | Must -Not -BeIn '*', 'Internet'
                Each sourceAddressPrefixes[*] {
                    Element | Must -Not -BeIn '*', 'Internet'
                }
            }
        }
    }

    Effect (Param Effect)
}

Policy 'network-deny-inbound-from-internet-rules' {

    Properties @{
        DisplayName = 'Network security group rules should not allow inbound traffic from the internet'
        Category    = 'Network'
        Version     = '1.0.0'
        Mode        = 'All'
    }

    Parameter Effect -AllowedValues Audit, Deny, Disabled -Default Deny

    Resource 'Microsoft.Network/networkSecurityGroups/securityRules' {
        When {
            Field direction | Must -Be 'Inbound'
            Field access | Must -Be 'Allow'
        }
        # A rule has sourceAddressPrefix or sourceAddressPrefixes, so -IfPresent lets the other be missing.
        Require 'The rule does not allow inbound traffic from the internet' {
            Field sourceAddressPrefix | Must -Not -BeIn '*', 'Internet' -IfPresent
            Each sourceAddressPrefixes[*] {
                Element | Must -Not -BeIn '*', 'Internet'
            }
        }
    }

    Effect (Param Effect)
}
```

`Count` tests how many elements match:

```powershell
Policy 'storage-limit-ip-rules' {

    Properties @{
        DisplayName = 'Storage accounts should allow few IP address ranges'
        Category    = 'Storage'
        Version     = '1.0.0'
        Mode        = 'Indexed'
    }

    Parameter MaxRules -Type Integer -Default 5 -DisplayName 'Most IP rules'

    Resource 'Microsoft.Storage/storageAccounts' {
        Require 'Few IP address ranges are allowed' {
            Count networkAcls.ipRules[*] -Where {
                Field action | Must -Be 'Allow'
            } | Must -BeLessOrEqual (Param MaxRules)
        }
    }

    Effect Audit
}
```

## Alternatives: AnyOf

```powershell
Policy 'storage-restrict-network-access' {

    Properties @{
        DisplayName = 'Storage accounts should restrict network access'
        Category    = 'Storage'
        Version     = '1.0.0'
        Mode        = 'Indexed'
    }

    Resource 'Microsoft.Storage/storageAccounts' {
        Require 'Not open to every network' {
            AnyOf {
                Field publicNetworkAccess | Must -Be 'Disabled'
                Field networkAcls.defaultAction | Must -Be 'Deny'
            }
        }
    }

    Effect Audit
}
```

## Fix it instead: Modify

`Modify` changes a resource that breaks the `Require`. Use it when the request asks to configure, set or enforce a property. It needs a role that can make the change.

```powershell
Policy 'tags-inherit-if-missing' {

    Properties @{
        DisplayName = 'Inherit a tag from the resource group if missing'
        Category    = 'Tags'
        Version     = '1.0.0'
        Mode        = 'Indexed'
    }

    Parameter TagName -Type String -DisplayName 'Tag name'
    Parameter Effect -AllowedValues Modify, Disabled -Default Modify

    Resource * {
        When {
            ResourceGroupTag (Param TagName) | Must -Not -Be ''
        }
        Require 'The resource has the tag' {
            Tag (Param TagName) | Must -Exist
        }
    }

    Modify -Role 'Tag Contributor' -Effect (Param Effect) {
        Tag (Param TagName) | Add (ResourceGroupTag (Param TagName))
    }
}
```

## A related resource: AuditIfNotExists and DeployIfNotExists

`Resource` is the resource evaluated; the effect's type is the related resource looked for, and its `Require` describes a related resource that makes it compliant.

```powershell
Policy 'compute-audit-antimalware' {

    Properties @{
        DisplayName = 'Windows virtual machines should have the antimalware extension'
        Category    = 'Compute'
        Version     = '1.0.0'
        Mode        = 'Indexed'
    }

    Resource 'Microsoft.Compute/virtualMachines' {
        When {
            Field storageProfile.osDisk.osType | Must -Be 'Windows'
        }
    }

    AuditIfNotExists 'Microsoft.Compute/virtualMachines/extensions' {
        Require 'The antimalware extension is installed' {
            Field publisher | Must -Be 'Microsoft.Azure.Security'
            Field 'Microsoft.Compute/virtualMachines/extensions/type' | Must -Be 'IaaSAntimalware'
        }
    }
}
```

`DeployIfNotExists` also deploys a template. Usually it is a file beside the policy, `Deployment -TemplateFile ./templates/x.json`; here it is inline.

```powershell
Policy 'key-vault-deploy-diagnostics' {

    Properties @{
        DisplayName = 'Key vaults should send logs to a Log Analytics workspace'
        Category    = 'Key Vault'
        Version     = '1.0.0'
        Mode        = 'Indexed'
    }

    Parameter Effect -AllowedValues DeployIfNotExists, AuditIfNotExists, Disabled -Default DeployIfNotExists
    Parameter WorkspaceId -Type String -DisplayName 'Log Analytics workspace ID'

    Resource 'Microsoft.KeyVault/vaults'

    DeployIfNotExists 'Microsoft.Insights/diagnosticSettings' -Role 'Contributor' -Effect (Param Effect) {
        Require 'A diagnostic setting sends logs to the workspace' {
            Field workspaceId | Must -Be (Param WorkspaceId)
        }

        Deployment -Template ([ordered]@{
                '$schema'      = 'https://schema.management.azure.com/schemas/2019-04-01/deploymentTemplate.json#'
                contentVersion = '1.0.0.0'
                parameters     = [ordered]@{
                    vaultName   = @{ type = 'string' }
                    workspaceId = @{ type = 'string' }
                }
                resources      = @(
                    [ordered]@{
                        type       = 'Microsoft.KeyVault/vaults/providers/diagnosticSettings'
                        apiVersion = '2021-05-01-preview'
                        name       = "[concat(parameters('vaultName'), '/Microsoft.Insights/send-to-workspace')]"
                        properties = [ordered]@{
                            workspaceId = "[parameters('workspaceId')]"
                            logs        = @(@{ categoryGroup = 'audit'; enabled = $true })
                        }
                    }
                )
            }) -Parameters ([ordered]@{
                vaultName   = Arm "[field('name')]"
                workspaceId = Param WorkspaceId
            })
    }
}
```

## An initiative

Members from the same build go by their `Policy` name; built-ins by `-Id` with their GUID. `-Parameters` uses each member's JSON parameter names, which have their first letter lower-cased.

```powershell
Initiative 'storage-baseline' {

    Properties @{
        DisplayName = 'Storage baseline'
        Category    = 'Storage'
        Version     = '1.0.0'
    }

    Parameter Effect -AllowedValues Audit, Deny, Disabled -Default Audit

    PolicyDefinition -Id '/providers/Microsoft.Authorization/policyDefinitions/404c3081-a854-4457-ae30-26a93ef643f9' -ReferenceId 'secure-transfer'
    PolicyDefinition -Id '/providers/Microsoft.Authorization/policyDefinitions/34c877ad-507e-4c82-993e-3452a6e0ad3c' -ReferenceId 'public-network-access' -Parameters @{ effect = (Param Effect) }
}
```
