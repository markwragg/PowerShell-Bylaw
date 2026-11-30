# The data allowed-skus.bylaw.ps1 builds its policies from: one per resource type, with the field
# that holds the SKU and the SKUs allowed by default. Adding a type here adds a policy, without
# changing the policy file. Each policy's allowed SKUs are also a parameter, so an assignment can
# change them.
@{
    ResourceTypes = @(
        @{
            Name        = 'virtual-machines'
            DisplayName = 'Virtual machines'
            Type        = 'Microsoft.Compute/virtualMachines'
            Category    = 'Compute'
            Field       = 'hardwareProfile.vmSize'
            Allowed     = @('Standard_B2s', 'Standard_D2s_v5', 'Standard_D4s_v5')
        }
        @{
            Name        = 'storage-accounts'
            DisplayName = 'Storage accounts'
            Type        = 'Microsoft.Storage/storageAccounts'
            Category    = 'Storage'
            Field       = 'sku.name'
            Allowed     = @('Standard_LRS', 'Standard_ZRS')
        }
        @{
            Name        = 'redis-caches'
            DisplayName = 'Azure Cache for Redis instances'
            Type        = 'Microsoft.Cache/Redis'
            Category    = 'Cache'
            Field       = 'sku.name'
            Allowed     = @('Basic', 'Standard')
        }
    )
}
