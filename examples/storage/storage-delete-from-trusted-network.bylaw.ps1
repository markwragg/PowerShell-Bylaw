# Storage accounts can be deleted only from the company's networks, as in Learn's IP filtering
# example. Caller IpAddress is the address the request came from, in preview, tested with
# -BeInRange. Each range is tested only for clients of its IP family, so IPv4 and IPv6 ranges can
# be listed together.

Policy 'storage-delete-from-trusted-network' {

    Properties @{
        DisplayName = 'Storage accounts can be deleted only from trusted networks'
        Description = 'Blocks deleting a storage account unless the request comes from one of the trusted IP ranges.'
        Category    = 'Storage'
        Version     = '1.0.0'
    }

    Resource 'Microsoft.Storage/storageAccounts' {
        Require 'Deleted only from a trusted network' {
            Caller IpAddress | Must -BeInRange '203.0.113.0/24', '198.51.100.10-198.51.100.20', '2001:db8::/32'
        }
    }

    # IP filtering works only with Deny, DenyAction and AuditAction.
    DenyAction Delete
}
