# A helper for require-tag.bylaw.ps1, which dot-sources this file. Build-Bylaw compiles only
# *.bylaw.ps1 files, so this one is never built on its own, and several policy files can share it.

function Add-TagRequirement {
    # The Require block for one tag. A tag with allowed values must be one of them, which also
    # requires it to exist (ADR-0004); a tag without them must only exist.
    param([Parameter(Mandatory)] [hashtable] $Tag)

    if ($Tag.AllowedValues) {
        Require "The $($Tag.Name) tag is one of the allowed values" {
            Tag $Tag.Name | Must -BeIn $Tag.AllowedValues
        }
    }
    else {
        Require "The $($Tag.Name) tag is set" {
            Tag $Tag.Name | Must -Exist
        }
    }
}
