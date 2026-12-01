---
status: proposed
date: 2026-12-01
decision-makers: Bylaw maintainers
---

# A conversion gallery of Azure's built-in policies and the ALZ library, generated at each release

## Context and Problem Statement

Milestone 8's last item is a conversion gallery: real policy definitions shown beside the bylaw `ConvertTo-Bylaw` writes for them, so people can see how Bylaw reads policy they know, without installing it. ADR-0048 left it out of the documentation site's decision. What goes in it, where does it come from, how and when is it built, and where is it published?

Measured on 2026-12-01 with 0.8.0-alpha, converting every definition in `Azure/azure-policy` at commit `ef6a0f9` (release 3.2026.1112.4), on a 12-processor machine:

| | Definitions | Converted | With `Condition` | Doesn't convert |
|---|---|---|---|---|
| All built-in policies | 5,226 | 3,166 | 1,743 | 317 |
| All built-in initiatives | 277 | 237 | | 40 |
| Public cloud policies, without placeholders | 2,911 | 2,634 (90%) | 72 (2%) | 205 (7%) |
| Public cloud initiatives | 194 | 160 (82%) | | 34 (18%) |
| Azure Landing Zones Library (`tests/Alz`) | 193 | 192 | 1 | 0 |

* **Azure Government copies:** 1,566 of the files are in an `Azure Government` folder, mostly copies of public cloud definitions.
* **Placeholders:** 1,664 policies (832 public, 832 Government) are "Microsoft Managed Control" placeholders for regulatory compliance initiatives. They have no `mode`, and their rule ends in `{ "value": "false", "equals": "true" }`, so they never match. That literal comparison is why 1,664 of the 1,743 `Condition` results are there.
* **What doesn't convert, in public cloud:**
  * 148 policies use a resource provider mode, such as `Microsoft.Kubernetes.Data` (77) or `Microsoft.KeyVault.Data` (25), which the language doesn't have yet (`SPEC.md`, Later).
  * 34 conversions don't compile (BYL6003). For example, BYL3007 rejects Microsoft's own `guestConfiguration` metadata as longer than 1,024 characters.
  * 57 don't prove equivalent (BYL6004), 31 of them initiatives, for example over a member parameter's `allowedValues`.
  * The last two groups are `ConvertTo-Bylaw` bugs, to be fixed separately. The gallery makes them visible.
* **Time and size:**
  * Converting and proving all 5,503 took 26 minutes, with no definition stalling. The public cloud set is about half of it.
  * The converted files are 22.6 MB, for 40.2 MB of source JSON.
  * The ALZ library converts in about 26 seconds.

## Decision Drivers

* Honest: it shows what doesn't convert, and why, beside what does. A gallery of successes only would mislead.
* Current: it shows what the released `ConvertTo-Bylaw` writes, for a known version of the built-ins, and says which.
* No server, and no new service: static files on the GitHub Pages site that already exists (ADR-0048).
* Pull requests stay quick. A 26-minute conversion can't run on each one.
* Findable and shareable: search and filters across thousands of definitions, and a stable link to each.
* Built-in policies are Microsoft's, under the MIT licence: the notice goes with every copy, as for ALZ (ADR-0042).
* Policy text is third-party data. It is shown as text, never run, never interpreted as HTML.

## Considered Options

* A static gallery at the site's root, generated at each release from a pinned commit of the built-ins and the ALZ copy
* Gallery pages inside each version of the documentation site
* The converted built-ins committed to the repository, as the ALZ files are

## Decision Outcome

Chosen option: "A static gallery at the site's root, generated at each release". The gallery shows what the newest release does, so it doesn't need a copy per documentation version. Generating it only at release keeps pull requests quick, and the pinned commit makes each gallery reproducible.

### Sources

* **Built-ins:**
  * `Azure/azure-policy`'s `built-in-policies` folder, at a commit pinned in `build/gallery/sources.psd1`.
  * The build fetches that commit's files through the GitHub API, as ADR-0042 does for ALZ, without cloning.
  * It stops if the repository's licence is no longer MIT.
* **ALZ:** the pinned copy in `tests/Alz`, under its own notice. No second copy.
* **Moving the pin:** a weekly workflow moves the built-ins pin to the latest commit, through a pull request whose description has the change in the gallery's totals, as `alz-sync.yml` does. The new pin is published with the next release.

### What is in it

* **Public cloud definitions only.** The Azure Government copies are left out, which the coverage page says, with their number.
* **The Microsoft Managed Control placeholders are left out of the listing.** They make up a third of the policies, and they show nothing about converting real policy. The coverage page counts them separately and says why.
* **Every other definition has an entry**, whatever its status, including preview and deprecated ones, which are badged and can be filtered.

### Pages

