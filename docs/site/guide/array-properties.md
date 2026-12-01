# Array properties

Many resource properties are arrays: a network security group's rules, a storage account's IP rules, a key vault's access policies. Bylaw has two ways to make a statement about them:

- **`Each`** says that every element meets a condition.
- **`Count`** says how many elements do, and is tested like any number.

## Every element: Each

`Each` takes the array's path, ending in `[*]`, and a block of statements that every element must meet. Inside it, field names are relative to the element:

```powershell
Require 'No rule allows inbound traffic from the internet' {
    Each securityRules[*] {
        AnyOf {
            Field direction | Must -Not -Be 'Inbound'
            Field access | Must -Not -Be 'Allow'
            Field sourceAddressPrefix | Must -Not -BeIn '*', 'Internet'
        }
    }
}
```

Statements in an `Each` combine with AND, as they do in `Require`, and `AnyOf` gives alternatives. Here a rule is acceptable if it is outbound, or denies traffic, or doesn't come from the internet.

Over an array of plain values, such as strings, `Element` is the element itself. `Each` blocks nest, one per array level:

```powershell
Require 'No access policy grants purge' {
    Each accessPolicies[*] {
        Each permissions.keys[*] {
            Element | Must -Not -Be 'purge'
        }
    }
}
```

## Missing and empty arrays

An `Each` passes when the array is **missing or empty**: there are no elements to break the condition. That is how Azure evaluates it, and it's the behaviour authors most often don't expect. A storage account with no IP rules passes "every IP rule is from an allowed range".

To require the array as well, say so in the same `Require`:

```powershell
Require 'Has IP rules, and each is from an allowed range' {
    Count networkAcls.ipRules[*] | Must -BeGreaterThan 0
    Each networkAcls.ipRules[*] {
        Field value | Must -BeLike '10.*'
    }
}
```

The count requires at least one element, so a missing or empty array is a violation. `Field networkAcls.ipRules | Must -Exist` only requires the property to be set.

A **missing field inside an element** is compliant too, unlike in `Require`. Add `-Strict` to `Must` to make it a violation. `-IfPresent` isn't valid inside `Each`, since a missing field is already compliant there. [Operators and missing fields](operators.md#missing-fields) has the full table.

## How many: Count

`Count` gives the number of elements that match its `-Where` block, or all of them without one. Pipe it to `Must` with `-Be`, `-BeIn` or the four comparisons:

```powershell
Require 'At least one IP rule' {
    Count networkAcls.ipRules[*] | Must -BeGreaterThan 0
}

Require 'Few rules allow inbound traffic' {
    Count securityRules[*] -Where {
        Field direction | Must -Be 'Inbound'
        Field access | Must -Be 'Allow'
    } | Must -BeLessOrEqual 5
}
```

- **`-Where` selects what to count.** It's emitted as written, like `When`: it isn't inverted and gets no missing-field checks. Field names are relative to the element, `Element` is the element itself, and `AnyOf`, `AllOf` and nested counts work inside.
- **In `Require`**, the comparison is inverted like any other: `-BeGreaterThan 0` emits `lessOrEquals 0`. A count is never missing, so it gets no guard.

## Counting a list of values

A value count counts the members of a list rather than an array property: a literal array, `Param` or `Arm`. `Current` is the member being counted, and `-Name` gives it a name, which nested counts need:

```powershell
Require 'The name matches an allowed pattern' {
    Count -Value (Param NamePatterns) -Name pattern -Where {
        Field name | Must -BeLike (Current pattern)
    } | Must -BeGreaterThan 0
}
```

To compare with the length of a list, use `Param Name -Length`. Here every pattern must match, not just one:

```powershell
Require 'The name matches every pattern' {
    Count -Value (Param NamePatterns) -Name pattern -Where {
        Field name | Must -BeLike (Current pattern)
    } | Must -Be (Param NamePatterns -Length)
}
```

`Current` can't name a tag: `Tag (Current tagName)` is a compile error (BYL1059), because Azure rejects a field named with `current()`. To require every tag in a list, test the `tags` object for each name instead:

```powershell
Require 'Every mandatory tag is set' {
    Count -Value (Param MandatoryTags) -Name tagName -Where {
        Field tags | Must -ContainKey (Current tagName)
    } | Must -Be (Param MandatoryTags -Length)
}
```

To test the tags' values, check each tag with its own `Tag`.

## Which to use

| To say | Write |
|---|---|
| Every element meets P | `Each path[*] { P }` |
| No element meets P | `Each path[*] { <the opposite of P> }`, or `Count path[*] -Where { P } \| Must -Be 0` |
| At least one element meets P | `Count path[*] -Where { P } \| Must -BeGreaterThan 0` |
| At most, at least or exactly N elements meet P | `Count path[*] -Where { P }` with the comparison |
| The array has elements | `Count path[*] \| Must -BeGreaterThan 0` |
| A value matches one, or all, of a list | `Count -Value (Param List)`, as above |

`Each path[*] { P }` is the same as `Count path[*] -Where { <violation of P> } | Must -Be 0`, which is what Bylaw emits for it. Use `Each` for "every element": it's shorter, and Bylaw handles the missing fields inside it for you.

"No element meets P" can be written either way, and when P combines several conditions the `Count` form is often easier to read. A security rule is a problem when it is inbound **and** allows traffic **and** comes from the internet. As an `Each`, you describe a rule that is fine, which is the opposite: outbound, **or** denying, **or** from elsewhere, so the statements go in an `AnyOf`:

```powershell
Require 'No rule allows inbound traffic from the internet' {
    Each securityRules[*] {
        AnyOf {
            Field direction | Must -Not -Be 'Inbound'
            Field access | Must -Not -Be 'Allow'
            Field sourceAddressPrefix | Must -Not -BeIn '*', 'Internet'
        }
    }
}
```

As a `Count`, you describe the problem rule as it is, and require none. Statements in `-Where` combine with AND and aren't inverted:

```powershell
Require 'No rule allows inbound traffic from the internet' {
    Count securityRules[*] -Where {
        Field direction | Must -Be 'Inbound'
        Field access | Must -Be 'Allow'
        Field sourceAddressPrefix | Must -BeIn '*', 'Internet'
    } | Must -Be 0
}
```

Both compile to the same rule. Using `AllOf` in the `Each` version would be a mistake: it would require every rule to be outbound **and** deny **and** not come from the internet, which almost no network security group meets.

## Limits

Azure allows at most 5 field counts per array, 10 value counts per rule, and 100 iterations over literal lists. Each `Each` compiles to a count, so it counts towards the first limit. The build checks all three: if it reports too many counts on one array (BYL3050), combine the `Each` blocks for that array into one.
