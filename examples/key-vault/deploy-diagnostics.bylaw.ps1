# Key vaults send their audit logs to a Log Analytics workspace. If a vault has no diagnostic
# setting that does, a remediation task deploys one from the template next to this file.
#
# Resource is the resource evaluated: every key vault, so it needs no block. DeployIfNotExists
# -Type is the related resource looked for alongside each vault. The keyword sets what to check
# and deploy; -Effect lets the assignment choose AuditIfNotExists instead, to report without
# deploying. Without -Effect, the generated parameter allows DeployIfNotExists and Disabled.

Policy 'key-vault-deploy-diagnostics' {

    Properties @{
        DisplayName = 'Key vaults send audit logs to a Log Analytics workspace'
        Category    = 'Key Vault'
        Version     = '1.0.0'
        Mode        = 'Indexed'
    }

    Parameter Effect -AllowedValues DeployIfNotExists, AuditIfNotExists, Disabled -Default DeployIfNotExists
    Parameter WorkspaceId -Type String -Description 'Resource ID of the Log Analytics workspace.'

    Resource 'Microsoft.KeyVault/vaults'

    # Log Analytics Contributor and Monitoring Contributor, by ID: the bundled role map doesn't
    # have them. Update-BylawRoleCache adds every built-in role, so names would work too.
    $roles = '92aaf0da-9dab-42b6-94a3-d43ce8d16293', '749f88d5-cbae-40b8-bcfc-e573ddc772fa'

    DeployIfNotExists 'Microsoft.Insights/diagnosticSettings' -Role $roles -Effect (Param Effect) {
        # logs has an entry per category or category group, so count the entries that send audit
        # logs: the audit group the template deploys, or allLogs, which includes it. At least one
        # is enough; Each would need every entry to match.
        Require 'A diagnostic setting sends audit logs to the workspace' {
            Field workspaceId | Must -Be (Param WorkspaceId)
            Count 'logs[*]' -Where {
                Field enabled | Must -Be $true
                Field categoryGroup | Must -BeIn 'audit', 'allLogs'
            } | Must -BeGreaterOrEqual 1
        }

        Deployment -TemplateFile ./templates/diagnostic-settings.json -Parameters ([ordered]@{
                vaultName   = Arm "[field('name')]"
                workspaceId = Param WorkspaceId
            })
    }
}
