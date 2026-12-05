# Starting from an existing policy

When a built-in, or a policy the project already has as JSON, does something close to what's asked, convert it and change the result. The conversion is proved: `ConvertTo-Bylaw` compiles each file it writes and compares the result with the input by meaning, and writes nothing it can't prove.

## Find a similar built-in

The conversion gallery has every built-in policy already converted. Its index is one JSON file:

```powershell
$index = Invoke-RestMethod https://bylaw.cloud/gallery/index.json
$index.entries | Where-Object { $_.s -eq 'builtin' -and $_.t -like '*storage*public network*' } |
    Select-Object @{ n = 'Name'; e = { $_.t } }, @{ n = 'Effects'; e = { $_.e -join ', ' } }, @{ n = 'Status'; e = { $_.r } }, @{ n = 'Page'; e = { "https://bylaw.cloud/gallery/$($_.p)" } }
```

Each entry has `t`, the display name, `d`, the start of the description, `e`, the effects, `r`, whether it converted, and `p`, its page, which shows the source JSON beside the converted file and links the source on GitHub. Without network access, skip this and write the policy from the patterns.

## Convert it

Download the source JSON from the link on the entry's page, using its raw address, then convert it:

```powershell
ConvertTo-Bylaw -Path ./storage-public-network.json -OutputPath ./policies
```

`-Path` takes files or folders of EPAC definitions, plain `{ name, properties }` JSON, or a `properties` object on its own. A rule on its own, `{ "if": ..., "then": ... }`, can be piped in for a quick look, and a definition without a name takes `-Name`. With access to Azure, a definition can come from `Get-AzPolicyDefinition`, saved with `ConvertTo-Json -Depth 100`.

## Then make it the user's

- Rename the `Policy` to a name of the project's, lowercase with hyphens, and the file to match. A built-in's name is its GUID, and the converted file keeps it.
- Change `Properties`: `DisplayName`, `Description`, `Category`, `Version`.
- Change what was asked for, and remove parameters and conditions that no longer apply.
- Run the loop in SKILL.md: build with `-Restricted -WarningsAsErrors`, and fix everything it reports. Converted files can use `Condition` for what Bylaw's keywords can't say; leave those as they are unless the change touches them.
