# GAMO Studio — Step 20 independent review (#216)

The reviewer's report is below, unedited. The reviewer worked in a separate context ("separate context, same model
family, launched by the author session", ADR-0012) with only the requirements, the commits and the evidence folder.
Evidence: `~/Workspace/gamo-studio-artifacts/step20/review-full/` (the reviewer's attack runs, logs and scripts).

## Resolution (Step 20 delta)

| Finding | Resolution | Guarded by |
|---|---|---|
| H-1 trivial on the author's word | trivial is checked against the commit's own diff (`trivialProblems`: docs only, low risk, files under `risk.trivial_paths` and none under `risk.trivial_never`); trivial without a commit refused | T-TEAM-TRIVIAL-CHECKED, T-TEAM-TRIVIAL-ROLES; mutation M1 |
| H-2 the author rejects a blocker | `rejected` is never the author's: the finder withdraws, or an escalation decision (`team.escalate`) is quoted; reopening is not the author's either | T-TEAM-REVIEW, T-TEAM-FLOW, T-TEAM-ESCALATE; M2, M15 |
| H-3 lost updates | every read-modify-write of a run under `withLock` (the snapshot lock); a revision and a checksum per write; a record changed outside `team.*` refused | T-TEAM-CONCURRENT; M3, M14 |
| M-1 verification by anyone | identities compared trimmed, case-folded, NFKC; only a `fixed` defect is verified, with an assignment of an independent role for the commit under review | T-TEAM-REVIEW, T-TEAM-FLOW; M4, M10 |
| M-2 the commit never consulted | the commit's changed files join the declared paths (recorded: `actual_paths`, `undeclared_paths`); `risk.high_paths` and two or more game folders (found by discovery) raise the risk | T-TEAM-TRIVIAL-CHECKED; M16 |
| M-3 no escalation, clean restarts | `team.escalate` (extra attempt, reject or uphold a defect; never the author; only the role's `escalates_to` or the owner); one unfinished run per commit, or `supersedes` carrying its unresolved defects; `team.runs` | T-TEAM-ESCALATE; M11, M12, M13 |
| M-4 untested rules | blocked keeps the gate unmet; a fail alone fails it; a token of another role, another commit or already used is refused | T-TEAM-GATE, T-TEAM-FLOW; M5, M6, M7 |
| L-1 pass with a blocker | refused (`inconsistent`) | T-TEAM-REVIEW, T-TEAM-FLOW; M9 |
| L-2 token not bound | bound to the role, the commit, and one review | T-TEAM-FLOW; M5, M6 |
| L-3 the verifier is not handed the defect | a packet carries `to_verify`: the fixed defects with their reproduction | T-TEAM-FLOW |
| L-4 duplicate defect ids | refused (`duplicate_defect`) | T-TEAM-REVIEW |
| L-5 records unchecked; no independent role passes | shape and checksum checked (`E_SCHEMA`, `E_CHECK_FAILED`, both declared); a non-trivial run with no independent role is unmet | T-TEAM-CONCURRENT, T-TEAM-GATE; M8 |
| L-6 missing contract cited | the role schema points at the `team.review.record` input in COMMANDS.md | — |
| L-7 a budget that is only text | TEAM.md §6 and the policy say `max_parallel_agents` is guidance, not enforced | — |
| L-8 docs disagree on `rejected` | TEAM.md, the doc page and `policy.json` say the same rule | — |
| L-9 evidence outside the folder | the reviewer's whole folder copied: `step20/qa-review-full/`, `SHA256SUMS` 225/225 verified there | — |
| L-10 orchestration by hand | stated as a gap in TEAM.md §8, with the acceptance's detection-power caveat | — |

Mutations of the delta: `step20/delta/mutations.txt`.

---

# Independent review — GAMO Studio Step 20 (#216): AI development team, independent QA roles and orchestration

- **Reviewer:** `step20-reviewer-4ef37b16` — separate context, same model family, launched by the author session.
- **Under review:** `753fbae2` (implementation) and `4ef37b16` (docs), on top of `b7e3b6e5`. Demo branch
  `step20-broken-demo` (`371452b9`, `71349d08`), local only.
- **How:** my own detached worktree of `4ef37b16`
  (`/home/merti/Workspace/gamo-studio-review/step20-review/wt`), a temporary Studio home
  (`/home/merti/Workspace/gamo-studio-review/step20-review/home`), the CLI only (`bin/gstudio … --json … --ndjson --no-log`),
  the unit suite, the team integration test, `T-CLK-DOMAIN` on the good and the broken player, 22 mutations of the
  rules (21 non-equivalent). I read the issue (#216), the Global contract (#196), ADR-0012, root `AGENTS.md`, `ROADMAP.md`, `TEAM.md`,
  `doc/11-team.md`, `Progress.md`, `TESTS.md`, `COMMANDS.md`, the role contracts and policy, and the acceptance evidence
  in `~/Workspace/gamo-studio-artifacts/step20/`. I did not read the author's conversation.
- **Machine:** load 9–10 throughout (5.9 at the lowest), swap full (8191/8191 MB), ~15 GB available, root disk 96 %
  used (21 GB free). No result below depends on wall time.

## Verdict: **not met**

What exists and works: 19 valid role contracts with inputs, output kind, permissions, selection rules, evidence and
escalation; a policy with severities, risk, the gate rule, conflict, budgets and the identity label; the eight
`team.*` commands; packets that withhold the author's notes; refusal of the author's own review and verification
(E_PERMISSION); the assignment token; the not-selected and budget refusals; stale reviews leave the gate unmet; the gate
distinguishes pass / fail / unmet. The tests pass (unit 191/0, team integration 2/2) and catch 16 of 21 non-equivalent
mutations of these rules. The acceptance run is real, its record matches what TEAM.md §7 and Progress say, and nothing in it is
overclaimed: the gate is honestly **unmet**.

Why it is still **not met**: the Step's central rule — *developers cannot approve their own independent gate* — can be
defeated through the CLI in one command each, with no change of identity at all, and a normal parallel run can silently
lose a blocking defect:

1. **H-1** the author sets `trivial: true` on any change (here a high-risk clock/save/code commit) and the gate is
   `pass` with no review at all;
2. **H-2** the author marks an independent QA's blocking defect `rejected`, and the gate counts it as resolved
   (`pass` in one command when the QA's verdict was pass, or as soon as the QA passes the next commit);
3. **H-3** concurrent `team.*` writes lose each other's updates while every caller gets `ok: true`; in 2 of 4 trials
   a QA's `fail` review with a blocker vanished and the gate read `pass`.

Each is small to fix (and the medium findings below are mostly the same shape: a rule that trusts what the caller
declares). After H-1–H-3 are corrected with tests that fail without the fix, and M-1–M-4 are corrected or explicitly
documented as limits, I would expect `met after listed non-blocking corrections`.

## Findings

### H-1 (high) — `trivial: true` lets the author pass its own gate on any change

- **Where:** `gamo-studio/src/core/team.mjs:55` (`if (trivial) return { trivial: true, roles: [] … }`) and
  `team.mjs:112` (`if (run.trivial) return { state: 'pass' … }`); the flag is taken from the author's input at
  `src/features/team/commands.mjs:66,72`.
- **Reproduction** (CLI, temporary home; commit `753fbae2` really changes `src/core/team.mjs`, the gateway and a clock test):
  ```
  GAMO_STUDIO_HOME=<tmp> node gamo-studio/bin/gstudio team.run.start --json '{"task":{"title":"Rewrite the scheduler","requirements":"Rewrite the runner clock and the save format."},"change":{"commit":"753fbae2","paths":["gamo-studio/src/core/team.mjs","gamo-studio/sdk/godot/studio/runner.gd","gamo-studio/src/runtime/clock.mjs"],"kinds":["code","clock","save"],"risk":"high","trivial":true},"author":{"kind":"agent","id":"builder-x","context":"ctx-builder-x"}}'
  ```
- **Expected:** refused (or the flag ignored): the policy defines trivial as "only documentation or comments change, and
  no command, schema, number or rule they describe changes" (`agents/policy.json` `risk.trivial_when`), and `kinds`
  `clock`/`save`, risk `high` and `.mjs`/`.gd` paths contradict it on their face.
- **Actual:** `"roles":[],"trivial":true,"gate":{"state":"pass","why":["a trivial change: no independent role was needed"]}`
  (run `team-20261216t010247-178d1f`). `team.select` with the same input also answers `trivial: true, roles: []`.
  Nothing compares the flag with the paths, the kinds, the risk or the commit's diff, and no test tries.
- **Why it matters:** the issue's "developers cannot approve their own independent gate" and "avoid forcing all roles on
  trivial changes" meet here; the exemption is the bypass. Minimum fix: refuse `trivial` unless every path (preferably
  from `git diff --name-only` of the commit) is documentation, the kinds are at most `docs`, and the risk is `low`; and
  a test that a trivial flag on a code/clock/high change is refused.

### H-2 (high) — the author can reject an independent QA's blocking defect, and the gate then treats it as resolved

- **Where:** `src/core/team.mjs:98-102` (`defectUpdateProblems` only guards `verified`); `team.mjs:114`
  (`x.status !== 'verified' && x.status !== 'rejected'`); `src/features/team/commands.mjs:132-145`.
- **Reproduction A (one author command passes the gate):**
  ```
  run.start (commit b7e3b6e5, paths ["x"], risk low; author builder-x/ctx-builder-x)   → functional-qa, regression-qa
  packet functional-qa, packet regression-qa; both pass b7e3b6e5                       → gate pass
  build.update 753fbae2                                                                → unmet (stale)
  review.record functional-qa (token from the first packet) on 753fbae2: pass          → unmet
  review.record regression-qa on 753fbae2, verdict pass, finding
     {"id":"B1","severity":"blocker","title":"data loss on save","reproduction":"save then load at tick 5","expected":"same state","actual":"inventory empty"}
                                                                                       → gate fail ("defect B1 (blocker) is open")
  team.defect.update {"defect":"B1","status":"rejected","by":{"kind":"agent","id":"builder-x","context":"ctx-builder-x"},"evidence":"wontfix"}
                                                                                       → ok, gate {"state":"pass","why":[]}
  ```
  (run `team-20261216t010713-4e955d`).
- **Reproduction B (the common case):** functional-qa fails `b7e3b6e5` with blocker D1 → author `build.update 753fbae2`
  → author `defect.update D1 rejected` ("not a bug") → both QA roles pass `753fbae2` without ever verifying D1 → gate
  `pass`; D1's history is `open/qa-1, rejected/builder-x` (run `team-20261216t010316-eb7976`).
- **Expected:** the author may answer a defect with evidence or fix it; a disagreement "goes to the role's
  `escalates_to` (the technical director) … who decides and records it" (`agents/policy.json` `conflict`, TEAM.md §5);
  the policy's own gate needs "every blocking defect fixed and re-tested by an independent role"
  (`policy.json` `gate.needs`); the Korean page says the author goes "`fixed`까지만" (only as far as `fixed`) and pass
  needs blocking defects "모두 verified" (`doc/11-team.md:34-35`).
- **Actual:** anyone, the author included, can set `rejected` (and `reopened`, and `verified` — see M-1); a rejected
  blocker no longer blocks. TEAM.md:82 says "verified (or rejected)" without saying who may reject; the policy and the
  Korean page say otherwise. No test covers `rejected`.
- **Also:** the code's own comment says the gate passes when "every blocking defect is fixed and verified"
  (`team.mjs:106`). Mutation M22 (a rejected blocker keeps blocking) is caught by no test.
- **Fix:** only the escalation role (or the owner), with a recorded decision, may reject a blocking or major defect; the
  author never; a test for each.

### H-3 (high) — concurrent `team.*` writes lose updates, report success, and can drop a blocking defect

- **Where:** `src/features/team/commands.mjs:25-32` (`readRun` … modify … `writeRun` = write a temp file and rename; no
  lock, no revision check) — used by `team.packet` (:85-90), `team.review.record` (:106-118), `team.build.update`,
  `team.defect.update`. The codebase already has a cross-process writer lock with fencing
  (`src/core/snapshots.mjs:60 withLock`, also `src/workspace/lease.mjs:13`); the team records do not use it. The policy
  itself plans three agents at once (`agents/policy.json` `budgets.max_parallel_agents: 3`).
- **Reproduction** (no daemon running, which the CLI allows: stateful commands go to the daemon only "when it runs",
  `src/cli/main.mjs:146`): open a medium-risk run of `player.gd` (functional, gameplay, regression QA), issue the three
  packets one by one, record gameplay-qa `pass` and regression-qa `pass`, then **at the same time**:
  `review.record functional-qa pass` **and** `review.record gameplay-qa fail` with finding D9 (blocker). Script:
  `/home/merti/Workspace/gamo-studio-review/step20-review/scripts/` (`g.sh`, `j.mjs`); outputs in `…/conc/race-*`.
- **Expected:** both reviews recorded, or one refused with a retryable error; never a lost write reported as success.
- **Actual:** both commands returned `"ok":true` in all 4 trials, and:
  ```
  trial 1: gate pass, defects 0, reviews gameplay:pass,regression:pass,functional:pass   (gameplay's fail + blocker lost)
  trial 2: gate fail, defects 1, reviews gameplay:pass,regression:pass,gameplay:fail     (functional's pass lost)
  trial 3: gate fail, defects 1, all four reviews kept
  trial 4: gate pass, defects 0, reviews gameplay:pass,regression:pass,functional:pass   (gameplay's fail + blocker lost)
  ```
  Also with three concurrent `review.record` (one carrying a blocker): trial 1 kept only functional-qa's review (the
  blocker lost); with three concurrent `team.packet`: trial 1 kept 2 of 3 assignments, so a reviewer holds a token the
  record never issued and its review will be refused.
- **With a daemon:** when `gstudio daemon.start` serves the home, the same race (4 trials, home
  `…/home-daemon`) kept every review: the daemon serialises the handlers. But the daemon is optional, the team
  integration test runs without one, and the acceptance run's own team home (`step20/team-home/`) holds only `team/` —
  no `gateway.sock`/`gateway.log` — so its records were written the unlocked way.
- **Fix:** take the existing `withLock` around every read-modify-write of a run (or append-only review/defect files),
  and a race test like the ones Step 12 has for snapshots.

### M-1 (medium) — a fix can be "verified" by any identity that is not literally the author's: no assignment, no role, no fix needed

- **Where:** `src/core/team.mjs:80` (`sameIdentity`: exact, case- and space-sensitive string equality), `:98-102`;
  `src/features/team/commands.mjs:138-143` (no token, no role, no status transition check).
- **Reproduction** (run `team-20261216t010346-a175ee`): functional-qa fails `b7e3b6e5` with blocker D1; author
  `build.update 753fbae2`; then, with D1 still **open** (never marked fixed):
  `defect.update {"defect":"D1","status":"verified","by":{"kind":"human","id":"nobody-in-particular","context":"anywhere"},"commit":"753fbae2","evidence":"looks fine to me"}`
  → accepted, history `open/qa-1, verified/nobody-in-particular`. After the author reopens it,
  `{"by":{"kind":"agent","id":"BUILDER-X","context":"CTX-BUILDER-X"}}` (the author's own id and context upper-cased)
  verifies it too.
- **Same for reviews** (run `team-20261216t010258-780d86`): the author's id with different case (`"Builder-X"`, other
  context) and with a trailing space on both id and context (`"builder-x "`, `"ctx-builder-x "`) are both recorded as
  independent gameplay-qa reviews. Changing only one field exactly (id kept, or context kept) is refused, as tested.
- **Expected:** COMMANDS.md and the command summary say "only an independent reviewer verifies the fix"; a verification
  should at least quote an assignment of an independent role of this run (as a review must), start from `fixed`, and
  compare identities after trimming and case-folding.
- **Actual:** "not the author's exact strings" is the only check. (Identities are self-declared — TEAM.md §8 says so —
  but the cheap checks that make an honest mistake impossible are missing.)

### M-2 (medium) — role selection trusts the declared paths, kinds and risk; the commit is never consulted, and the policy's `high_when` is not applied

- **Where:** `src/core/team.mjs:53-66`, `src/features/team/commands.mjs:72` (selection from `inp.change` only) and
  `:127-128` (`build.update` never re-selects for the new commit); `agents/policy.json` `risk.high_when` is read by no
  code (`grep -rn high_when src` → nothing).
- **Reproduction:** for commit `753fbae2`, the honest paths (`git diff --name-only 753fbae2^ 753fbae2`) with kinds
  `code, clock, tests` and risk high select **6** roles: functional, gameplay, performance, regression, time QA and the
  technical director. The same commit opened as `{"commit":"753fbae2","paths":["README.md"],"kinds":[],"risk":"low"}`
  or with no paths at all gets **2**: functional-qa and regression-qa (runs `team-20261216t010401-40def3`,
  `team-20261216t010402-8ade45`).
- **Expected:** paths derived from (or at least checked against) the commit's diff; risk at least `high` when the policy
  says so (clock, save, release, more than one game); re-selection when a fix commit touches new areas.
- **Actual:** under-declaring is silent; the run record has no trace that the declared paths differ from the commit.

### M-3 (medium) — escalation and conflict resolution have no command; a spent budget leaves a run stuck, and a new run for the same commit starts clean

- **Where:** policy `conflict` and `budgets` (`agents/policy.json`), TEAM.md §5/§6; the eight commands
  (`src/features/team/commands.mjs`) have no decision/escalation record; `gateState` ignores non-independent roles; the
  technical director can only record when selected (risk high).
- **Reproduction** (run `team-20261216t010545-6a6c5b`): three gameplay-qa reviews, the fourth refused "has used its 3
  attempts: escalate to designer" — but the designer is not selected for the run and cannot record; after
  `build.update` and a fresh packet the review on the new commit is refused the same way; the gate stays
  `fail`/`unmet` forever. The author then opens `team.run.start` for the same commit again: a fresh run, fresh budgets,
  no defects, no link to the first (`team-20261216t010654-9a8b2a`), or with `trivial` a `pass`
  (`team-20261216t010654-636260`). There is no `team.runs` (`E_UNKNOWN_COMMAND`), so nobody can see through the CLI that
  a commit already has a failing run.
- **Expected:** "a disagreement … goes to the role's escalates_to … who decides and records it"; "a role that needed
  more attempts than this escalates instead of trying again"; run manifests discoverable through the CLI.
- **Actual:** escalation is a sentence in an error message; the only exits are H-2's `rejected` (anyone) or a new run.

### M-4 (medium) — the rule the acceptance rests on ("blocked is unmet, never pass") and the role-bound token are not tested

- **Where:** `src/core/team.mjs:119` (`if (last.verdict !== 'pass')`); `tests/unit/team20.test.mjs` and
  `tests/integration/team20.test.mjs` never record a `blocked` verdict.
- **Reproduction:** mutation M06 (`if (last.verdict === 'fail')`, i.e. a `blocked` review counts as passing) — both
  team test files still pass (see the mutation table).
- **Expected:** TEAM.md §7's gate (`unmet` because regression-qa is `blocked`) is guarded by a test.
- **Actual:** a regression to "blocked passes" would turn the acceptance's honest `unmet` into `pass` unnoticed.
- **Same gap:** M20 (a review may quote *any* role's token: `Object.values(r.assignments).flat()`) passes both test
  files — the "wrong role's assignment" rule is enforced today (I checked it through the CLI, F1 below) but nothing
  guards it. M13 (a `fail` verdict without a blocking defect no longer fails the gate) and M19 (a packet for an
  unselected QA role) are also uncaught; both stay non-pass / are refused later, so they are low on their own.

### Low findings

- **L-1 A review can pass with a blocker in it.** `review.record` accepts `verdict: "pass"` with a `blocker` finding
  (`src/core/team.mjs:84-95` checks no consistency). Together with H-2 this is the one-command bypass of H-2-A.
- **L-2 The assignment token is bound to neither the commit nor the reviewer, and is reusable.** A token issued with the
  packet of `b7e3b6e5` was accepted for a review of `753fbae2` (`commands.mjs:109`; the assignment records a commit that
  is never compared); one token served two reviews. TEAM.md §6 says the token is a binding, not a secret — but it does
  not even bind the commit the packet handed out.
- **L-3 The verifier is never handed the defect.** No QA role `sees` `defects` (all nine contracts), so a retest packet
  withholds the very defect to verify (`step20/packet2-gameplay-qa.json`: `withheld: ["defects","author_notes"]`). The
  acceptance worked because the same agent remembered D1; a fresh-context verifier would have to find it through
  `team.gate`, which shows every defect to anyone.
- **L-4 Duplicate defect ids are accepted.** A second review's finding `B1` (minor) is added beside an existing `B1`
  (blocker); `team.defect.update B1` can only ever reach the first (`commands.mjs:115,138`). Fails closed for a blocker
  behind a minor, but the record is ambiguous.
- **L-5 Run records have no schema or integrity check.** A truncated record gives `E_INTERNAL` with a stack trace
  (`SyntaxError … at readRun`, `commands.mjs:27`), a record without `roles` gives `E_INTERNAL` (`TypeError … gateState`,
  `team.mjs:115`); neither code is in the commands' declared errors. A non-trivial record with `"roles":[]` gives gate
  `pass` with no review (`team.mjs:115-121` does not require at least one independent role). Records are rewritten in
  place with no checksum, while the Global contract asks for immutable evidence.
- **L-6 A missing contract is referenced.** `architecture/contracts/role.schema.json` (output `kind` description) cites
  `contracts/team-review.schema.json`, which does not exist; the review shape lives only in the command's input schema.
- **L-7 One budget is policy text only.** `max_parallel_agents: 3` is enforced nowhere (Studio starts no agents);
  TEAM.md §6 lists it under "Budgets" beside the enforced attempts limit without saying so. The only enforced resource
  budget is three recorded reviews per role per run (and M-3 shows it resets with a new run).
- **L-8 The docs disagree on `rejected`.** TEAM.md:82 "verified (or rejected)"; `doc/11-team.md:35` "모두 verified";
  `policy.json` `gate.needs` "fixed and re-tested by an independent role".
- **L-9 Part of the acceptance evidence lives outside the evidence folder.** `qa-review/SHA256SUMS` lists 225 files;
  from `~/Workspace/gamo-studio-artifacts/step20/qa-review` 145 verify and 80 are missing; all 225 verify only from the
  reviewer's scratch folder `/home/merti/Workspace/gamo-studio-review/step20-qa`. The missing ones include D1's own
  reproduction scenario (`home/scenarios/…/library/qa-dash-cooldown-refuses.json`), which D1's record cites. Copy them
  (or the whole folder) into the artifacts before the scratch folder is cleaned.
- **L-10 Orchestration is by hand.** The issue asks to "use available Claude Code agent/subagent/command facilities only
  after verifying support; provider-neutral orchestrator". What is built is a provider-neutral *record keeper*: no
  component hands out packets, sequences roles, or limits parallelism, and no role→agent binding is packaged (TEAM.md
  §6/§8 say this). Acceptable as a stated design choice, but it should be listed as a gap, not only implied.

### Observations on the acceptance run (no defect)

- The record (`team-home/team/runs/team-20261215t233555-31e44a.json`) matches TEAM.md §7, Progress and the doc page:
  builds `371452b9` → `71349d08`; gameplay-qa `fail` on `371452b9` with D1 (blocker) and D2 (minor) at 23:57:42; D1
  `fixed` by the author 00:00:59; the author's own `verified` refused (`author-self-verify-refused.log`, E_PERMISSION);
  fresh packets for all three roles at 00:32:30–32; D1 `verified` by `gameplay-qa-217427f5` on `71349d08` at
  00:50:35; gameplay-qa and functional-qa `pass`, regression-qa `blocked`. Recomputed with `team.gate` on a copy of the
  team home: `unmet` ("regression-qa: blocked"). Budget remaining for regression-qa: 2, as TEAM.md says.
- Disclosed, and correctly not hidden: the three QA roles were one context (`ctx-qa-217427f5`), so they are
  independent of the author, not of each other; the demo commit's subject said "deliberately broken". I add one more
  thing a reader should weigh: the author also wrote the requirements, which name the exact cooldown rule and value
  ("refused until player.dash_cooldown_ticks game ticks have passed (the data says 30)"), and the change is a one-line
  diff the reviewer read (`QA.md` quotes `cooldown -= 2`). The run proves the recording, refusal and retest machinery
  on a real defect; it says little about detection power. The QA's measurements themselves are solid (hand play,
  scenarios that fail on the change and pass on the base, every speed, a reproduced failure package, controls that
  fail on broken variants).
- D2's fix holds: `T-CLK-DOMAIN` (taps at +10, +29, +30) fails on the broken player and passes on the good one — I
  re-ran both (below).
- ROADMAP still says "acceptance run … in progress" for Step 20 while TEAM.md §7 records it concluded with gate unmet;
  both are defensible (regression-qa awaits a quiet-load run), but the wording could match.

## Mutations (each applied alone in my worktree, then `git checkout --` the file)

Runner: `scripts/runmut.sh` (applies one exact replacement from `scripts/mutations.json`, refusing unless it matches
exactly once; runs `node --test --test-concurrency=1 tests/unit/team20.test.mjs` and
`node --test --test-concurrency=1 tests/integration/team20.test.mjs`; restores with `git checkout --`). Per-mutation
logs in `/home/merti/Workspace/gamo-studio-review/step20-review/mut/`. After the run `git status` showed only the
`node_modules` symlink.

| # | Rule broken (file) | Mutation | Caught by |
|---|---|---|---|
| M01 | the author's context counts as the author (`team.mjs:80`) | compare `id` only | unit T-TEAM-REVIEW |
| M02 | no self-review for an independent role (`team.mjs:87`) | check disabled | unit T-TEAM-REVIEW, T-TEAM-FLOW |
| M03 | the author never verifies its fix (`team.mjs:99`) | check disabled | unit T-TEAM-REVIEW, T-TEAM-FLOW |
| M04 | a review of another commit does not count (`team.mjs:118`) | check disabled | unit T-TEAM-GATE, T-TEAM-FLOW |
| M05 | fixed is not verified (`team.mjs:114`) | `fixed` treated as resolved | unit T-TEAM-GATE |
| M06 | **blocked leaves the gate unmet** (`team.mjs:119`) | `!== 'pass'` → `=== 'fail'` | **not caught** |
| M07 | three attempts per role (`team.mjs:89`) | `>=` → `>` | unit T-TEAM-REVIEW |
| M08 | no author notes in an independent packet (`team.mjs` packetFor) | always include them | unit T-TEAM-PACKET, T-TEAM-FLOW |
| M09 | an unselected role is refused (`team.mjs:86`) | check disabled | unit T-TEAM-REVIEW |
| M10 | the gate reads a role's latest review (`team.mjs:116`) | first review instead | unit T-TEAM-GATE, T-TEAM-FLOW |
| M11 | major blocks the gate (`team.mjs:110`) | only `blocker` blocks | unit T-TEAM-GATE |
| M12 | an open blocking defect fails the gate (`team.mjs:114`) | `failed = true` removed | unit T-TEAM-GATE |
| M13 | a `fail` verdict fails the gate (`team.mjs:119`) | `failed = true` removed | **not caught** (gate becomes unmet: still not pass) |
| M14 | a QA role writes nothing (`team.mjs` roleProblems) | check disabled | unit T-TEAM-ROLES |
| M15 | builders are never selected (`team.mjs` selectRoles) | builder skip removed | unit T-TEAM-SELECT, T-TEAM-FLOW |
| M16 | a defect needs a reproduction (`team.mjs:91`) | check disabled | unit T-TEAM-REVIEW |
| M17 | an independent review quotes its token (`commands.mjs:110`) | check disabled | T-TEAM-FLOW |
| M18 | a fix is verified on the commit under review (`commands.mjs:141`) | check disabled | T-TEAM-FLOW |
| M19 | no packet for an unselected QA role (`commands.mjs:87`) | check disabled | **not caught** (the review is still refused as not selected) |
| M20 | **the token is the role's own** (`commands.mjs:109`) | any role's token accepted | **not caught** |
| M21 | a trivial run passes (`team.mjs:112`) | shortcut disabled | not caught — *equivalent*: a trivial run has `roles: []`, which passes anyway |
| M22 | (probe) a `rejected` blocker stops blocking (`team.mjs:114`) | `rejected` keeps blocking | **not caught**: no test exercises `rejected` (H-2) |

Caught: 16 of 21 non-equivalent mutations. The core identity, verification, staleness, budget, packet and evidence
rules are guarded, several at both levels. Not guarded: blocked → unmet (M06), the role-bound token (M20), `rejected`
(M22), fail-without-defect (M13), packets for unselected roles (M19).

## Commands run and key output

Paths: `R=/home/merti/Workspace/gamo-studio-review/step20-review`, worktree `$R/wt`, `W=$R/wt/gamo-studio`.
`GAMO_STUDIO_TEST_TMP=$R/tmp` for every test run. The CLI helper `$R/scripts/g.sh <command> '<json>'` runs
`node $W/bin/gstudio <command> --json '<json>' --ndjson --no-log` with `GAMO_STUDIO_HOME=$R/home` (unless set) and
prints the last envelope; `$R/scripts/j.mjs` extracts a field. Author in every attack:
`{"kind":"agent","id":"builder-x","context":"ctx-builder-x"}`.

**Setup and reading**
- `free -m; df -h /; uptime` → swap 8191/8191 used, 15.3 GB available, `/` 96 % (21 GB free), load 10.2.
- `git -C /home/merti/Workspace/gamo-studio-wt worktree add --detach $R/wt 4ef37b16` → `HEAD is now at 4ef37b16`;
  `ln -s …/gamo-studio-wt/gamo-studio/node_modules $W/node_modules`.
- `gh issue view 216 --repo 7bvcxz/gamo`, `gh issue view 196 --repo 7bvcxz/gamo` → requirements read.
- `git show --stat 753fbae2`, `git show --stat 4ef37b16`; `git log step20-broken-demo -3` → `371452b9` subject
  "DEMO (Step 20, never pushed): a deliberately broken reference change …"; `git rev-parse b7e3b6e5^{tree} 71349d08^{tree}`
  → both `23db8295…` (the fix is an exact revert).

**Tests**
- `cd $W && node --test --test-concurrency=1 --test-reporter=spec "tests/unit/**/*.test.mjs"` (00:58–01:01, load 9.0)
  → `tests 191, pass 191, fail 0` (`$R/unit.log`).
- `node --test --test-concurrency=1 --test-reporter=spec tests/integration/team20.test.mjs` (load 8.7) →
  T-TEAM-FLOW ✔, T-TEAM-TRIVIAL-ROLES ✔, `pass 2 fail 0` (`$R/int-team20.log`).
- `node --test --test-concurrency=1 --test-name-pattern="^T-CLK-DOMAIN" tests/integration/clock.test.mjs` (load 7.6)
  → ✔, pass 1 (`$R/clk-good.log`).
- Same, with `player.gd` from `371452b9` (`git show 371452b9:gamo-studio/reference/sandbox/scripts/player.gd > …`)
  (load 10.5) → ✖ `1x: the cooldown is exactly 30 ticks …  + 129  - 130` (`$R/clk-broken-newtest.log`).
- Same broken player with `b7e3b6e5`'s `clock.test.mjs` (load 11.0) → ✔ pass 1: the old test could not see the halved
  cooldown (D2 confirmed) (`$R/clk-broken-oldtest.log`). Both files restored with `git checkout --`.
- `node tools/docs/commands.mjs` in my worktree → rewrote `architecture/COMMANDS.md`, `git status` unchanged: the
  committed command reference matches the registry.
- Mutations: `$R/scripts/runmut.sh` and `MUTS=$R/scripts/mutations2.json $R/scripts/runmut.sh` → table above
  (`$R/mutations.log`).

**Attacks through the CLI** (runs in `$R/home`, except where noted)
- A1 `team.run.start` trivial on commit `753fbae2`, kinds code/clock/save, risk high → `roles: [], gate pass`
  (`team-20261216t010247-178d1f`). A2 `team.select` same → `trivial: true, roles: []`. (H-1)
- B1 review as `{"id":"Builder-X","context":"ctx-other"}` → recorded. B2 `{"id":"builder-x ","context":"ctx-builder-x "}`
  → recorded. B3 same id, kind human, other context → E_PERMISSION. B4 other id, same context → E_PERMISSION
  (`team-20261216t010258-780d86`). (M-1)
- D author rejects functional-qa's blocker D1, both roles pass the next commit → gate `pass`, D1 history
  `open/qa-1,rejected/builder-x` (`team-20261216t010316-eb7976`). V1–V2 pass verdict with blocker B1, author rejects →
  gate `pass` in one command (`team-20261216t010713-4e955d`). (H-2, L-1)
- C1 `verified` from `open` by `{"kind":"human","id":"nobody-in-particular","context":"anywhere"}` → accepted; C2 after
  the author reopens, `verified` by `BUILDER-X`/`CTX-BUILDER-X` → accepted; C3 commit `4ef37b16~1` → E_SCHEMA (the
  commit must be hex) (`team-20261216t010346-a175ee`). (M-1)
- M1 honest paths of `753fbae2` → 6 roles; M2 `paths:["README.md"]`, risk low → 2 roles
  (`team-20261216t010401-40def3`); M3 no paths → 2 roles (`team-20261216t010402-8ade45`). `team.select` kinds
  clock+save risk low → functional, regression, save, time QA (no technical director, no performance QA; risk high
  adds both); `grep -rn high_when src` → nothing. (M-2)
- Concurrency without a daemon: 3 concurrent `team.packet` → all ok, 2 of 3 assignments kept (trial 1); 3 concurrent
  `team.review.record` (one with a blocker) → all ok, 1 of 3 kept, blocker lost (trial 1); race of functional pass vs
  gameplay fail+blocker after two serial passes → gate `pass` with the blocker lost in trials 1 and 4
  (`team-20261216t010500-60c9d3`, `team-20261216t010522-70671c`). With `gstudio daemon.start` in `$R/home-daemon`:
  4 trials, every review kept; `daemon.stop` afterwards (pid 431951, started and stopped by me). (H-3)
- F1 gameplay-qa review quoting functional-qa's token → E_SCHEMA "quotes the assignment token…"; F2 no token → same;
  F3 made-up `asg-000000000000` → same. G1 packet for unselected save-qa → E_SCHEMA not selected; G2 review for
  save-qa → refused (not selected + no token); G3 packet for unselected builder gameplay-engineer → issued (author
  notes null here); G4 review by it → refused, not selected (`team-20261216t010545-6a6c5b`).
- H1 gameplay-qa attempts 1–3 accepted, 4th → "has used its 3 attempts: escalate to designer"; H3 after
  `build.update` and a fresh packet → refused the same way; gate stays fail/unmet. I1 new run for the same commit →
  fresh, `unmet` with no history (`team-20261216t010654-9a8b2a`); I2 same commit trivial → `pass`
  (`team-20261216t010654-636260`); I3 `gstudio team.runs` → E_UNKNOWN_COMMAND. (M-3)
- T1 token issued with the `b7e3b6e5` packet used for a `753fbae2` review → accepted. V3 a second `B1` (minor)
  beside the first (blocker) → accepted, two `B1` in the record (`team-20261216t010713-4e955d`). (L-2, L-4)
- Odd commits: `--all`, `--git-dir`, `-h -h`, `b7e3b6e5:gamo-studio`, `@{-1}`, `stash`, `../../etc/passwd`,
  `b7e3b6e5 --` → E_PATH "no commit"; `--output=<path>` → E_SCHEMA (length); `HEAD`, `step20-broken-demo`,
  `origin/main` → resolved to full SHAs. Run id `../../../etc/passwd` → E_SCHEMA (pattern); role `../../x` → E_SCHEMA;
  defect `../x` → E_SCHEMA. Nothing written outside the home. (no finding)
- Malformed: `--json '{"run":'` → E_SCHEMA "not valid JSON", exit 2; extra property → E_SCHEMA; truncated run file →
  E_INTERNAL with stack; run file without `roles` → E_INTERNAL; non-trivial run file with `roles: []` → gate pass. (L-5)

**Acceptance evidence**
- `team.gate` on a copy of `step20/team-home` (`$R/acc-home`) → `{"state":"unmet","why":["regression-qa: blocked"]}`;
  reviews `gameplay-qa:fail@371452b9, gameplay-qa:pass@71349d08, functional-qa:pass@71349d08,
  regression-qa:blocked@71349d08`; defects `D1:blocker:verified, D2:minor:fixed`; the copy is byte-identical after.
- Run record vs `qa-review/review-record.json`: same `commands_run`, same verdict. `author-self-verify-refused.log`:
  E_PERMISSION at 00:01:20. `d2-test.log`: ✖ on the broken build (`+129 -130`), ✔ on the good one.
- `sha256sum -c qa-review/SHA256SUMS` from the artifacts folder → 145 of 225 OK, 80 missing (`home/`, `home2/`,
  `home-base/` scenario and package files); from `/home/merti/Workspace/gamo-studio-review/step20-qa` → 225 of 225 OK.
  (L-9)
- `ls -a step20/team-home` → only `team/` (no daemon ever served the acceptance home).

**Clean-up** — `git -C /home/merti/Workspace/gamo-studio-wt worktree remove --force $R/wt` (removed; `worktree list`
no longer shows it); `rm -rf $R/tmp $R/acc-home`; the daemon I started was stopped with `daemon.stop`, and
`ps -eo pid,args | grep step20-review` shows nothing. Kept as evidence (≈1 MB): `$R/home` and `$R/home-daemon` (the
attack runs named above), `$R/conc` (race outputs), `$R/mut` and `$R/mutations.log`, `$R/scripts`, the test logs.
Nothing in `/home/merti/Workspace/gamo-studio-wt` or the artifacts folder was written.

