---
status: accepted
date: 2026-12-06
decision-makers: Bylaw maintainers
---

# JSON schemas for plain JSON output, describing what Bylaw writes

## Context and Problem Statement

With `"fileSuffix": true`, output files are named `<name>.policy.json` and `<name>.initiative.json`, so an editor can match each to a schema by name, as it matches `bylaw.json` (Milestone 11). EPAC output already names EPAC's schemas in `$schema` (ADR-0023). Plain JSON output (ADR-0027, ADR-0035) has none: Azure publishes no schema for the `{ name, properties }` layout. [Microsoft's policy rule schema](https://schema.management.azure.com/schemas/2020-10-01/policyDefinition.json) covers only `if` and `then`, and doesn't list `denyAction`. EPAC's requires `metadata` and `parameters`, which plain JSON leaves out when they are empty. The golden tests check plain JSON's structure with hand-written assertions instead. What should a schema for plain JSON output describe, and how strictly?

Measured on 2026-12-06:

* **Casing:** Azure accepts operators and effects in any casing. 4 of the 40 built-ins in the evaluation's sample use another one, such as `notequals`, `notin` or `auditIfNotExists`. JSON Schema property names and enums are case-sensitive.
* **Bylaw's output:** the 45 plain JSON golden and example files, and the 193 files from building the ALZ library's converted policies, use Learn's casing throughout, including those converted from JSON written by hand.

## Decision Drivers

* Hovering over a key in a compiled file says what it is and which keyword wrote it.
* A file edited by hand, or written by something else, shows its mistakes in the editor.
* The schema can't drift from what Bylaw writes: a test fails if it does.
* Each site version's schema is complete in itself.

## Considered Options

* Bylaw's own schemas, describing what Bylaw writes
* Bylaw's own schemas, describing what Azure accepts
* Point the file names at Microsoft's or EPAC's schemas

## Decision Outcome

Chosen option: "Bylaw's own schemas, describing what Bylaw writes".

* **Two schemas,** published with the site like `bylaw.json`'s: `https://bylaw.cloud/latest/schemas/policy.json` and `initiative.json`, from `docs/site/schemas`. Draft-07, as `bylaw.json`'s.
* **Strict where Bylaw validates:**
  * the layout, `name` then `properties`, and no other keys;
  * the name's characters and length (ADR-0010), and the display name's and description's lengths (ADR-0016);
  * the modes Bylaw writes, and parameter types;
  * a condition is `allOf`, `anyOf`, `not`, or exactly one of `field`, `value` or `count` with exactly one operator;
  * the effect is one Bylaw can write, or an expression;
  * a member has a reference ID and a full policy definition ID, and its parameters are `{ value }` objects.
* **Open where the shape depends on the effect:** `details` is an object or an array, and isn't described further. `metadata` describes the keys Bylaw writes and allows others, as `Properties @{ Metadata }` does.
* **Learn's casing only.** The schemas describe Bylaw's output, which always uses it, so a key in another casing is a mistake in a file Bylaw wrote. Azure's own files may not pass.
* **Self-contained.** The initiative schema repeats the policy schema's `metadata`, `parameters` and `parameter` definitions, and a test checks they are identical. A reference between the files would resolve against `$id`, which names `latest`, so a versioned copy would read the latest one.
* **Matched by file name only.** Plain JSON output doesn't get a `$schema` key: it is the layout Azure and other tools take (ADR-0027), and the matching doesn't need it.
* **Tested:** the golden tests check each plain JSON file against its schema, in place of the hand-written assertions, keeping the key order check. The ALZ test checks the 193 files from its converted policies. A unit test checks the modes, parameter types and effects against the module's own lists, and what the schemas reject.

### Consequences

* Good, because compiled files explain themselves in an editor, and a hand edit that breaks them shows.
* Good, because one schema replaces the golden tests' structural assertions, and is the same check users get.
* Bad, because the schemas don't fit built-in definitions or JSON written by hand in another casing. They aren't meant to.
* Bad, because effect details aren't checked. Bylaw validates them when it builds, and their shapes vary by effect.

### Confirmation

`tests/Unit/Emitters/OutputSchema.Tests.ps1`, the golden tests and the ALZ test.

## Pros and Cons of the Options

### Describing what Azure accepts

* Good, because built-ins would pass too.
* Bad, because case-insensitive keys need patterns such as `^[nN][oO][tT][iI][nN]$`. An editor can't complete or describe them, which is most of a schema's use here.

### Microsoft's or EPAC's schemas

* Good, because nothing to maintain.
* Bad, because Microsoft's covers only the rule and lacks `denyAction`, and EPAC's rejects plain JSON output without `metadata` or `parameters`.

## More Information

* Related: [ADR-0010](0010-definition-name-stability.md), [ADR-0016](0016-properties-mapping-and-defaults.md), [ADR-0023](0023-epac-schema-conformance.md), [ADR-0027](0027-plain-json-output.md), [ADR-0035](0035-initiative-output.md)