* **An entry per definition**, at `/gallery/builtin/<name>/` or `/gallery/alz/<name>/`. Built-ins are named by GUID, so the page title is the display name. Each entry has:
  * Its display name, description, category, effects, mode, version, and preview or deprecated state.
  * A status:
    * **Converted**.
    * **Uses `Condition`**, with the raw conditions marked in the bylaw.
    * **Doesn't convert yet**, with the reason, the diagnostic's code and its link to the documentation (ADR-0048).
  * The source JSON beside the bylaw, coloured by the landing page's highlighters, with their line counts. For a `DeployIfNotExists`, the template files are listed too.
  * The source file's link at the pinned commit. An initiative lists its members, each linking to its own entry.
* **The index, `/gallery/`**, has client-side search and filters:
  * **Search:** name, display name and description.
  * **Filters:** source, category, effect, mode, status, preview and deprecated.
  * It is one page and a compact `index.json`. Without JavaScript, it lists the categories, each a static page of links, so every entry is reachable and indexable.
* **A coverage page**: totals by source, status and category, and what doesn't convert grouped by reason. It doubles as a public list of the language's gaps.
* **Provenance:** every page says which release of Bylaw wrote it and which commit of `Azure/azure-policy` it read.
* **Licence:** a notice page has Microsoft's copyright and the MIT licence for the built-ins, and `tests/Alz`'s notice for ALZ, and every entry links to it.

`SPEC.md` asked for "a diff". A diff between JSON and PowerShell lines up nothing, so the gallery shows the two side by side, with their line counts, instead.

### Build and publishing

* **Generating it:** `./build/build.ps1 -Task Gallery` converts both sources with the module being built, and writes the pages into `out/gallery`.
  * The pages are generated by PowerShell, like the landing page, not by Zensical. Thousands of pages would slow every documentation build, and would be copied into every version.
  * The pages use the landing page's look, and link to `latest` for the documentation.
* **Publishing:** the release job publishes the gallery at `gallery/` in the root of `gh-pages`, beside the landing page, when a version becomes `latest`. The manual "Documentation site" workflow can do it too.
  * It runs in its own job, after the release has published, so a slow or failed gallery never holds up a release.
  * It replaces the folder as a whole, so a removed definition doesn't linger.
* **Pull requests** generate the gallery from the ALZ copy only, about 30 seconds, to check the generator. The full built-in run is left to releases.
* **Git history:** the output is deterministic (ADR-0009), so a release only adds the pages that changed to `gh-pages`' history; unchanged files are the same objects.

### Rendering third-party text

* Every value from a definition is HTML-encoded when the page is written. The index's script sets text with `textContent`, never `innerHTML`.
* The pages set a content security policy that allows only their own scripts and styles.
* Links in descriptions are shown as text, not followed.

### Consequences

* Good, because anyone can see what Bylaw makes of thousands of real policies, the failures included, with no install.
* Good, because the coverage page measures the language against Azure's own policies, release by release, as ADR-0042 does for ALZ.
* Good, because it surfaced 91 `ConvertTo-Bylaw` bugs before it was built.
* Bad, because a release's gallery job takes about half an hour on a GitHub runner, at a guess, as the measurement was on 12 processors. It runs beside the release, not before it.
* Bad, because the gallery adds several thousand files to `gh-pages`, about 40 MB at first.
* Bad, because the gallery describes the newest release only. A gallery per version would multiply its size for little use.
* Neutral, because built-ins named by GUID make unfriendly addresses. The page titles and the index use display names.

### Confirmation

* Unit tests cover the generator on a few definitions of each status:
  * every value is encoded;
  * a failed definition shows its reason and link;
  * an initiative links its members.
* The pull request check builds the ALZ gallery.
* After the first release with the gallery, a check of its coverage page against the totals above, at the same pin, confirms the numbers.

## Pros and Cons of the Options

### A static gallery at the site's root, generated at each release

* Good, because it costs one job per release and nothing per pull request.
* Good, because it is one copy, always the newest release.
* Bad, because it needs its own small generator and index script.

### Gallery pages inside each version of the documentation site

* Good, because Zensical's search and navigation would come with it.
* Bad, because 3,000 more pages per version would slow every documentation build, swell the search index each page loads, and be copied into every version.

### The converted built-ins committed to the repository, as the ALZ files are

* Good, because a change to `ConvertTo-Bylaw` would show as a diff of real policies in review.
* Bad, because it would add about 60 MB of third-party JSON and converted files, changing every week. The ALZ copy already gives that review on a set small enough to read.

## More Information

* Built-in policies: <https://github.com/Azure/azure-policy/tree/master/built-in-policies>, MIT licence.
* The ALZ copy and its baseline: ADR-0042. The documentation site and its address: ADR-0048. The landing page's highlighting and layout: `build/Docs.ps1`, `docs/landing/`.
