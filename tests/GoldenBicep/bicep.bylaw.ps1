# Bicep output (ADR-0064): built with -Format Bicep. The policies of tests/GoldenPlainJson, each written
# as a resource whose properties are its plain JSON (ADR-0027), and a number Bicep writes with json().

# The minimum: a literal effect stays literal, and empty description, metadata and parameters are
# left out. No Category or Version is needed.
Policy 'bicep-literal-effect' {

    Properties @{ DisplayName = 'Plain: literal effect' }

    Resource 'Microsoft.Storage/storageAccounts' {
        Require 'Public network access is disabled' {
            Field publicNetworkAccess | Must -Be 'Disabled'
        }
    }

    Effect Deny
}

# Parameters keep only the display names and descriptions that were written.
Policy 'bicep-parameters' {

    Properties @{
        DisplayName = 'Plain: parameters'
        Description = 'Storage accounts use an allowed minimum TLS version.'
        Category    = 'Storage'
        Version     = '1.0.0'
        Mode        = 'Indexed'
        Metadata    = @{ owner = 'platform-team' }
    }

    Parameter Effect -AllowedValues Audit, Deny, Disabled -Default Audit
    Parameter AllowedTlsVersions -Type Array -Default @('TLS1_2')
    Parameter @{
        Name        = 'ExemptTag'
        Type        = 'String'
        DisplayName = 'Exemption tag'
        Description = 'Resources with this tag are not evaluated.'
        Default     = 'tls-exempt'
    }

    Resource 'Microsoft.Storage/storageAccounts' {
        When {
            Tag (Param ExemptTag) | Must -Not -Exist
        }
        Require 'TLS version is allowed' {
            Field minimumTlsVersion | Must -BeIn (Param AllowedTlsVersions)
        }
    }

    Effect (Param Effect)
}

# A Modify block keeps its literal effect too, with the same details block as EPAC.
Policy 'bicep-modify' {

    Properties @{
        DisplayName = 'Plain: inherit the CostCenter tag'
        Mode        = 'Indexed'
    }

    Resource * {
        When {
            ResourceGroupTag CostCenter | Must -Not -Be ''
        }
        Require 'CostCenter matches the resource group' {
            Tag CostCenter | Must -Be (ResourceGroupTag CostCenter)
        }
    }

    Modify -Role 'Tag Contributor' {
        Tag CostCenter | AddOrReplace (ResourceGroupTag CostCenter)
    }
}

# DenyAction and Manual keep their literal effects.
Policy 'bicep-denyaction' {

    Properties @{
        DisplayName = 'Plain: protected storage accounts cannot be deleted'
        Mode        = 'Indexed'
    }

    Resource 'Microsoft.Storage/storageAccounts' {
        When {
            Tag protected | Must -Be 'true'
        }
    }

    DenyAction Delete -CascadeBehavior Allow
}

Policy 'bicep-manual' {

    Properties @{ DisplayName = 'Plain: storage accounts are reviewed by hand' }

    Resource 'Microsoft.Storage/storageAccounts' { }

    Manual
}

Policy 'bicep-append' {

    Properties @{ DisplayName = 'Plain: storage accounts use HTTPS'; Mode = 'Indexed' }

    Resource 'Microsoft.Storage/storageAccounts' {
        Require 'HTTPS only' {
            Field supportsHttpsTrafficOnly | Must -Be $true
        }
    }

    Append {
        Field supportsHttpsTrafficOnly | Add $true
    }
}

Policy 'bicep-auditifnotexists' {

    Properties @{ DisplayName = 'Plain: virtual machines have an extension from Microsoft'; Mode = 'Indexed' }

    Resource 'Microsoft.Compute/virtualMachines' { }

    AuditIfNotExists -Type 'Microsoft.Compute/virtualMachines/extensions' {
        Require 'The publisher is Microsoft' {
            Field publisher | Must -BeLike 'Microsoft.*'
        }
    }
}

Policy 'bicep-deployifnotexists' {

    Properties @{ DisplayName = 'Plain: virtual machines get an extension'; Mode = 'Indexed' }

    Resource 'Microsoft.Compute/virtualMachines' { }

    DeployIfNotExists -Type 'Microsoft.Compute/virtualMachines/extensions' -Role 'Virtual Machine Contributor' {
        Deployment -Template ([ordered]@{
                '$schema'      = 'https://schema.management.azure.com/schemas/2019-04-01/deploymentTemplate.json#'
                contentVersion = '1.0.0.0'
                resources      = @()
            })
    }
}

Policy 'bicep-count' {

    Properties @{ DisplayName = 'Plain: storage firewalls have at least one IP rule'; Mode = 'Indexed' }

    Resource 'Microsoft.Storage/storageAccounts' {
        Require 'At least one IP rule' {
            Count networkAcls.ipRules[*] | Must -BeGreaterThan 0
        }
    }

    Effect Audit
}

# An initiative as written: members from the build get a full ID at the golden root's definition
# scope (GoldenRoots.psd1), and groups keep every property (ADR-0035).
Initiative 'bicep-initiative' {

    Properties @{ DisplayName = 'Plain: storage TLS' }

    Parameter Effect -AllowedValues Audit, Deny, Disabled -Default Audit

    DefinitionGroup 'TLS' -DisplayName 'Transport security' -Category 'Storage' -Description 'Storage accounts use modern TLS.'

    PolicyDefinition 'bicep-parameters' -Group TLS -Parameters @{
        effect             = Param Effect
        allowedTlsVersions = @('TLS1_2', 'TLS1_3')
    }
    PolicyDefinition -Id '/providers/Microsoft.Authorization/policyDefinitions/cd3aa116-8754-49c9-a813-ad46512ece54' -ReferenceId 'InheritCostCenter' -Parameters @{
        tagName = 'CostCenter'
    }
}

# A number that isn't whole: Bicep has no decimal literals, so it is json('0.75').
Policy 'bicep-float' {
    Properties @{ DisplayName = 'Bicep: a decimal default' }
    Parameter Ratio -Type Float -Default 0.75
    Resource 'Microsoft.Compute/virtualMachineScaleSets' {
        Require 'Capacity is under the ratio' {
            Field sku.capacity | Must -BeLessThan (Param Ratio)
        }
    }
    Effect Audit
}