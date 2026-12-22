# Diagnostics catalogue (ADR-0037): BYL3xxx, reported by validation, after a file has run and its
# fields have been resolved, and by the checks of initiative members against the build's policies.
# Example is the corrected code.
@{
    Range       = 'BYL3xxx'
    Title       = 'Validation'
    Description = 'Reported after a file has run and its fields have been resolved: checks of names, properties, parameters, operators, effects and Azure''s limits, and, once every file has compiled, of each initiative''s members against the policies they include.'
    Diagnostics = @(
        @{
            Code        = 'BYL3001'
            Severity    = 'Error'
            Title       = 'Invalid policy or initiative name'
            Explanation = 'The name becomes the definition''s name in Azure and its file name, so it must be 1 to 64 characters, with none of < > * % & : \ ? . + / " |, no control characters, no leading or trailing space, and not a name Windows reserves for files, such as CON.'
            Fix         = 'Rename the Policy or Initiative. Renaming a deployed definition creates a new one, so choose a name you can keep.'
            Adr         = '0010'
        }
        @{
            Code        = 'BYL3002'
            Severity    = 'Error'
            Title       = 'Missing or long DisplayName'
            Explanation = 'Every definition needs a DisplayName, the name shown in the portal, and Azure allows at most 128 characters. Some built-ins have longer ones, but Azure rejects a custom policy or initiative whose display name is over 128 (measured 2026-12-02), so ConvertTo-Bylaw reports such a built-in as BYL6013.'
            Fix         = 'Add DisplayName to Properties, or shorten it. Put the detail in Description.'
            Adr         = '0016'
        }
        @{
            Code        = 'BYL3003'
            Severity    = 'Error'
            Title       = 'Description too long'
            Explanation = 'Azure allows at most 512 characters in a definition''s description. It rejects a custom policy or initiative whose description is longer (measured 2026-12-02), though some built-ins are.'
            Fix         = 'Shorten the Description. Longer guidance can go in Metadata or in your own documentation.'
            Adr         = '0016'
        }
        @{
            Code        = 'BYL3004'
            Severity    = 'Error'
            Title       = 'Unsupported Mode'
            Explanation = 'Bylaw supports the All and Indexed modes, Microsoft.Kubernetes.Data with the Kubernetes keyword, and Microsoft.Network.Data with AddToNetworkGroup (ADR-0056). Azure allows the other resource provider modes in the built-ins, such as Microsoft.KeyVault.Data, only in built-in definitions: it rejects a custom definition in them (InvalidPolicyDefinitionMode, measured 2026-12-02), so Bylaw, which builds custom definitions, can''t use them (ADR-0051).'
            Fix         = 'Use Mode = ''All'' or ''Indexed'', ''Microsoft.Kubernetes.Data'' with Kubernetes, or ''Microsoft.Network.Data'' with AddToNetworkGroup.'
            Adr         = '0051'
        }
        @{
            Code        = 'BYL3005'
            Severity    = 'Error'
            Title       = 'Invalid Version'
            Explanation = 'A definition''s version is major.minor.patch, optionally with -preview or -deprecated, so tools and initiative members can compare versions.'
            Fix         = 'Use a version such as ''1.0.0'' or ''2.1.0-preview''.'
            Adr         = '0016'
        }
        @{
            Code        = 'BYL3006'
            Severity    = 'Error'
            Title       = 'Metadata key set elsewhere'
            Explanation = 'Metadata can''t set a key that Bylaw writes from Properties, such as version or category, deployedBy, which EPAC sets when it deploys, or generatedBy, which Bylaw writes with "provenance": true in bylaw.json (ADR-0019). A value Properties can''t take, such as preview = ''true'', a string where Properties takes $true or $false, is kept in Metadata as written.'
            Fix         = 'Set it with its own Properties key, e.g. Properties @{ Version = ''1.0.0'' }, leave deployedBy to EPAC, and turn on generatedBy with "provenance": true in bylaw.json.'
            Adr         = '0011'
        }
        @{
            Code        = 'BYL3007'
            Severity    = 'Error'
            Title       = 'Invalid or oversized metadata'
            Explanation = 'Each metadata value must have a JSON form, so no scriptblocks or other PowerShell objects. Azure limits the whole metadata, as emitted with version, category, preview and deprecated, to 65536 bytes, which it counts as two per character of its JSON: 32768 characters. Learn gives 1024 characters per value, but Azure doesn''t apply that, and built-ins such as the Guest Configuration baselines go over it (measured 2026-12-02).'
            Fix         = 'Use strings, numbers, booleans, arrays and hashtables, and keep the metadata under 32768 characters as JSON.'
        }
        @{
            Code        = 'BYL3010'
            Severity    = 'Error'
            Title       = '-Be with a list'
            Explanation = '-Be compares with one value. A list would be emitted as an equals with an array, which is never true for a single value.'
            Fix         = 'Use -BeIn for a list of values.'
            Example     = @'
Field minimumTlsVersion | Must -BeIn 'TLS1_2', 'TLS1_3'
'@
            Adr         = '0015'
        }
        @{
            Code        = 'BYL3011'
            Severity    = 'Error'
            Title       = '-BeLike with more than one *'
            Explanation = 'Azure''s like operator allows at most one * wildcard in a pattern.'
            Fix         = 'Use one *, or test the parts with several conditions, or use -Match for a fixed-length pattern.'
            Adr         = '0015'
        }
        @{
            Code        = 'BYL3012'
            Severity    = 'Warning'
            Title       = '* in -ContainText'
            Explanation = 'Azure''s contains operator has no wildcards: it looks for a * literally. That''s right when the text you''re looking for has a * in it, as in a built-in that checks for a literal *, but a * meant as a wildcard matches nothing.'
            Fix         = 'Use -BeLike for a wildcard match. Leave the * when it''s meant literally.'
            Adr         = '0015'
        }
        @{
            Code        = 'BYL3013'
            Severity    = 'Warning'
            Title       = 'Match pattern that looks like a regular expression'
            Explanation = 'Azure''s match patterns aren''t regular expressions: # is a digit, ? a letter, . any character, and everything else is literal. A pattern with ^, $, \d, [, ( or + is probably meant as a regex and won''t match what you expect.'
            Fix         = 'Rewrite the pattern with #, ? and ., or use -BeLike for a wildcard match.'
            Example     = @'
Field name | Must -Match 'st????##'
'@
            Adr         = '0015'
        }
        @{
            Code        = 'BYL3014'
            Severity    = 'Error'
            Title       = 'Text operator needs a string'
            Explanation = '-BeLike, -Match, -MatchCase, -ContainText and -ContainKey compare text, so their value must be a string.'
            Fix         = 'Quote the value, or use a String parameter.'
            Adr         = '0015'
        }
        @{
            Code        = 'BYL3016'
            Severity    = 'Error'
            Title       = 'Comparison needs a number, string or date'
            Explanation = '-BeGreaterThan, -BeGreaterOrEqual, -BeLessThan and -BeLessOrEqual compare numbers, strings or dates. Azure can''t order other values, such as booleans or arrays.'
            Fix         = 'Compare with a number, a string or a date string.'
            Adr         = '0015'
        }
        @{
            Code        = 'BYL3017'
            Severity    = 'Error'
            Title       = '-BeIn with a single value'
            Explanation = 'ResourceGroupTag is one value, so it can''t be the list -BeIn needs.'
            Fix         = 'Use -Be to compare with the tag''s value.'
            Example     = @'
Tag CostCenter | Must -Be (ResourceGroupTag CostCenter)
'@
            Adr         = '0020'
        }
        @{
            Code        = 'BYL3020'
            Severity    = 'Error'
            Title       = 'Parameter used but not declared'
            Explanation = 'A Param refers to a parameter that the Policy or Initiative doesn''t declare, so the emitted [parameters(''name'')] would fail when the policy is deployed. The message says where it is used: in a rule, an effect, a tag name, a count, a deployment or an initiative member.'
            Fix         = 'Declare the parameter with Parameter, or correct the name in Param. Names are matched as written in Parameter.'
            Example     = @'
Parameter AllowedLocations -Type Array -Metadata @{ strongType = 'location' }
Field location | Must -BeIn (Param AllowedLocations)
'@
            Adr         = '0021'
        }
        @{
            Code        = 'BYL3021'
            Severity    = 'Error'
            Title       = 'Default not in the allowed values'
            Explanation = 'A parameter''s default must be one of its allowed values, or Azure rejects the definition.'
            Fix         = 'Change the default, or add it to -AllowedValues.'
            Adr         = '0021'
        }
        @{
            Code        = 'BYL3022'
            Severity    = 'Error'
            Title       = 'Two parameters with the same JSON name'
            Explanation = 'Parameter names are emitted with a lower-case first letter, so Effect and effect, for example, would both become effect.'
            Fix         = 'Rename one of them, or give one an explicit -JsonName.'
            Adr         = '0018'
        }
        @{
            Code        = 'BYL3023'
            Severity    = 'Error'
            Title       = 'Array parameter where a single value is needed'
            Explanation = 'The operator compares with one value, but the parameter is an Array.'
            Fix         = 'Use -BeIn to test against the list, or declare the parameter as a single value.'
            Adr         = '0021'
        }
        @{
            Code        = 'BYL3024'
            Severity    = 'Error'
            Title       = '-BeIn with a parameter that isn''t an Array'
            Explanation = '-BeIn needs a list, but the parameter holds a single value.'
            Fix         = 'Declare the parameter with -Type Array, or use -Be.'
            Adr         = '0021'
        }
        @{
            Code        = 'BYL3025'
            Severity    = 'Error'
            Title       = 'Text operator with a parameter that isn''t a String'
            Explanation = '-BeLike, -Match, -MatchCase, -ContainText and -ContainKey need text, but the parameter is of another type.'
            Fix         = 'Declare the parameter as a String.'
            Adr         = '0021'
        }
        @{
            Code        = 'BYL3026'
            Severity    = 'Error'
            Title       = 'Comparison with a parameter Azure can''t order'
            Explanation = 'The comparison operators need a number, string or date, but the parameter is of another type, such as Boolean or Array.'
            Fix         = 'Declare the parameter as an Integer, Float, String or DateTime.'
            Adr         = '0021'
        }
        @{
            Code        = 'BYL3027'
            Severity    = 'Error'
            Title       = 'Default of the wrong type'
            Explanation = 'A parameter''s default must be of its type, or Azure rejects the definition: for example a list for an Array, or $true or $false for a Boolean.'
            Fix         = 'Correct the default, or the -Type.'
            Adr         = '0021'
        }
        @{
            Code        = 'BYL3028'
            Severity    = 'Error'
            Title       = 'Allowed values of the wrong type'
            Explanation = 'Every allowed value must be of the parameter''s type. The message lists the ones that aren''t.'
            Fix         = 'Correct the allowed values, or the -Type.'
            Adr         = '0021'
        }
        @{
            Code        = 'BYL3029'
            Severity    = 'Warning'
            Title       = 'Parameter never used'
            Explanation = 'A parameter is declared but no rule, effect or value uses it, or in an initiative, no member is passed it. An assignment could set it to no effect, which is usually a mistake.'
            Fix         = 'Use the parameter, or remove it.'
            Adr         = '0021'
        }
        @{
            Code        = 'BYL3030'
            Severity    = 'Error'
            Title       = 'Unsupported effect'
            Explanation = 'Effect takes Audit, Deny or Disabled; the other effects have keywords of their own. The message lists the supported effects, and says which keyword to use for an effect with details.'
            Fix         = 'Use one of the effects the message lists, or the effect''s own keyword, such as Modify or DeployIfNotExists.'
            Adr         = '0017'
        }
        @{
            Code        = 'BYL3031'
            Severity    = 'Error'
            Title       = 'Effect parameter isn''t a String'
            Explanation = 'An effect parameter holds the name of an effect, so it must be a String.'
            Fix         = 'Declare it with -Type String, or leave -Type out and give it -AllowedValues.'
            Adr         = '0017'
        }
        @{
            Code        = 'BYL3032'
            Severity    = 'Error'
            Title       = 'Effect parameter needs allowed values'
            Explanation = 'Without allowed values, an assignment could set any effect, including one the policy can''t use. Azure''s built-in policies always list them.'
            Fix         = 'Add -AllowedValues with the effects the policy supports.'
            Example     = @'
Parameter Effect -AllowedValues Audit, Deny, Disabled -Default Audit
Effect (Param Effect)
'@
            Adr         = '0017'
        }
        @{
            Code        = 'BYL3033'
            Severity    = 'Error'
            Title       = 'Effect parameter allows an unsupported effect'
            Explanation = 'One of the effect parameter''s allowed values isn''t an effect Bylaw supports for this kind of policy.'
            Fix         = 'Remove that value from -AllowedValues.'
            Adr         = '0017'
        }
        @{
            Code        = 'BYL3034'
            Severity    = 'Error'
            Title       = 'Tag name parameter isn''t a String'
            Explanation = 'A parameter used as a tag name, as in Tag (Param TagName), must hold one name, so it must be a String.'
            Fix         = 'Declare the parameter with -Type String.'
            Adr         = '0020'
        }
        @{
            Code        = 'BYL3035'
            Severity    = 'Warning'
            Title       = 'Empty allowed values'
            Explanation = 'A parameter has -AllowedValues with no values. Azure treats an empty list as no restriction, so any value is allowed, which is probably not what was meant. Bylaw doesn''t write it to the definition.'
            Fix         = 'List the values the parameter may take, or remove -AllowedValues.'
            Adr         = '0021'
        }
        @{
            Code        = 'BYL3036'
            Severity    = 'Warning'
            Title       = 'Schema on a parameter that isn''t an Object'
            Explanation = 'A parameter''s Schema is a JSON Schema that Azure checks the assigned value against. Azure documents it only for Object parameters, so on another type it may not be checked.'
            Fix         = 'Declare the parameter with -Type Object, or remove the Schema.'
            Adr         = '0021'
        }
        @{
            Code        = 'BYL3037'
            Severity    = 'Information'
            Title       = 'Parameter name starts with an acronym'
            Explanation = 'A parameter''s JSON name is its name with only the first letter lower-cased, so a name that starts with two capitals, such as VMSku, is emitted as vMSku.'
            Fix         = 'To emit the name exactly as written, set JsonName to it as well. JsonName is emitted as given, so it can also be any other name you want in the JSON, such as vmSku.'
            Example     = @'
Parameter VMSku @{ Type = 'String'; JsonName = 'VMSku' }
'@
            Adr         = '0018'
        }
        @{
            Code        = 'BYL3040'
            Severity    = 'Warning'
            Title       = 'Tags or location checked with Mode All'
            Explanation = 'With Mode All, the policy also evaluates resource types that don''t support tags or location, which are then reported as non-compliant. Azure recommends Indexed for policies on tags and location. A Resource block on resource groups or subscriptions alone isn''t warned about, since Indexed never evaluates them (BYL3043).'
            Fix         = 'Add Mode = ''Indexed'' to Properties, unless the policy is meant for resource groups or subscriptions.'
            Adr         = '0016'
        }
        @{
            Code        = 'BYL3041'
            Severity    = 'Warning'
            Title       = 'Policy has no Require block'
            Explanation = 'Without a Require, every resource that matches the resource type and When is non-compliant. When is emitted as written, not inverted as Require is, so a condition there describes the resources to flag: with Deny, When { Field sku.name | Must -BeLike ''Standard_D*'' } denies the D series, and doesn''t require it. The policy is valid, and sometimes intended, for example to deny a resource type, but usually a Require is missing. With several Resource blocks, each block is checked (ADR-0055).'
            Fix         = 'Add a Require describing a compliant resource. A When that describes what to deny can usually be written as a Require with -Not, as in the example, which also makes a resource without the field non-compliant. If the policy is as you intend, such as one that denies a resource type outright, suppress the warning with the reason: # bylaw-suppress BYL3041: denies every public IP address, by design.'
            Example     = @'
Resource 'Microsoft.Compute/virtualMachines' {
    Require 'SKU is not in the G series' {
        Field sku.name | Must -Not -BeLike 'Standard_G*'
    }
}
'@
            Adr         = '0002'
        }
        @{
            Code        = 'BYL3042'
            Severity    = 'Error'
            Title       = 'Policy with no conditions'
            Explanation = 'Resource * with no When and no Require would match every resource in scope, which is almost never intended and, with Deny, would block every deployment.'
            Fix         = 'Add a When or Require, or give the policy a resource type.'
        }
        @{
            Code        = 'BYL3043'
            Severity    = 'Error'
            Title       = 'Mode Indexed on resource groups or subscriptions'
            Explanation = 'Mode Indexed evaluates only resource types that support tags and location, and leaves out resource groups and subscriptions. A policy whose Resource is Microsoft.Resources/subscriptions/resourceGroups or Microsoft.Resources/subscriptions with Mode Indexed compiles and deploys, but never applies to anything. In a policy with several Resource blocks, the message is about the block that names only those types, which never applies.'
            Fix         = 'Use Mode = ''All'', which evaluates resource groups and subscriptions.'
            Adr         = '0016'
        }
        @{
            Code        = 'BYL3044'
            Severity    = 'Warning'
            Title       = 'Mode Indexed with a When on resource groups or subscriptions'
            Explanation = 'Mode Indexed leaves out resource groups and subscriptions. The policy names one of them among other types, in Resource or, with Resource *, in a When on type, so the policy never applies to that type, though it still applies to the others.'
            Fix         = 'Use Mode = ''All'', or move the resource group or subscription part into a policy with Mode All.'
            Adr         = '0016'
        }
        @{
            Code        = 'BYL3050'
            Severity    = 'Error'
            Title       = 'Too many field counts on one array'
            Explanation = 'Azure allows at most 5 field count expressions on the same array in a rule. Each Each and Count on that array is one.'
            Fix         = 'Combine the Each blocks for the array into one, with several statements inside.'
            Adr         = '0032'
        }
        @{
            Code        = 'BYL3051'
            Severity    = 'Error'
            Title       = 'Rule too large'
            Explanation = 'Azure allows at most 4096 condition expressions in a rule''s if. This usually comes from a loop that generates many requirements.'
            Fix         = 'Split the policy into several, for example one per group of settings, and put them in an initiative.'
        }
        @{
            Code        = 'BYL3052'
            Severity    = 'Error'
            Title       = 'Too many value counts'
            Explanation = 'Azure allows at most 10 value counts (Count -Value) in a rule.'
            Fix         = 'Combine counts over the same list, or split the policy.'
            Adr         = '0032'
        }
        @{
            Code        = 'BYL3053'
            Severity    = 'Error'
            Title       = 'Value count iterates too many times'
            Explanation = 'Azure allows a value count at most 100 iterations, with nested counts multiplied. A literal list that long, or nested lists that multiply to it, exceeds that.'
            Fix         = 'Count a shorter list, or pass the list as a parameter, which Azure evaluates at assignment time.'
            Adr         = '0032'
        }
        @{
            Code        = 'BYL3054'
            Severity    = 'Error'
            Title       = 'IP filtering with an effect Azure doesn''t allow'
            Explanation = 'The rule uses requestContext().clientIpAddress (IP filtering, in preview). Azure rejects such a definition (InvalidClientIpAddressExpression) unless its effect is Deny, DenyAction or AuditAction, or, for an effect parameter, unless every allowed value is one of those or Disabled. A literal Disabled is rejected too. Azure matches the expression as text, ignoring case, wherever it is in the rule (measured 2026-12-02).'
            Fix         = 'Use Effect Deny, or DenyAction. For an effect parameter, allow only Deny and Disabled, or DenyAction, AuditAction and Disabled.'
            Example     = @'
Parameter Effect -AllowedValues Deny, Disabled -Default Deny
'@
            Adr         = '0017'
        }
        @{
            Code        = 'BYL3060'
            Severity    = 'Error'
            Title       = 'Role not found'
            Explanation = 'A -Role name isn''t a built-in role in the role map, so Bylaw can''t turn it into a role definition ID. The message suggests the closest name.'
            Fix         = 'Correct the role name, give a custom role by its GUID or full role definition ID, or refresh the role map with Update-BylawRoleCache.'
            Adr         = '0022'
        }
        @{
            Code        = 'BYL3061'
            Severity    = 'Error'
            Title       = 'Role given twice'
            Explanation = 'Two -Role values resolve to the same role, for example its name and its GUID.'
            Fix         = 'Give each role once.'
            Adr         = '0022'
        }
        @{
            Code        = 'BYL3062'
            Severity    = 'Error'
            Title       = 'Modify effect parameter allows an effect Modify can''t use'
            Explanation = 'The effect parameter of a Modify policy can allow Modify, Audit and Disabled. Another effect with details, such as Append, would find details it can''t read. Deny is reported as BYL3076, a warning.'
            Fix         = 'Remove the other values from -AllowedValues.'
            Example     = @'
Parameter Effect -AllowedValues Modify, Audit, Disabled -Default Modify
'@
            Adr         = '0024'
        }
        @{
            Code        = 'BYL3063'
            Severity    = 'Error'
            Title       = 'Remove on something other than a tag'
            Explanation = 'Azure''s Modify can only remove tags.'
            Fix         = 'Use AddOrReplace to change the field instead.'
            Adr         = '0024'
        }
        @{
            Code        = 'BYL3064'
            Severity    = 'Error'
            Title       = 'Field Modify can''t change'
            Explanation = 'Modify can change tags, identity.type and aliases that Azure marks as modifiable. The field is none of those, according to the alias snapshot.'
            Fix         = 'Change a modifiable alias instead, use Append to add the value on create, or use DeployIfNotExists.'
            Adr         = '0024'
        }
        @{
            Code        = 'BYL3065'
            Severity    = 'Error'
            Title       = 'identity.type on an unsupported type'
            Explanation = 'Azure''s Modify can only change identity.type on virtual machines and virtual machine scale sets, and skips the operation on other types, so the policy would do nothing.'
            Fix         = 'Scope the policy to Microsoft.Compute/virtualMachines or virtualMachineScaleSets, or remove the operation.'
            Adr         = '0024'
        }
        @{
            Code        = 'BYL3066'
            Severity    = 'Error'
            Title       = 'Modify on nested array elements'
            Explanation = 'Learn documents Modify on one array level, x[*] or x[*].property, not on arrays inside array elements.'
            Fix         = 'Modify the outer array''s elements, or the whole array alias with the complete value.'
            Adr         = '0024'
        }
        @{
            Code        = 'BYL3067'
            Severity    = 'Error'
            Title       = 'Field changed twice'
            Explanation = 'Two Modify operations change the same field, and Azure would apply them in an order you can''t rely on.'
            Fix         = 'Use one operation per field.'
            Adr         = '0024'
        }
        @{
            Code        = 'BYL3068'
            Severity    = 'Error'
            Title       = 'Unsupported function in -Condition'
            Explanation = 'A Modify operation''s condition can''t use the field(), resourceGroup() or subscription() functions, which Azure doesn''t support there.'
            Fix         = 'Use other policy functions, such as parameters() or requestContext(), or move the condition into When.'
            Adr         = '0024'
        }
        @{
            Code        = 'BYL3069'
            Severity    = 'Warning'
            Title       = 'Tag modified with Mode All'
            Explanation = 'Azure recommends Mode = ''Indexed'' for Modify policies on tags, so resource types that don''t support tags aren''t evaluated. The exception is a policy on resource groups or subscriptions, which Indexed never evaluates (BYL3043), so it isn''t warned about.'
            Fix         = 'Add Mode = ''Indexed'' to Properties, unless the policy targets resource groups or subscriptions.'
            Adr         = '0024'
        }
        @{
            Code        = 'BYL3070'
            Severity    = 'Warning'
            Title       = 'Modified field not checked'
            Explanation = 'Modify changes the field, but no Require checks it. Azure only remediates non-compliant resources, so the change would never be triggered by that field, and a remediated resource could still be non-compliant.'
            Fix         = 'Add a Require that checks the field has the value Modify sets.'
            Example     = @'
Modify -Role 'Tag Contributor' {
    Tag Environment | AddOrReplace 'Production'
}
Resource * {
    Require 'Environment is Production' {
        Tag Environment | Must -Be 'Production'
    }
}
'@
            Adr         = '0024'
        }
        @{
            Code        = 'BYL3071'
            Severity    = 'Warning'
            Title       = 'Alias modified without -ConflictEffect Audit'
            Explanation = 'An alias can be modifiable in some API versions and not others. Azure recommends -ConflictEffect Audit when Modify changes aliases, so requests using other API versions are audited rather than denied.'
            Fix         = 'Add -ConflictEffect Audit to Modify.'
            Adr         = '0024'
        }
        @{
            Code        = 'BYL3072'
            Severity    = 'Error'
            Title       = 'Effect parameter allows an effect the policy can''t use'
            Explanation = 'The effect parameter of an Append, DenyAction, Manual, AuditIfNotExists or DeployIfNotExists policy allows an effect that kind of policy can''t use, such as DeployIfNotExists on an AuditIfNotExists policy, whose details have no deployment, or a name that isn''t an Azure effect. The message lists the ones it can. Audit and Deny are reported as BYL3076, a warning, except on a Kubernetes or AddToNetworkGroup policy, whose modes don''t support them (ADR-0051, ADR-0056).'
            Fix         = 'Remove the other values from -AllowedValues.'
            Adr         = '0017'
        }
        @{
            Code        = 'BYL3073'
            Severity    = 'Error'
            Title       = '-CascadeBehavior needs Mode Indexed'
            Explanation = 'Azure only supports DenyAction''s cascade behavior in policies with Mode = ''Indexed''.'
            Fix         = 'Add Mode = ''Indexed'' to Properties, or remove -CascadeBehavior.'
            Adr         = '0017'
        }
        @{
            Code        = 'BYL3074'
            Severity    = 'Warning'
            Title       = 'DenyAction on a type it never applies to'
            Explanation = 'Azure''s denyAction never applies to some resource types: policy assignments, deny assignments, blueprint assignments, deployment stacks, subscriptions and locks. A DenyAction policy on one of them has no effect.'
            Fix         = 'Scope the policy to the resources you want to protect.'
            Adr         = '0017'
        }
        @{
            Code        = 'BYL3075'
            Severity    = 'Warning'
            Title       = 'Modify on array elements is in preview'
            Explanation = 'Learn documents Modify''s add and addOrReplace on array elements, x[*] and x[*].property, as in preview. Add on x[*] adds a member; AddOrReplace on x[*] removes every existing member first, then adds this one; on x[*].property, either sets the property in every member.'
            Fix         = 'Check the behaviour on a test resource. To keep the existing members, use Add rather than AddOrReplace on x[*].'
            Adr         = '0024'
        }
        @{
            Code        = 'BYL3076'
            Severity    = 'Warning'
            Title       = 'Effect parameter allows Audit or Deny on a policy with details'
            Explanation = 'The effect parameter of a Modify, Append, AuditIfNotExists, DeployIfNotExists, DenyAction or Manual policy allows Audit or Deny. Azure accepts it: those effects read nothing from details, so an assignment that chooses one audits or denies every resource that matches the policy rule''s if, without the details'' existence condition, operations or actions. Some built-ins do this on purpose, such as Audit on an AuditIfNotExists policy. Bylaw compiles it as written.'
            Fix         = 'Remove Audit or Deny from -AllowedValues, unless an assignment should audit or deny everything the policy applies to.'
            Example     = @'
Parameter Effect -AllowedValues AuditIfNotExists, Disabled -Default AuditIfNotExists
'@
            Adr         = '0017'
        }
        @{
            Code    = 'BYL3077'
            Title   = 'Effect parameter allows AuditAction'
            Retired = '2026-12-02'
            Reason  = 'A DenyAction policy''s effect parameter that allowed AuditAction was a warning until a sandbox run showed that Azure checks AuditAction as it checks DenyAction, and that an assignment with it lets the action through and logs it as a policy audit event. DenyAction''s effect parameter may now allow it, so nothing is reported.'
            Adr     = '0017'
        }
        @{
            Code        = 'BYL3080'
            Severity    = 'Error'
            Title       = 'Append on nested array elements'
            Explanation = 'Learn documents Append on one array level: x[*] adds an element to the array, and x[*].property adds the property to every element. It doesn''t document arrays inside array elements, such as x[*].y[*].'
            Fix         = 'Add to the outer array''s elements, with each element as a hashtable, or add the whole array.'
            Example     = @'
Append {
    Field 'networkAcls.ipRules[*]' | Add @{ value = '203.0.113.0/24'; action = 'Allow' }
}
'@
            Adr         = '0029'
        }
        @{
            Code        = 'BYL3081'
            Severity    = 'Error'
            Title       = 'Field added twice'
            Explanation = 'Two Add operations add to the same field.'
            Fix         = 'Use one Add per field. To add several array elements, add an array.'
            Adr         = '0029'
        }
        @{
            Code        = 'BYL3082'
            Severity    = 'Warning'
            Title       = 'Tag added with Append'
            Explanation = 'Azure recommends Modify for tags: it can also remediate existing resources, and Append can''t.'
            Fix         = 'Use Modify -Role ''Tag Contributor'' { Tag ... | Add ... } instead.'
            Adr         = '0029'
        }
        @{
            Code        = 'BYL3083'
            Severity    = 'Warning'
            Title       = 'Appended field not checked'
            Explanation = 'Append adds the field, but no Require checks it, so existing resources are reported as non-compliant whatever their value.'
            Fix         = 'Add a Require that checks the field has the value Append adds.'
            Adr         = '0029'
        }
        @{
            Code        = 'BYL3090'
            Severity    = 'Warning'
            Title       = 'IfNotExists on the resource itself needs its name'
            Explanation = 'When -Type is the Resource type, Learn requires -Name to be the evaluated resource''s own name. Azure accepts other names, or none, but then the existence check may find a different resource of the same type.'
            Fix         = 'Use -Name (Arm "[field(''name'')]"), or (Arm "[field(''fullName'')]") for a child resource.'
            Adr         = '0030'
        }
        @{
            Code        = 'BYL3091'
            Severity    = 'Information'
            Title       = 'AuditIfNotExists on the resource itself'
            Explanation = 'AuditIfNotExists checks the resource being evaluated, not a related one. Learn suggests the Audit effect for this, which is simpler and evaluated straight away.'
            Fix         = 'Use Effect Audit, with the existence condition as a Require block.'
            Adr         = '0030'
        }
        @{
            Code        = 'BYL3092'
            Severity    = 'Warning'
            Title       = 'Option ignored for a child resource'
            Explanation = 'The related type is a child of the Resource type, and Azure only looks for child resources under the evaluated resource, so -ResourceGroupName or -ExistenceScope has no effect.'
            Fix         = 'Remove the option.'
            Adr         = '0030'
        }
        @{
            Code        = 'BYL3093'
            Severity    = 'Error'
            Title       = 'Value passed to a template parameter that doesn''t exist'
            Explanation = 'Deployment -Parameters passes a name the template doesn''t declare, so the deployment would fail when a remediation task runs. The message lists the template''s parameters.'
            Fix         = 'Correct the name, or add the parameter to the template.'
            Adr         = '0031'
        }
        @{
            Code        = 'BYL3094'
            Severity    = 'Error'
            Title       = 'Required template parameter not passed'
            Explanation = 'The template has a parameter with no defaultValue, and Deployment doesn''t pass it, so the deployment would fail.'
            Fix         = 'Pass it in -Parameters, or give it a defaultValue in the template.'
            Adr         = '0031'
        }
        @{
            Code        = 'BYL3095'
            Severity    = 'Error'
            Title       = '-EvaluationDelay parameter with values Azure doesn''t accept'
            Explanation = 'A parameter passed to -EvaluationDelay is emitted as [parameters(''...'')], so its value must be an evaluation delay: a String whose default and allowed values are AfterProvisioning, AfterProvisioningSuccess, AfterProvisioningFailure, or an ISO 8601 duration from 0 to 360 minutes.'
            Fix         = 'Declare the parameter as a String, and fix its -Default and -AllowedValues.'
            Example     = @'
Parameter EvaluationDelay -Default PT10M
DeployIfNotExists 'Microsoft.Network/privateEndpoints/privateDnsZoneGroups' -Role 'Network Contributor' -EvaluationDelay (Param EvaluationDelay) { ... }
'@
            Adr         = '0030'
        }
        @{
            Code        = 'BYL3096'
            Severity    = 'Information'
            Title       = 'AuditIfNotExists with roles'
            Explanation = 'AuditIfNotExists only audits, so Azure doesn''t use the roles it is given: roles are for the managed identity that DeployIfNotExists and Modify use to change resources. Azure accepts them, and some built-in policies, such as AADDisableLocalAuth_Linux_AINE, have them, so ConvertTo-Bylaw keeps them.'
            Fix         = 'Remove -Role, unless the definition must match one that has roleDefinitionIds.'
            Adr         = '0030'
        }
        @{
            Code        = 'BYL3100'
            Severity    = 'Error'
            Title       = 'Count compared with something other than a whole number'
            Explanation = 'A count is a whole number, so it is compared with whole numbers: a literal, an Integer parameter, an Array parameter for -BeIn, or Arm.'
            Fix         = 'Compare with a number, or declare the parameter as an Integer.'
            Example     = @'
Count securityRules[*] | Must -BeLessOrEqual (Param MaxRules)
'@
            Adr         = '0032'
        }
        @{
            Code        = 'BYL3101'
            Severity    = 'Error'
            Title       = 'Count -Value with a parameter that isn''t an Array'
            Explanation = 'A value count goes through the members of a list, so its parameter must be an Array.'
            Fix         = 'Declare the parameter with -Type Array.'
            Adr         = '0032'
        }
        @{
            Code        = 'BYL3110'
            Severity    = 'Error'
            Title       = 'Reference ID used twice'
            Explanation = 'Each member of an initiative needs its own reference ID, ignoring case. A policy can be a member more than once, with different reference IDs.'
            Fix         = 'Give each member its own -ReferenceId.'
            Example     = @'
PolicyDefinition 'tags-inherit-from-resource-group' -ReferenceId 'inherit-cost-center' -Parameters @{ tagName = 'CostCenter' }
PolicyDefinition 'tags-inherit-from-resource-group' -ReferenceId 'inherit-owner' -Parameters @{ tagName = 'Owner' }
'@
            Adr         = '0033'
        }
        @{
            Code        = 'BYL3111'
            Severity    = 'Error'
            Title       = 'Invalid PolicyDefinition -Id'
            Explanation = '-Id must be a policy definition ID: /providers/Microsoft.Authorization/policyDefinitions/<name>, optionally after a management group or subscription, or a built-in policy''s GUID on its own. An initiative can''t include another initiative.'
            Fix         = 'Correct the ID. To use an initiative''s policies, include them one by one.'
            Adr         = '0033'
        }
        @{
            Code        = 'BYL3112'
            Severity    = 'Error'
            Title       = 'Definition group declared twice'
            Explanation = 'Each DefinitionGroup name can be declared once in an initiative.'
            Fix         = 'Remove the second declaration, or rename it.'
            Adr         = '0033'
        }
        @{
            Code        = 'BYL3113'
            Severity    = 'Error'
            Title       = 'Member in an undeclared group'
            Explanation = 'A PolicyDefinition -Group names a group that no DefinitionGroup declares, which Azure rejects.'
            Fix         = 'Declare the group with DefinitionGroup, or correct the name.'
            Adr         = '0033'
        }
        @{
            Code        = 'BYL3114'
            Severity    = 'Information'
            Title       = 'Definition group with no members'
            Explanation = 'One or more DefinitionGroups aren''t used by any PolicyDefinition -Group. Azure allows this, and regulatory compliance initiatives rely on it: they declare a group for each control of a standard, including controls no policy checks, so those still show in the compliance view. It can also be a mistake, such as a misspelt -Group on the member that belongs to it. One warning lists them all, at the first.'
            Fix         = 'If the groups are controls no policy checks, leave them. Otherwise add each group to the members that belong to it, or remove it.'
            Adr         = '0033'
        }
        @{
            Code        = 'BYL3115'
            Severity    = 'Error'
            Title       = 'Initiative too large'
            Explanation = 'Azure allows an initiative at most 1000 members and 400 parameters.'
            Fix         = 'Split the initiative into several.'
            Adr         = '0033'
        }
        @{
            Code    = 'BYL3116'
            Title   = '-Version fixes the patch'
            Retired = '2026-12-01'
            Reason  = 'PolicyDefinition -Version with a fixed patch, such as 1.0.3, was a warning. A sandbox run showed Azure rejects one on an initiative member, so it is now part of BYL1053, an error. It was never released.'
            Adr     = '0033'
        }
        @{
            Code        = 'BYL3120'
            Severity    = 'Error'
            Title       = 'Member policy not in the build'
            Explanation = 'A PolicyDefinition by name must be a policy in this build, so its parameters can be checked and EPAC can resolve it. The message suggests the closest name. Test-Bylaw -Partial, which checks part of a project, leaves it out, since the rest of the project isn''t checked (ADR-0061).'
            Fix         = 'Correct the name, add the policy to the build, or include a policy defined elsewhere with PolicyDefinition -Id.'
            Adr         = '0034'
        }
        @{
            Code        = 'BYL3121'
            Severity    = 'Error'
            Title       = 'Value passed to a parameter the policy doesn''t have'
            Explanation = 'A member''s -Parameters passes a name that isn''t one of the policy''s parameters, as the policy is emitted. The message lists them.'
            Fix         = 'Use the parameter''s JSON name, which starts with a lower-case letter, e.g. effect, or remove the value.'
            Adr         = '0034'
        }
        @{
            Code        = 'BYL3122'
            Severity    = 'Error'
            Title       = 'Required policy parameter not passed'
            Explanation = 'The policy has a parameter with no default, and the member doesn''t pass it, so an assignment of the initiative would fail.'
            Fix         = 'Pass it in -Parameters, as a value or an initiative parameter, or give it a default in the policy.'
            Adr         = '0034'
        }
        @{
            Code        = 'BYL3123'
            Severity    = 'Error'
            Title       = 'Passed value doesn''t fit the parameter'
            Explanation = 'A literal passed to a member is of the wrong type for the policy''s parameter, or isn''t one of its allowed values.'
            Fix         = 'Pass a value of the parameter''s type, from its allowed values.'
            Adr         = '0034'
        }
        @{
            Code        = 'BYL3124'
            Severity    = 'Error'
            Title       = 'Initiative parameter of the wrong type'
            Explanation = 'An initiative parameter passed to a member is of a different type from the policy''s parameter.'
            Fix         = 'Declare the initiative parameter with the same type as the policy''s.'
            Adr         = '0034'
        }
        @{
            Code        = 'BYL3125'
            Severity    = 'Error'
            Title       = 'Initiative parameter allows values the policy doesn''t'
            Explanation = 'An initiative parameter passed to a member has a default, or allowed values, that the policy''s parameter doesn''t allow, so an assignment could pass a value the policy rejects.'
            Fix         = 'Limit the initiative parameter''s -AllowedValues and default to values the policy allows.'
            Adr         = '0034'
        }
        @{
            Code        = 'BYL3126'
            Severity    = 'Error'
            Title       = '-Version doesn''t match the policy'
            Explanation = 'A member''s -Version asks for a version the policy in this build isn''t, or the policy has no Version, so the assignment would use a version this build doesn''t produce.'
            Fix         = 'Make -Version match the policy''s Version, e.g. ''1.*.*'' for 1.2.0, or remove it.'
            Adr         = '0034'
        }
        @{
            Code        = 'BYL3127'
            Severity    = 'Warning'
            Title       = 'Member name differs from the policy''s in case'
            Explanation = 'Azure ignores case in names, but tools such as EPAC may match them exactly, and the member is emitted as written.'
            Fix         = 'Write the name exactly as the Policy declares it.'
            Adr         = '0034'
        }
        @{
            Code        = 'BYL3128'
            Severity    = 'Warning'
            Title       = 'Initiative parameter allows any value'
            Explanation = 'An initiative parameter with no allowed values is passed to a policy parameter that has some, so an assignment could pass a value the policy rejects.'
            Fix         = 'Give the initiative parameter -AllowedValues within the policy''s.'
            Adr         = '0034'
        }
        @{
            Code        = 'BYL3129'
            Severity    = 'Warning'
            Title       = '-Version on a member from the build'
            Explanation = 'Azure matches definitionVersion against a definition''s top-level version property, which Bylaw emits only from PolicyVersion, in plain JSON: Version goes to metadata.version. Azure gives a definition without one version 1.0.0, so a pin such as 1.2.* may not select the version you expect.'
            Fix         = 'Remove -Version from members in this build, unless the pin is 1.*.*, or give the policy a PolicyVersion and build with -Format PlainJson.'
            Adr         = '0034'
        }
        @{
            Code        = 'BYL3130'
            Severity    = 'Error'
            Title       = 'Invalid Param -Length'
            Explanation = 'Param -Length is Azure''s length() of a parameter, which takes an Array, String or Object, and it is a whole number, so it is tested with -Be or a comparison.'
            Fix         = 'Use -Length on an Array, String or Object parameter, and compare it with -Be, -BeIn or a comparison operator.'
            Example     = @'
Count -Value (Param NamePatterns) -Name pattern -Where { Field name | Must -BeLike (Current pattern) } | Must -Be (Param NamePatterns -Length)
'@
            Adr         = '0020'
        }
        @{
            Code        = 'BYL3131'
            Severity    = 'Warning'
            Title       = 'Built-in member not in the snapshot'
            Explanation = 'A PolicyDefinition -Id names a built-in policy, at /providers/Microsoft.Authorization/policyDefinitions/ with no scope, that isn''t in Bylaw''s snapshot of the public cloud''s built-in policies (ADR-0058), so its parameters and version aren''t checked. Either the ID is wrong, or the policy is newer than the snapshot, or it is only in another cloud, such as Azure Government. It''s a warning, not an error, because the snapshot is some weeks old.'
            Fix         = 'Check the ID against the built-in in the portal or with Get-AzPolicyDefinition -Name <guid>. If it is right, a later release''s snapshot will know it; suppress the warning until then, or for another cloud''s built-ins.'
            Adr         = '0058'
        }
        @{
            Code        = 'BYL3132'
            Severity    = 'Warning'
            Title       = 'Deprecated built-in member'
            Explanation = 'A PolicyDefinition -Id includes a built-in policy that Microsoft has deprecated: it is no longer maintained, and may be removed. Its display name usually starts [Deprecated]: and often names the policy that replaces it.'
            Fix         = 'Include the policy that replaces it, or remove the member.'
            Adr         = '0058'
        }
        @{
            Code        = 'BYL3133'
            Severity    = 'Information'
            Title       = 'Preview built-in member'
            Explanation = 'A PolicyDefinition -Id includes a built-in policy in preview. Preview policies can change, or be withdrawn, before they are generally available.'
            Fix         = 'Nothing, if the preview is what you want. Check the policy''s changes when Bylaw''s snapshot moves.'
            Adr         = '0058'
        }
        @{
            Code        = 'BYL3134'
            Severity    = 'Warning'
            Title       = 'Member doesn''t fit the built-in policy'
            Explanation = 'A PolicyDefinition -Id includes a built-in policy, and Bylaw''s snapshot of the built-in policies (ADR-0058) says Azure would reject the member: it passes a name that isn''t one of the policy''s parameters, leaves out one without a default, passes a value of the wrong type or one the parameter doesn''t allow, or asks for a -Version that matches none of the versions Azure keeps. The message says which. A member from the build gets these checks as errors (BYL3121 to BYL3126). For a built-in they are a warning, because the snapshot can be older than the policy, and an error couldn''t be suppressed until a release brought a newer one; -WarningsAsErrors fails the build on them. A member pinned to an older version than the snapshot''s isn''t checked for parameters: the snapshot has the latest version''s only.'
            Fix         = 'Correct the member as the message says. If the built-in has changed since the snapshot, suppress the warning on that member until a newer release.'
            Adr         = '0058'
        }
        @{
            Code        = 'BYL3140'
            Severity    = 'Warning'
            Title       = 'substring() without a length check'
            Explanation = 'An expression takes substring() of a value that isn''t a literal, such as a field or a parameter. substring() fails when the value is shorter than the range, and Learn says a failed evaluation is an implicit deny, so every request with a shorter value is blocked, whether the policy meant to block it or not. A substring() inside an if() whose test uses length() is taken to be guarded. Follows azure-policy-linter''s unguarded-substring-function.'
            Fix         = 'Check the length first, and use the whole value when it''s shorter.'
            Example     = @'
Arm "[if(greaterOrEquals(length(field('name')), 3), substring(field('name'), 0, 3), field('name'))]" | Must -Be 'abc'
'@
            Adr         = '0053'
        }
        @{
            Code        = 'BYL3141'
            Severity    = 'Warning'
            Title       = 'Compared value is only tryGet()'
            Explanation = 'The value a field or expression is compared with is a tryGet() call and nothing else. tryGet() is null when the property is missing, comparing with null fails evaluation, and a failed evaluation denies the request. tryGet() as the subject of a value condition isn''t reported: the equality and text operators, such as equals, in, like and contains, treat a null subject as an empty string. Follows azure-policy-linter''s unguarded-tryget-operator-value.'
            Fix         = 'Give it a fallback with coalesce(), one no real value matches.'
            Example     = @'
Field name | Must -Be (Arm "[coalesce(tryGet(field('tags'), 'owner'), '')]")
'@
            Adr         = '0053'
        }
        @{
            Code        = 'BYL3142'
            Severity    = 'Warning'
            Title       = 'Identity claim read directly'
            Explanation = 'An expression reads a claim of requestContext().identity directly, as requestContext().identity.appid or requestContext().identity[''...'']. A claim isn''t in every token, reading a missing one fails evaluation, and a failed evaluation denies the request. Follows azure-policy-linter''s unguarded-request-context-identity-access.'
            Fix         = 'Read it with tryGet(), which is null for a missing claim, and coalesce() for a fallback.'
            Example     = @'
Arm "[coalesce(tryGet(requestContext().identity, 'appid'), '')]" | Must -BeIn (Param AllowedClientAppIds)
'@
            Adr         = '0053'
        }
        @{
            Code        = 'BYL3143'
            Severity    = 'Warning'
            Title       = 'VM OS type tested on creation'
            Explanation = 'The rule tests Microsoft.Compute/virtualMachines/storageProfile.osDisk.osType, which Azure sets only after the VM is created. A request to create a VM doesn''t have it, so an Audit, Deny, Append or Modify policy that depends on it doesn''t act on new VMs as intended. Compliance of existing VMs is right. AuditIfNotExists and DeployIfNotExists evaluate after creation, so they aren''t reported. Follows azure-policy-linter''s vm-os-type-field-alias.'
            Fix         = 'Identify the OS from the request: osProfile.linuxConfiguration or osProfile.windowsConfiguration exists, or the image, with Microsoft.Compute/imagePublisher, imageOffer, imageSku or imageId.'
            Example     = @'
When { Field osProfile.linuxConfiguration | Must -Exist }
'@
            Adr         = '0053'
        }
        @{
            Code        = 'BYL3144'
            Severity    = 'Warning'
            Title       = 'siteConfig setting required without -IfPresent'
            Explanation = 'A Require statement checks an App Service siteConfig setting, Microsoft.Web/sites/siteConfig.* or its slots equivalent, so a missing value is a violation (ADR-0004). Azure returns some siteConfig settings as null when it reads an app, and a request can leave a setting out without changing it, so the policy reports or blocks apps whose setting is in fact compliant. Follows azure-policy-linter''s app-service-config-field-alias.'
            Fix         = 'Add -IfPresent, so only a value that is set is checked, and check the setting through Microsoft.Web/sites/config too, which reports it reliably.'
            Example     = @'
Field siteConfig.ftpsState | Must -BeIn 'FtpsOnly', 'Disabled' -IfPresent
'@
            Adr         = '0053'
        }
        @{
            Code        = 'BYL3145'
            Severity    = 'Warning'
            Title       = 'NSG security rules checked one way only'
            Explanation = 'A security rule can be created or changed in a network security group''s securityRules property, which Azure evaluates against Microsoft.Network/networkSecurityGroups, or on its own, as a Microsoft.Network/networkSecurityGroups/securityRules resource, which it evaluates only against that type. The policy checks one of the two, and no policy in the build checks the other, so rules made the other way aren''t checked. It is checked across the build, so a policy whose partner is in another file isn''t reported. A count of the rules alone, with no condition on them, is about the group and isn''t reported. Follows azure-policy-linter''s nsg-security-rule-parent-only-enforcement and nsg-security-rule-child-only-enforcement. Test-Bylaw -Partial, which checks part of a project, leaves it out, since the rest of the project isn''t checked (ADR-0061).'
            Fix         = 'Add a policy for the other type, as the network-deny-inbound-from-internet example does.'
            Adr         = '0053'
        }
        @{
            Code        = 'BYL3146'
            Severity    = 'Warning'
            Title       = 'App Service setting checked one way only'
            Explanation = 'An App Service setting can be changed in the app''s siteConfig, which Azure evaluates against Microsoft.Web/sites, or through the app''s Microsoft.Web/sites/config resource, which it evaluates only against that type. The same goes for slots. The policy checks the setting one way, and no policy in the build checks the same setting the other way. Only settings with an alias both ways are reported. It is checked across the build, so a policy whose partner is in another file isn''t reported. Follows azure-policy-linter''s app-service-config-field-alias. Test-Bylaw -Partial, which checks part of a project, leaves it out, since the rest of the project isn''t checked (ADR-0061).'
            Fix         = 'Add a policy for the other type that checks the same setting: siteConfig.<setting> with -IfPresent on Microsoft.Web/sites, or <setting> on Microsoft.Web/sites/config.'
            Adr         = '0053'
        }
        @{
            Code        = 'BYL3150'
            Severity    = 'Information'
            Title       = 'Description repeats the display name'
            Explanation = 'The description is the display name again, ignoring case and surrounding spaces. The portal shows both, so the description is the place to say what the policy checks and why. Information, so it is shown only with -InformationAction Continue. Follows azure-policy-linter''s description-duplicates-display-name.'
            Fix         = 'Describe what the policy checks and why, or leave Description out.'
            Adr         = '0053'
        }
        @{
            Code        = 'BYL3151'
            Severity    = 'Information'
            Title       = 'type compared with a broad operator'
            Explanation = 'The type field is compared with like, match or contains, or their negations. They match by pattern or text, so they can match resource types you didn''t mean: contains ''virtualMachines'' matches Microsoft.Compute/virtualMachines/extensions too, and like ''Microsoft.Compute/*'' every Compute type. That can be what''s meant, with Resource *, so it is Information. Follows azure-policy-linter''s broad-type-matching-operator.'
            Fix         = 'Use -Be for one type, or -BeIn with a list.'
            Example     = @'
When { Field type | Must -BeIn 'Microsoft.Compute/virtualMachines', 'Microsoft.Compute/virtualMachineScaleSets' }
'@
            Adr         = '0053'
        }
        @{
            Code        = 'BYL3152'
            Severity    = 'Information'
            Title       = 'Logical function in a value condition'
            Explanation = 'A value condition''s expression is and(), or() or not() of other checks. Compliance details then show only its result, not which check failed. if() isn''t reported: it is how an expression avoids a failed evaluation, as BYL3140 suggests. Follows azure-policy-linter''s logical-functions-in-value-conditions.'
            Fix         = 'Write each check as its own statement, combined with AllOf or AnyOf, or negated with -Not, unless the function is needed to avoid a failed evaluation.'
            Adr         = '0053'
        }
        @{
            Code        = 'BYL3153'
            Severity    = 'Information'
            Title       = 'length() of an array alias'
            Explanation = 'An expression is length() of an array alias, as a value condition, or as what a count of the same array is compared with. Count says the first directly, and a count compared with its array''s own length is "every element" or "none", which Each, or a count of the elements that don''t match compared with 0, says directly. Follows azure-policy-linter''s length-function-on-array-alias and count-less-than-array-length.'
            Fix         = 'Use Count path[*], with -Where for the elements to count, or Each.'
            Example     = @'
Count securityRules[*] | Must -BeLessOrEqual 10
'@
            Adr         = '0053'
        }
        @{
            Code        = 'BYL3160'
            Severity    = 'Error'
            Title       = 'Kubernetes without its mode, or its mode without Kubernetes'
            Explanation = 'Mode = ''Microsoft.Kubernetes.Data'' and the Kubernetes keyword go together. The mode evaluates what runs in a cluster, which only a constraint template or mutation describes, and the keyword''s details mean nothing in another mode (ADR-0051).'
            Fix         = 'With Kubernetes, set Mode = ''Microsoft.Kubernetes.Data'' in Properties. With that mode, use Kubernetes in place of Effect.'
            Adr         = '0051'
        }
        @{
            Code    = 'BYL3161'
            Title   = 'Resource with several types'
            Retired = '2026-12-03'
            Reason  = 'Resource took several types only under Mode = ''Microsoft.Kubernetes.Data''. Since ADR-0055, any policy can name several types, so it is no longer an error.'
            Adr     = '0055'
        }
        @{
            Code        = 'BYL3162'
            Severity    = 'Error'
            Title       = 'Invalid Resource for a Kubernetes policy'
            Explanation = 'Under Mode = ''Microsoft.Kubernetes.Data'', one Resource names the clusters the policy applies to, Microsoft.ContainerService/managedClusters, Microsoft.Kubernetes/connectedClusters or both, and has no block: the constraint template decides what complies, and Kubernetes -Kinds, -Namespaces and -LabelSelector what it applies to (ADR-0051).'
            Fix         = 'Name one or both cluster types in one Resource, and leave out the block.'
            Example     = @'
Resource 'Microsoft.ContainerService/managedClusters', 'Microsoft.Kubernetes/connectedClusters'
'@
            Adr         = '0051'
        }
        @{
            Code        = 'BYL3163'
            Severity    = 'Error'
            Title       = 'AddToNetworkGroup without its mode, or the mode without it'
            Explanation = 'Mode = ''Microsoft.Network.Data'' and AddToNetworkGroup go together. Azure allows the addToNetworkGroup effect in no other mode, and only addToNetworkGroup and Disabled in this one, measured in a sandbox (ADR-0056).'
            Fix         = 'With AddToNetworkGroup, set Mode = ''Microsoft.Network.Data'' in Properties. With that mode, use AddToNetworkGroup in place of Effect.'
            Adr         = '0056'
        }
        @{
            Code        = 'BYL3164'
            Severity    = 'Error'
            Title       = 'Field Microsoft.Network.Data doesn''t allow'
            Explanation = 'Under Mode = ''Microsoft.Network.Data'', a rule can test only id, name, type, location and tags. Azure rejects every alias, and fields such as kind and fullName, when the definition is created, measured in a sandbox (ADR-0056).'
            Fix         = 'Select the virtual networks by id, name, location or tags, or by a value condition such as resourceGroup().name.'
            Example     = @'
When {
    Field name | Must -BeLike 'vnet-prod-*'
    Tag Environment | Must -Be 'Production'
}
'@
            Adr         = '0056'
        }
        @{
            Code        = 'BYL3165'
            Severity    = 'Error'
            Title       = 'Require under Microsoft.Network.Data'
            Explanation = 'An AddToNetworkGroup policy adds the virtual networks its rule selects to the network group. A Require block would add the ones that break the requirement, which reads backwards, so the conditions go in When (ADR-0056).'
            Fix         = 'Move the conditions to When, as what a virtual network must be to join the group.'
            Example     = @'
Resource 'Microsoft.Network/virtualNetworks' {
    When {
        Tag Environment | Must -Be 'Production'
    }
}
'@
            Adr         = '0056'
        }
        @{
            Code        = 'BYL3166'
            Severity    = 'Warning'
            Title       = 'A type a network group can''t hold'
            Explanation = 'A Virtual Network Manager network group holds virtual networks or subnets. Azure accepts an AddToNetworkGroup policy on any type, but one on another type adds nothing (ADR-0056).'
            Fix         = 'Use Resource ''Microsoft.Network/virtualNetworks'', or ''Microsoft.Network/virtualNetworks/subnets'' for a group of subnets.'
            Adr         = '0056'
        }
        @{
            Code        = 'BYL3167'
            Severity    = 'Warning'
            Title       = 'Resource block repeated'
            Explanation = 'Two Resource blocks name the same types and have the same block, so the second is the same branch of the rule again and adds nothing. It is usually a copy that was meant to change (ADR-0055).'
            Fix         = 'Remove the repeated block, or change its types or what it checks.'
            Adr         = '0055'
        }
        @{
            Code        = 'BYL3168'
            Severity    = 'Error'
            Title       = 'Caller with an effect Azure rejects'
            Explanation = 'Azure accepts requestContext().identity only with the Deny, Audit, DenyAction, AuditAction and Disabled effects, and rejects a definition with any other when it is created (InvalidRequestContextIdentityExpression), measured on 2026-12-06: Modify, Append, AuditIfNotExists, DeployIfNotExists and Manual. Learn lists Modify and DeployIfNotExists, but Azure rejects them (ADR-0044).'
            Fix         = 'Use Deny or DenyAction to block the request, or Audit or AuditAction to let it through.'
            Example     = @'
Require 'Only approved apps write resources' {
    Caller AppId | Must -BeIn (Param AllowedClientAppIds)
}
Effect Deny
'@
            Adr         = '0044'
        }
        @{
            Code        = 'BYL3169'
            Severity    = 'Error'
            Title       = 'Effect parameter allows an effect Azure rejects with Caller'
            Explanation = 'Azure rejects a definition that uses requestContext().identity if its effect parameter allows an effect other than Deny, Audit, DenyAction, AuditAction and Disabled, measured on 2026-12-06 with Modify and Disabled (ADR-0044).'
            Fix         = 'Allow only Deny, Audit, DenyAction, AuditAction and Disabled.'
            Example     = @'
Parameter Effect -AllowedValues Audit, Deny, Disabled -Default Deny
'@
            Adr         = '0044'
        }
        @{
            Code        = 'BYL3170'
            Severity    = 'Information'
            Title       = 'Tests the caller, so compliance is NotApplicable'
            Explanation = 'Azure tests the identity making the request only when a request is made. A compliance scan has no request to test, so it marks the policy NotApplicable. That is how Azure works, not a mistake. With Audit or AuditAction, each request that matches is recorded in the activity log, as a Microsoft.Authorization/policies/audit/action event, measured on 2026-12-06 (ADR-0044).'
            Fix         = 'Nothing to fix. To see what an Audit policy found, read the activity log. To report on resources too, write a separate policy that tests them.'
            Adr         = '0044'
        }
        @{
            Code        = 'BYL3171'
            Severity    = 'Error'
            Title       = 'Caller in an existence condition'
            Explanation = 'The Require blocks of AuditIfNotExists and DeployIfNotExists describe the related resource, which Azure checks after the request, so there is no caller to test. Azure rejects requestContext().identity with either effect anyway (BYL3168) (ADR-0044).'
            Fix         = 'Test the caller in the policy''s own When or Require.'
            Example     = @'
When { Caller Type | Must -Be 'user' }
'@
            Adr         = '0044'
        }
        @{
            Code        = 'BYL3172'
            Severity    = 'Warning'
            Title       = 'Caller Type that never matches'
            Explanation = 'Learn documents user and app as the values of the idtyp claim, which Caller Type reads, so another value would never match. It is a warning, in case Azure adds types (ADR-0044).'
            Fix         = 'Compare with user or app.'
            Example     = @'
Caller Type | Must -Be 'app'
'@
            Adr         = '0044'
        }
        @{
            Code        = 'BYL3173'
            Severity    = 'Error'
            Title       = 'Not an IP range'
            Explanation = 'ipRangeContains takes an IPv4 or IPv6 address, a CIDR range, or a start and end address of one family. Anything else fails when the policy is evaluated, which denies the request (ADR-0044).'
            Fix         = 'Write the range as an address, a CIDR range or start-end.'
            Example     = @'
Caller IpAddress | Must -BeInRange '203.0.113.0/24', '192.168.0.1-192.168.0.9', '2001:db8::/32'
'@
            Adr         = '0044'
        }
        @{
            Code        = 'BYL3174'
            Severity    = 'Error'
            Title       = '-BeInRange parameter that isn''t a String'
            Explanation = 'ipRangeContains takes one range, so -BeInRange takes one range from a parameter. A list of ranges in an Array parameter could mix IPv4 and IPv6, and testing an address against a range of the other family fails evaluation, which denies the request. Bylaw checks the family of ranges you list, but can''t check a parameter''s (ADR-0044).'
            Fix         = 'Declare the parameter as a String, and use one parameter for each range, or list the ranges themselves.'
            Example     = @'
Parameter AllowedRange -Type String
...
Caller IpAddress | Must -BeInRange (Param AllowedRange)
'@
            Adr         = '0044'
        }
        @{
            Code        = 'BYL3175'
            Severity    = 'Warning'
            Title       = 'Ordering a Boolean, Array or Object field'
            Explanation = 'A Must orders a field, with -BeGreaterThan, -BeGreaterOrEqual, -BeLessThan or -BeLessOrEqual, that the alias snapshot says is a Boolean, an Array or an Object. Those operators order numbers, text and dates. Azure accepts the definition, but the comparison is probably not what was meant. Text isn''t reported: Azure orders it ordinally, as TLS version policies rely on. Only aliases whose type Azure gives are checked. Follows azure-policy-linter''s ordering-operator-on-incompatible-field-type.'
            Fix         = 'Use -Be for a Boolean. For an Array, count its elements, or test each with Each. For an Object, name the property to compare.'
            Example     = @'
Field supportsHttpsTrafficOnly | Must -Be $true
'@
            Adr         = '0053'
        }
        @{
            Code        = 'BYL3176'
            Severity    = 'Warning'
            Title       = 'Whole Array or Object compared as one value'
            Explanation = 'A Must compares a field with -Be, -BeIn, -BeLike, -Match or -MatchCase, or their -Not forms, and the alias snapshot says the field is an Array or an Object. Those operators compare one value, so the whole array or object is compared, which is rarely what was meant. Azure accepts the definition. Only aliases whose type Azure gives are checked. Follows azure-policy-linter''s array-compared-as-scalar and object-compared-as-scalar.'
            Fix         = 'For an Array, test its elements with Each path[*], or count them with Count path[*] -Where. For an Object, name the property to compare.'
            Example     = @'
Each networkAcls.ipRules[*] {
    Field action | Must -Be 'Allow'
}
'@
            Adr         = '0053'
        }
        @{
            Code        = 'BYL3177'
            Severity    = 'Error'
            Title       = 'Constant -Condition'
            Explanation = 'A Modify operation''s -Condition reads none of parameters(), requestContext(), policy() or utcNow(), so its value is the same for every request. Azure refuses such a definition, with InvalidModifyOperationCondition: "Modify operation conditions require at least one assignment-time or evaluation-time expressions". Learn doesn''t say so; it was measured in a sandbox for ADR-0069. A condition that uses field(), resourceGroup() or subscription() is BYL3068 instead.'
            Fix         = 'Read a parameter, or the request, in the condition, as a condition on the API version does. If the operation should always apply, remove the condition. If it should never apply, remove the operation.'
            Example     = @'
Field minimumTlsVersion | AddOrReplace 'TLS1_2' -Condition (Arm "[greaterOrEquals(requestContext().apiVersion, '2019-04-01')]")
'@
            Adr         = '0069'
        }
    )
}
