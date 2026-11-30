# Policies built from a data file: allowed-skus.psd1, beside this file, lists the resource types and
# their SKUs, and this file turns each entry into a policy. $PSScriptRoot is this file's folder, as
# in any script, so the build finds the data wherever it runs from.
#
# Import-PowerShellDataFile reads only data, never runs code, so the file can be edited by people
# who don't write policies.
$data = Import-PowerShellDataFile -Path (Join-Path $PSScriptRoot 'allowed-skus.psd1')

foreach ($entry in $data.ResourceTypes) {
    Policy "allowed-skus-$($entry.Name)" {

        Properties @{
            DisplayName = "$($entry.DisplayName) should use an allowed SKU"
            Description = "Denies $($entry.DisplayName.ToLowerInvariant()) with a SKU that isn't in the allowed list. The list defaults to $($entry.Allowed -join ', ')."
            Category    = $entry.Category
            Version     = '1.0.0'
            Mode        = 'Indexed'
        }

        Parameter AllowedSkus @{
            Type        = 'Array'
            Default     = $entry.Allowed
            DisplayName = 'Allowed SKUs'
        }

        Resource $entry.Type {
            Require 'The SKU is allowed' {
                Field $entry.Field | Must -BeIn (Param AllowedSkus)
            }
        }

        Effect Deny
    }
}
