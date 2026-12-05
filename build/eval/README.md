# The Agent Skill's evaluation

How well an AI agent writes Bylaw, with the [Agent Skill](../../skills/bylaw/SKILL.md) and without it. Each case is a built-in Azure policy: the agent is given its display name and description as a request, writes a `.bylaw.ps1` file, and the policy it compiles to is compared with the built-in. The result is a figure such as "N of 40 built-ins written with the same rule", for each arm.

It calls a model for every case: 40 built-ins in two arms is 80 agent runs. So it runs by hand, or at a release, never on a pull request.

It runs as whoever Claude Code is signed in as. Signed in with a Claude subscription, the runs count against its usage limits, which reset every few hours and weekly, and which your other use of Claude shares; 80 runs is more than a Pro plan's limit allows at once. With `ANTHROPIC_API_KEY` set, or an API key in Claude Code's settings, the runs are billed per token instead. Either way, run a few cases first, and the rest in batches.

## Running it

It needs Claude Code on `PATH`, signed in, and PowerShell 7.2 or later. Try a few cases first:

```powershell
./build/eval/Invoke-SkillEvaluation.ps1 -Case '*public network access*' -MaxBudgetUsd 1
```

Then the whole sample:

```powershell
./build/eval/Invoke-SkillEvaluation.ps1 -MaxBudgetUsd 2
```

A run that stops before it answers, such as at a usage limit, is listed as stopped and left out of the figures, rather than counted as a miss. Finish a run later with the folder it wrote, and the same `-Case` and `-Arm`: the stopped runs, and those that never started, run again, and the rest are kept.

```powershell
./build/eval/Invoke-SkillEvaluation.ps1 -Resume ./out/eval/20261205-140000 -MaxBudgetUsd 2
```

`-Arm WithSkill` or `-Arm WithoutSkill` runs one arm, `-Model` chooses the agent's model, and `-ThrottleLimit` how many runs go at once (default 2). Results go to `out/eval/<timestamp>/`:

- `summary.md`: each arm's figures, by kind of effect, and each case with its result.
- `results.json`: the same, for comparing runs.
- `<arm>/<built-in>/`: what the agent wrote, and `<arm>/<built-in>.agent.json`, its final message, turns and cost.

## How a case runs

- The agent is `claude -p`, headless, in an empty folder under the system's temporary folder, with this repository's packaged module first on `PSModulePath`. The folder is outside the repository because the arm with the skill loads the repository as a plugin, and Claude Code won't write inside a plugin's folder. What the agent wrote is then copied to `out/eval`.
- It may run PowerShell and read and write files. It has no web tools, and it is told to write the policy from the request, not to look one up. It can still reach the network from PowerShell, so a run that downloads the built-in would score; read the transcript of a case that looks too good.
- Only the folder's project settings are read, and it has none, so your own plugins and settings take part in neither arm.
- The arm with the skill loads this repository as a plugin with `--plugin-dir`, which is how the skill is installed.

## What counts as written correctly

The same rule, by meaning: the `if` condition, and the existence condition of `AuditIfNotExists` and `DeployIfNotExists`, compared as `ConvertTo-Bylaw`'s proof compares them ([ADR-0041](../../docs/adr/0041-semantic-comparison.md)), after each parameter is replaced by its default. So a different parameter name, or a literal in place of a parameter, isn't a miss. The display name, description, metadata and the effect's details, such as a deployment template, are written from the request, so they aren't compared. The effect, the mode, whether the file compiled, and whether it compiles in restricted mode are reported beside it.

Some misses are still legitimate, such as an equally valid alias, or a condition the description doesn't mention. So the figure is a trend between runs and versions, not a pass mark.

## The sample

[sample/](sample/) has 40 built-ins, chosen once by [Select-EvaluationSample.ps1](Select-EvaluationSample.ps1) from Azure/azure-policy at the commit the conversion gallery pins, so runs can be compared:

| Kind of effect | Built-ins |
|---|---|
| Audit or Deny | 18 |
| AuditIfNotExists | 6 |
| DeployIfNotExists | 6 |
| Modify | 6 |
| DenyAction | 2 |
| Append | 1 |
| Manual | 1 |

Each converts without `Condition`, has mode `All` or `Indexed`, isn't preview or deprecated, has a default for every parameter, and has a description of a sentence or more. Only one Append built-in meets those rules. The built-ins are MIT licensed by Microsoft: see [sample/LICENCE](sample/LICENCE).

`tests/Build/SkillEvaluation.Tests.ps1` checks the scoring without a model: every built-in's own conversion counts as the same rule, so every case can be answered, and a changed condition doesn't.
