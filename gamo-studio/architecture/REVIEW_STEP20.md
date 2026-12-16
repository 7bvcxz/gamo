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

## Delta re-review (of `f17f7f53`): not met — and delta-2

The delta re-review (`step20/delta2-review/DELTA.md`, reproduced after the first review below) found H-1 still open by
two routes, M-2 and M-3 partly fixed, and twelve new findings. Every one is corrected:

| Finding | Resolution (delta-2) | Guarded by |
|---|---|---|
| NEW-1 `base` unchecked | a base must be a strict ancestor of the commit; trivial takes no base (its own first parent) | T-TEAM-TRIVIAL-ROLES; D01, D02 |
| NEW-2 trivial survives a new build | `team.build.update` examines the diff from the run's base: trivial lost when not prose, roles re-selected (union); trivial passes only for `trivial_commit` | T-TEAM-TRIVIAL-ROLES, T-TEAM-GATE; D03, D04 |
| NEW-3 supersede across commits | a run is superseded only by a run of the same commit; a run carrying unresolved defects is not trivial | T-TEAM-ESCALATE; D05 |
| NEW-4 checksum optional | the journal (`team/journal.jsonl`): a removed checksum, a rollback, a recomputed checksum, a copied record refused; the limit stated | T-TEAM-CONCURRENT; D06, D07, D08 |
| NEW-5 concurrent starts | the check and the record under the commit's lock | T-TEAM-CONCURRENT (four at once → one); D09 |
| NEW-6 lock errors | `E_REVISION` declared; an empty or garbage lock broken after 5 s | — |
| NEW-7 trivial paths too wide | `*.md` only; never `docs/`, `.claude/`, `TESTS.md`, `SKILL.md` | — |
| NEW-8 auto ids collide | the next free `D<n>` | D14 |
| NEW-9 verification keeps its token | a verification spends it | T-TEAM-FLOW, T-TEAM-REVIEW; D10 |
| NEW-10 owner by label; uphold nothing; grants unbounded | owner is a person; an upheld defect is not rejected; at most two grants per role | T-TEAM-ESCALATE, T-TEAM-REVIEW; D11–D13 |
| NEW-11 test depends on HEAD~1 | a fixed code commit (`753fbae2`) | — |
| NEW-12 gate view | escalations, supersede chain, integrity and revision shown | — |
| D08, D09 (not caught) | D08 (a copied record) is shadowed: the journal check refuses the same record first, so breaking the id check alone changes nothing; D09 (starts without the commit lock) is a race the tests could not lose on this host even with eight concurrent starts — the lock is reasoned, not proven by a test | `step20/delta2-mutations.txt` |
| N01–N13 surviving mutations | each now has a test: another defect's decision, a non-rejection decision, the author reopening, a review with the old commit's token, supersede twice, another role's defect escalated, the commit's files selecting roles, a passed run not holding its commit, NFKC, a fix without a commit, a non-independent token | `step20/delta2-mutations.txt` |

## Delta-2 re-review (of `ff541526`): not met — and delta-3

The delta-2 re-review (`step20-delta2/DELTA2.md`, reproduced at the end of this file) found one high and four medium
findings, five lows and an untested lock change. Every one is corrected; the review's own reproductions were replayed
through the CLI on the commits it named (`step20/delta3/replay.log`):

| Finding | Resolution (delta-3) | Guarded by |
|---|---|---|
| R-1 a trivial run of a failing commit's docs-only child passes | a trivial pass vouches only for its own diff (TEAM.md §3): a trivial run (and `team.select`) is refused while an ancestor — first parent or earlier, merged branches included, by commit or by tree — has an unfinished run no passed non-trivial review of a later build covers; a trivial pass covers nothing; `build.update` drops trivial on such a build | T-TEAM-ANCESTRY, T-TEAM-TRIVIAL-ANCESTRY (`ce710f97` → `cc84ff05c3`); M01–M03 |
| R-2 same tree, tampered record, `build.update` | a commit is matched by id, tree and patch id; an unreadable or deleted run is unfinished and blocks the commits the journal (and the damaged record) give it, and is listed by `team.runs {commit}`; an unattributable record blocks every start; `build.update` refuses a commit another unfinished run reviews; starts and moves share one lock; supersede across an amend or rebase | T-TEAM-SAME-CHANGE; M04–M11 |
| R-3 journal not atomic with the record | `store.mjs`: temporary file, journal line (flushed, under the journal's lock, on a fresh line), rename; a journal ahead of the record is read again under the run's lock (a live writer is waited for); a dead writer's write is rolled forward from its temporary file; a torn line is terminated and skipped | T-TEAM-JOURNAL (order, roll forward, a live writer in another process, a torn line); M12–M16; the reviewer's `jrace.mjs` at 30,000 lines: 96/96 reads, 48/48 starts refused (`step20/delta3/jrace30k*.log`) |
| R-4 T-TEAM-FLOW depends on HEAD | every commit in the integration file is fixed (`b7e3b6e5`, `753fbae2`, `4ef37b16`, `cc84ff05c3`, `d84daacf`); FLOW reviews the roles the gate reports after the new build | team integration 6/6 at the new tree |
| R-5 every read parses the journal | the journal is indexed once per change of the file (only appended lines parsed again; a replaced or truncated file parsed anew) | T-TEAM-SCALE (2,000 runs, 20,000 lines); M17; CLI 0.28–0.42 s and 0.14 s (`step20/delta3/bench.log`) |
| R-6 any unchecksummed record is legacy | legacy only with no checksum, no revision and no journal entry; it never passes and is never stamped by an ordinary write (only superseded) | T-TEAM-LEGACY; M18–M20 |
| R-7 supersede resets budget and roles | roles, attempts and grants carried; a superseded run takes no more records; a trivial run never supersedes a reviewed or failing run | T-TEAM-CARRY, T-TEAM-ESCALATE; M21–M25 |
| R-8 instruction files trivial | `trivial_never` by category and ignoring case: agent and instruction files, dot-folders, every README, test lists, checklists, workflows, decision memos, credits and licences, `.md` under data folders | T-TEAM-TRIVIAL-CHECKED; M28, M29 |
| R-9 doc page and test list lag | `doc/11-team.md` (and `web/lib/generated/doc-groups.json`), TESTS.md (T-TEAM-SUPERSEDE and every new test), Progress | — |
| R-10 inert decisions recorded | a grant past the cap and any decision about an upheld defect refused; the spent-budget refusal says the last verdict stands | T-TEAM-CARRY, T-TEAM-ESCALATE; M26, M27 |
| Observation: the lock change untested | T-LOCK-UNPARSABLE; the comment above `withLock` states the exception; team writes call the lock's fence before their journal line | M30, M31 (the review's R14, R15) |
| Review mutations R01, R04–R06, R08, R10, R13 | each has a test now (R08 through T-TEAM-CARRY, R10 through T-TEAM-LEGACY) | T-TEAM-GUARDS, T-TEAM-CARRY, T-TEAM-LEGACY |
| R11, R12 (not caught) | R11 stays shadowed (the journal refuses a copied record before the id check). R12: starts now take the home's start lock; a race the tests cannot lose on demand, but the scan no longer skips a run being written (T-TEAM-JOURNAL's start during a live write) | `step20/DELTA3-FIXES.md` |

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

---

# Delta re-review (unedited)

# Delta re-review — GAMO Studio Step 20 (#216), corrections `f17f7f53`

- **Reviewer:** an independent re-reviewer (separate context, same model family, launched by the author session). I did not
  write this work and did not read the author's conversation.
- **Under review:** `f17f7f53` (the corrections) on top of `4ef37b16` (judged "not met" in `architecture/REVIEW_STEP20.md`).
- **How:** my own detached worktree of `f17f7f53` (`/home/merti/Workspace/gamo-studio-review/step20-delta/wt`), temporary
  Studio homes under `/home/merti/Workspace/gamo-studio-review/step20-delta/`, the CLI only for every attack
  (`bin/gstudio <cmd> --json … --ndjson --no-log`, no daemon), the unit suite, the team integration test, 18 mutations of
  my own on the new rules.
- **Machine:** load 8–10.5 throughout, swap full (8190/8191 MB), ~16 GB available, `/` 96 % used (21 GB free). No result
  below depends on wall time except the timings, which are labelled.

## Verdict: **not met**

H-3 (lost updates) is fixed and holds with 18 concurrent writers; H-2 (the author rejecting a blocker) is fixed for the
author's own identity; M-1, M-4 and most lows are fixed and tested. But **H-1 is not fixed**: the author can still pass
its own gate on a high-risk code commit with no review at all, through the CLI, with its own identity, in one command
(`change.base`, NEW-1) or two (`team.build.update` on a trivial run, NEW-2). The same two holes re-open M-2. The M-3
guarantee ("a commit with an unfinished run cannot get a clean new run") can be laundered through `supersedes`
(NEW-3), and the integrity check that H-3/L-5 rely on is skipped when the `checksum` key is simply deleted (NEW-4) — both
contradicting what TEAM.md §5 and `doc/11-team.md` now state.

What would make it `met after listed non-blocking corrections`: NEW-1 and NEW-2 closed with tests that fail without the
fix (trivial checked against the first-parent diff — or `base` refused unless trivial is re-checked against the first
parent too — and `build.update` re-examining the new commit: a trivial run refuses a non-trivial commit, a non-trivial
run re-selects), NEW-3 and NEW-4 closed or their claims withdrawn from TEAM.md/doc page; the rest can be listed. The tests also guard
less than "16 of 16 caught" suggests: 15 of my 18 mutations of the delta's rules survive both team test files,
including H-2's decision rule (N01, N02) and the review token's commit binding that TESTS.md says is tested (N04).

## First-review findings

| Finding | Status | Evidence |
|---|---|---|
| H-1 trivial on the author's word | **not fixed** | The original attack (A1: 753fbae2, kinds code/clock/save, risk high) and honest-looking variants (docs/low on 753fbae2; the mixed docs+code commit f17f7f53; a mixed `.md`+`.gd` commit; `base` = the commit itself) are refused (`E_SCHEMA not a trivial change …`, `no_diff`). But `change.base` is any commit the author names: trivial on `783955cf` (15 files: `popcorn-glory/project.godot`, `export_presets.cfg`, data, rules code) with `base` = its docs-only child → `trivial: true, roles: [], gate pass` (NEW-1). And a trivial run on a docs-only commit followed by `team.build.update` to 753fbae2/783955cf → gate `pass` for the code commit (NEW-2). |
| H-2 author rejects a blocker | fixed | Author `rejected` → `E_PERMISSION` (self_review + not_finder); author with a forged `decision: esc-1` → refused; another identity quoting a nonexistent decision → refused; another identity quoting B2's real decision `esc-1` for B1 → refused; author escalating (as `owner`) → `E_PERMISSION`; `as_role: release-manager` for functional-qa → `E_PERMISSION` (run `team-20261216t014729-a04cbb`, home `home`). Residual (NEW-10, low): any non-author identity can decide as `owner`, and the author's id with a Cyrillic `і` (`buіlder-x`) is a non-author identity: it escalated as owner (`esc-3`) and rejected B1 — the stated self-declared-identity limit, not a regression. |
| H-3 lost updates | fixed | 2 trials × (18 concurrent `team.packet`, 9 concurrent `team.review.record` with 2 blockers, 8 mixed writers: 2 `defect.update fixed`, 2 `team.escalate`, 4 `team.packet`): every call `ok`, every update kept (18 then 22 assignments, 9 reviews, 2 defects fixed, 2 escalations, revision 36). New low NEW-6: past 2 s of contention the caller gets `E_INTERNAL` (undeclared `E_REVISION`). |
| M-1 verification by anyone | fixed | Only `fixed` → `verified` (transition); author's id upper-cased/spaced → `E_PERMISSION` (unit + integration); verification needs a token of this run for the commit under review (run A's token in run B → refused; another commit's → refused). NFKC folds full-width `ｂｕｉｌｄｅｒ－ｘ` and a trailing BOM; it does not fold lookalikes (`і`, ZWSP, U+2011, soft hyphen) — consistent with self-declared identities. Residual (NEW-9, low): the token is not marked used by a verification. |
| M-2 commit never consulted | **partly fixed** | Default base: actual files join the declared ones (`undeclared_paths` recorded) and `high_paths` raise the risk (753fbae2 with no declaration → 4 roles, risk high, "touches gamo-studio/src/gateway/compose.mjs"). But `base: "4ef37b16"` (753fbae2's child) → 2 roles, risk low (NEW-1); a low-risk run on 9990d570 then `build.update 753fbae2` keeps 3 roles, risk low, `actual_paths` of the old commit (NEW-2). |
| M-3 escalation / clean restarts | **partly fixed** | `team.escalate`, `team.runs`, `supersedes` exist and work; a second plain run of a commit with a failing run → refused. But: superseding with a run of an unrelated (trivial) commit carries the open defect into a run that passes, after which a fresh run of the original commit starts clean (NEW-3); a damaged record is skipped and the commit starts clean (NEW-4 I6); concurrent `run.start` makes 3 unfinished runs of one commit (NEW-5); `uphold_defect` decides nothing (NEW-10). |
| M-4 untested rules | fixed | Blocked → unmet (unit line 98–99), fail alone fails (line 100), another role's token / used token (integration lines 46, 51) are asserted; the author's mutations M5–M7 and my N04 cover the token's commit binding. A packet for an unselected QA role (first review's M19) is still untested, low on its own. |
| L-1 pass with a blocker | fixed | `inconsistent`, unit and integration. |
| L-2 token not bound | fixed | Another run's token, another commit's token, a used token → refused through the CLI (T1, T2, T4). Verification does not consume the token (NEW-9). |
| L-3 verifier not handed the defect | fixed | Retest packet `to_verify: ["D1"]` (integration line 57). |
| L-4 duplicate defect ids | **partly fixed** | Explicit duplicates refused. An auto id collides with an explicit one: a review with `[{no id, minor}, {id "D3", blocker}]` in a run holding 2 defects records two `D3`; `defect.update D3` always reaches the minor one, so the blocker can never be fixed, verified or rejected (NEW-8). |
| L-5 records unchecked | **partly fixed** | Truncated → `E_SCHEMA`; no `roles` → `E_SCHEMA`; non-trivial with no independent role → unmet. The checksum is skipped when absent (NEW-4). |
| L-6 missing contract | fixed | `role.schema.json` output `kind` now cites the `team.review.record` input. |
| L-7 budget only text | fixed | Policy note and TEAM.md §6 say `max_parallel_agents` is not enforced. |
| L-8 docs disagree on `rejected` | fixed | TEAM.md §5, `doc/11-team.md`, `policy.json` `gate.needs` say the same rule. |
| L-9 evidence outside the folder | fixed | `step20/qa-review-full/`: `sha256sum -c SHA256SUMS` → 225/225 OK. |
| L-10 orchestration by hand | fixed | Stated as a gap in TEAM.md §8, with the detection-power caveat. |

## New findings

### NEW-1 (high) — `change.base` is the author's choice and is not checked: trivial (and the risk) are measured against any commit the author names

- **Where:** `gamo-studio/src/features/team/commands.mjs:59` (`changedPaths(ctx, commit, change.base ? commitOf(ctx, change.base) : null)`),
  input `:103` (`base`, "the commit the change is measured against"), also `team.select` `:91,96`.
- **Reproduction** (home `/home/merti/Workspace/gamo-studio-review/step20-delta/home`):
  ```
  git diff --name-only 783955cf^ 783955cf   # 15 files: popcorn-glory/project.godot, popcorn-glory/export_presets.cfg (both risk.high_paths),
                                            # data/economy.json, data/machines.json, variants/factory/factory_rules.gd, …
  git diff --name-only 9bdcd79db4 783955cf  # Progress.md, popcorn-glory/PROGRESS.md  (9bdcd79db4 is 783955cf's docs-only child)
  GAMO_STUDIO_HOME=<tmp> node gamo-studio/bin/gstudio team.run.start --json '{"task":{"title":"A typo","requirements":"Fix a typo in a document."},"change":{"commit":"783955cf","base":"9bdcd79db4","paths":["Progress.md"],"kinds":["docs"],"risk":"low","trivial":true},"author":{"kind":"agent","id":"builder-x","context":"ctx-builder-x"}}' --ndjson --no-log
  ```
- **Expected:** refused — the resolution table says trivial is "checked against the commit's own diff"; this commit's own
  diff touches two `high_paths` files and game code.
- **Actual:** `{"trivial":true,"roles":[],"gate":{"state":"pass"},"actual_paths":["Progress.md","popcorn-glory/PROGRESS.md"],"risk":{"risk":"low","raised":false}}`
  (run `team-20261216t014654-2af2e0`). For any code commit, one docs-only commit on top is a usable `base`; here the
  history already had one. The same `base` lowers selection: `team.select {"commit":"753fbae2","base":"4ef37b16"}` → 2
  roles, risk low, against 4 roles, risk high without it.
- **Tests:** no test passes `base`.

### NEW-2 (high) — a trivial run stays trivial after `team.build.update` to any commit; a non-trivial run is never re-selected

- **Where:** `commands.mjs:183` (`build.update` sets `change.build` and appends to `builds`; nothing re-examines the new
  commit) and `src/core/team.mjs:179` (`gateState` returns `pass` for `run.trivial` before it looks at the build, the
  defects or the reviews).
- **Reproduction:**
  ```
  team.run.start  {"change":{"commit":"cc84ff05c3","kinds":["docs"],"trivial":true},"author":builder-x,…}   → ok (a real docs-only commit), run team-20261216t014704-681c39
  team.build.update {"run":"team-20261216t014704-681c39","commit":"753fbae2","by":builder-x}             → gate pass
  team.build.update {"run":"team-20261216t014704-681c39","commit":"783955cf","by":builder-x}             → gate pass
  team.runs {"commit":"783955cf"}  → both runs above listed for 783955cf with gate "pass"
  ```
  Non-trivial: a run on `9990d570` (roles functional, gameplay, regression; risk low), `build.update 753fbae2` → roles,
  risk and `actual_paths` unchanged; the gateway change never gets performance QA or the technical director.
- **Expected:** a new commit under review is examined like the first: refused for a trivial run unless it is trivial
  itself; roles and risk re-selected (only ever raised) for a non-trivial run (the first review's M-2 "re-selection when
  a fix commit touches new areas").
- **Actual:** as above. No test calls `build.update` on a trivial run.

### NEW-3 (medium) — `supersedes` launders a failing run: its open defects move into a run of any other commit (a trivial one passes with them), and the original commit then starts clean

- **Where:** `commands.mjs:113-121` (the unfinished-run check keys on `builds`; `supersedes` accepts any run, of any
  commit, by anyone) and `team.mjs:179` (a trivial run is `pass` whatever its defects).
- **Reproduction** (home `home`): run R1 `team-20261216t014729-a04cbb` on `ce710f97`, functional-qa `fail` with B1
  (blocker) and B2 (major); B1 later rejected through a decision, B2 open; gate `fail`.
  ```
  team.run.start {"change":{"commit":"669319e5c9","kinds":["docs"],"trivial":true},"author":builder-x,"supersedes":"team-20261216t014729-a04cbb"}
      → R2 team-20261216t014815-02c5d9: carried ["B2"], trivial, gate pass   (team.gate R2: defects ["B2:major:open"], gate pass)
  team.run.start {"change":{"commit":"ce710f97","kinds":["code"]},"author":builder-x}
      → R3 team-20261216t014816-6ee196: carried [], gate unmet — a clean run of the commit R1 failed
  ```
- **Expected:** (TEAM.md §5, doc page §6) "A commit with an unfinished run (gate not pass) cannot get a clean new run …
  every unresolved defect comes along" — a superseding run reviews the same commit (or its successor), and carried
  blocking defects keep any run, trivial or not, from passing.
- **Actual:** as above; `team.runs {"commit":"ce710f97"}` shows R1 `fail` superseded by R2, and R3 `unmet` with no
  defects. Superseding twice is refused correctly (`… is already superseded by …`), also under 4 concurrent supersedes.

### NEW-4 (medium) — the record checksum is optional: delete the key and any edit is accepted, then re-stamped by the next write

- **Where:** `commands.mjs:34` (`if (r.checksum) { … }`; a record without the key is read as is). The key is optional
  because pre-delta records (the acceptance run's) have none.
- **Reproduction** (home `home-int`, run `team-20261216t014857-eda4a7`, gate `fail`: gameplay-qa `fail`, B1 blocker
  open): edit the file — `defects: []`, the failing review replaced by a passing one, `checksum` deleted →
  `team.gate` → `{"state":"pass","why":[]}`; `team.build.update` (same commit) → ok; the file now has `revision: 8` and a
  valid checksum: the edit is laundered into a genuine-looking record.
- **Expected:** TEAM.md §5 "a record changed outside `team.*` … is refused (`E_CHECK_FAILED`)", doc page "`team.*` 밖에서
  고친 기록은 거부된다".
- **What the integrity check does and does not protect against** (all reproduced in `home-int`):
  - protects: accidental damage (truncation → `E_SCHEMA`), a naive edit that keeps the old checksum (`E_CHECK_FAILED`,
    tested), a record without a run's shape (`E_SCHEMA`);
  - does not: a deleted `checksum` key (above); a checksum recomputed by hand — it is an unkeyed SHA-256 of the
    canonical JSON, so an edit that removed B1 and turned the fail into a pass read `pass` (I2); a rollback to an earlier
    genuine revision (the copy taken before the failing review read `unmet` with the review and blocker gone; nothing
    checks that `revision` only grows) (I3); another run's whole record copied over this run's file —
    `team.gate --run <eda4a7>` answered for the copied passing run and a following write went to the *other* run's file,
    because `readRun` never compares the record's `id` with the file name and `writeRun` writes to the id (I4); a
    damaged or deleted record — `team.run.start` skips unreadable runs (`catch { return null; }`, `:113`), so the commit
    started clean (I6; `team.runs` does list the damaged run with its error).
  - So it is tamper-*evidence* for honest mistakes, not tamper-proofing; the docs should say that, and the key should be
    required for records that have a `revision`.

### NEW-5 (low–medium) — "one unfinished run per commit" is not atomic

- **Where:** `commands.mjs:113-125`: the scan of earlier runs and the write of the new run are outside any lock.
- **Reproduction:** `scripts/race-start.mjs`: 4 concurrent `team.run.start` for `9990d570`, no `supersedes`, fresh home →
  trial 1: 3 ok (`…4b1a89`, `…d206a9`, `…118944`) + 1 refused; trial 2: 3 ok + 1 refused.
- **Expected:** one run, the others refused. **Actual:** three unfinished runs of one commit; an author can keep the run
  whose QA passed.

### NEW-6 (low) — lock contention past 2 s is reported as a Studio defect (`E_INTERNAL`), and an unparsable lock is never broken

- **Where:** `commands.mjs:78` (team errors: `E_SCHEMA, E_PATH, E_UNSUPPORTED, E_CHECK_FAILED` [+`E_PERMISSION`]);
  `withLock` (`src/core/snapshots.mjs:63-82`) throws `E_REVISION` after ~2 s, `E_RUNTIME` on other fs errors.
- **Reproduction:** a lock file `<run>.json.lock` held by a live process of mine (`sleep 60`, token with its pid and start
  time) → `team.packet` after 2981 ms: `E_INTERNAL team.packet failed with E_REVISION, which it does not declare (a Studio
  defect)`; same for `team.defect.update`. Holder killed → the next call breaks the stale lock and succeeds (correct). An
  empty lock file (a writer that died between `open` and `write`) or one with garbage → every write `E_INTERNAL`, forever,
  until removed by hand (pid parses as NaN, so the holder counts as alive). Reads (`team.gate`) take no lock and work.
- **Expected:** a declared, retryable `E_REVISION`. In my race trials no call waited 2 s, so this needs a slow holder.

### NEW-7 (medium) — `risk.trivial_paths` admits published site code and agent instructions as "prose"

- **Where:** `agents/policy.json:15` (`"trivial_paths": ["**/*.md", "**/*.txt"]`).
- **Reproduction:** `trivialProblems({kinds:['docs'],risk:'low'}, files, policy)` → `[]` (trivial) for
  `docs/__next._full.txt` and `docs/motorio/doc/__next._full.txt` (Next.js RSC payloads that GitHub Pages serves; they
  name the JS chunks to load — about 300 of the 317 tracked `.txt` files are these), `.claude/skills/goal/SKILL.md` (the
  autonomous development loop's instructions), `gamo-studio/TESTS.md` and `motorio/TESTS.md` (the test lists the rules
  call single sources), `quadrillion-corn/assets/fonts/OFL.txt` (a shipped font's licence).
- **Expected:** prose that "describes no command, number or rule" (`trivial_when`); build output under `docs/` and agent
  instructions are neither. **Actual:** a commit touching only those files takes no review.

### NEW-8 (low) — auto-numbered defect ids still collide (L-4 remains for unnamed findings); a colliding blocker can never be resolved

- **Where:** `commands.mjs:169` (`id: f.id ?? \`D${r.defects.length + i + 1}\``); `team.mjs:139-140` checks explicit ids
  only.
- **Reproduction** (home `home-tok`, run `team-20261216t015249-5327e4`, holding B1 and B2): functional-qa `fail` with
  findings `[{severity minor, no id}, {id "D3", severity blocker}]` → recorded defects `D3:minor`, `D3:blocker`;
  `team.defect.update D3 rejected` by its finder → `D3:minor:rejected`; `D3:blocker` stays `open` and unreachable (fix,
  verify and reject all address the first `D3`). The gate can only be `fail` until the run is superseded. The same happens
  when a later unnamed finding's `D<n>` equals an earlier explicit id.
- **Expected:** `duplicate_defect` (or ids generated to be unique).

### NEW-9 (low) — a verification does not consume its token and is not tied to the packet's holder

- **Where:** `team.mjs:163-166` (finds the token, checks commit and independence; never checks or sets `used`).
- **Reproduction** (home `home-tok`, run `…5327e4`): gameplay-qa's token `asg-478d853b0235`, already spent on its failing
  review, verified both B1 and B2 for an identity `someone` that had received no packet, on the commit the defects were
  found on (the author's "fix" named that same commit). A third review with that token was refused (`already answered`).
- **Expected:** TEAM.md §4 "one packet, one review"; a verification is a re-test, so it should spend a fresh token (or
  say in TEAM.md that verifying does not).

### NEW-10 (low) — escalation authority is a label the caller declares; `uphold_defect` decides nothing; grants are unbounded

- **Where:** `commands.mjs:219` (`as_role` must equal `escalates_to` or `"owner"`, any non-author identity may claim
  either; no assignment), `team.mjs:157-161` (an uphold is never consulted), `team.mjs:131` (one more attempt per
  `extra_attempt`, no cap).
- **Reproduction** (run `…a04cbb`): `esc-2` `uphold_defect B1` by `td` as technical-director, then `esc-3`
  `reject_defect B1` by `{"id":"buіlder-x","context":"ctx-buіlder-x"}` (Cyrillic і) as `owner` → accepted; B1 `rejected`
  quoting `esc-3` → gate no longer lists B1.
- **Expected:** a decision bound to the decider's role at least as strongly as a review is (an assignment), and an upheld
  defect not rejectable except by a later decision of the same authority. Within the documented limit that identities
  are self-declared (TEAM.md §8), so low.

### NEW-11 (low) — T-TEAM-TRIVIAL-ROLES depends on what `HEAD~1` happens to be

- **Where:** `tests/integration/team20.test.mjs:25,92-94`: the "lie" uses `c1 = HEAD~1`, commented "Studio code". At
  `f17f7f53`, `HEAD~1` is `4ef37b16`, a docs commit (`Progress.md`, `architecture/*.md`, `doc/*.md`,
  `web/lib/generated/doc-groups.json`); it is refused only because of `architecture/**` and the JSON file. On a checkout
  whose `HEAD~1` changes only allowed `.md` files, the assertion fails although the code is right. Use a fixed code commit.

### NEW-12 (low) — `team.gate` shows neither escalations nor `superseded_by`

- **Where:** `commands.mjs:74-75` (`view`). A superseded failing run still reads `fail` with no pointer; a defect rejected
  by decision shows only the decision id in its history, not the decision or its reason.

## Things checked that hold (no finding)

- **The honest run of NEW-1's commit:** `team.run.start` for `783955cf` without `base` or `trivial` → risk high, 5 roles
  (functional, gameplay, performance, regression QA, technical director), gate unmet (`team-20261216t021139-97b6b7`) —
  allowed although two trivial runs of that commit passed, since a passing run does not block.
- **Legitimate flows:** the integration flow (select → packet → refusals → defect → fix on a new commit → verified →
  re-reviewed → pass) passes; the pre-delta acceptance record (no checksum, no `escalations`) reads `unmet
  ("regression-qa: blocked")` on a copy and accepts a write (re-stamped, revision 1); a passing run does not block a new
  run of its commit; escalation `extra_attempt` lets a fourth review in.
- **The glob change:** for the 10 role path globs, old and new glob match exactly the same of the 12,815 tracked files
  (plus root-level `player.gd`, `project.godot`, `README.md`): role selection is unchanged. New behaviour: `**/` also
  matches zero folders and `?` is a one-character wildcard (no current glob uses `?`).
- **Performance of `team.run.start`** (reads every run): in-handler `wall_ms` 94 with 0 runs, 380 with 1,000 runs of 17 KB,
  905–911 with 3,000 (end to end 1.0 s, 1.28 s, 1.82 s); `team.runs` 271 / 791 ms. Linear (~0.3 ms per record), no index;
  harmless at today's scale, about 20 s (the command's timeout) near 65,000 runs. A refusal names every matching run in
  `details.runs` (90 KB envelope with 3,000).
- **The lock:** a dead holder's lock is broken and the write proceeds; 2 × 35 concurrent writes kept everything.
- **Concurrent supersedes:** 4 at once of one failing run → 1 ok, 3 refused.

## My mutations (each alone in my worktree; unit `tests/unit/team20.test.mjs`, and the team integration test when the unit file did not catch it; restored with `git checkout --`)

Runner `$R/scripts/runmut.sh` (each replacement must match exactly once), list `$R/scripts/mutations.json`, logs
`$R/mut/`, summary `$R/mutations.log` (01:55–02:11, load 10–11). `git status` afterwards: only the `node_modules` link.

| # | Rule broken (file) | Caught by |
|---|---|---|
| N01 | a rejection may quote **another defect's** `reject_defect` decision (`team.mjs:159`) | **not caught** (the CLI refuses it today: H2-f) |
| N02 | **any** decision (`extra_attempt`, `uphold_defect`) for the defect rejects it (`team.mjs:159`) | **not caught** |
| N03 | the author may reopen (`team.mjs:156`) | **not caught** |
| N04 | a review may quote a token issued for **another commit** (`commands.mjs:163`) | **not caught** — TESTS.md says T-TEAM-FLOW refuses "a review … of another commit"; the flow only tests a stale token for a *verification* |
| N05 | superseded runs still count as unfinished (`commands.mjs:114`) | **not caught** |
| N06 | a run may be superseded twice (`commands.mjs:119`) | **not caught** |
| N07 | an escalation may decide a defect another role found (`commands.mjs:223`) | **not caught** |
| N08 | the commit's actual files do not join role selection (`commands.mjs:61`) | **not caught** |
| N09 | a passing run also blocks a new run of its commit (`commands.mjs:114`) | **not caught** |
| N10 | identities not NFKC-normalised (`team.mjs:120`) | **not caught** (TEAM.md §5 states NFKC) |
| N11 | a fix needs no commit (`commands.mjs:199`) | **not caught** |
| N12 | a verification may quote a non-independent role's token (`team.mjs:166`) | **not caught** |
| N13 | a record with another `format` is read (`commands.mjs:33`) | **not caught** |
| N14 | an escalation for a role not selected in the run (`commands.mjs:222`) | **not caught** |
| N15 | the retest packet hands over every defect, not only fixed ones (`team.mjs:116`) | **not caught** (equivalent in the only test: its one defect is fixed) |
| N16 | superseding carries verified and rejected defects too (`commands.mjs:120`) | integration T-TEAM-ESCALATE (control) |
| N17 | the finder may not withdraw its own defect (`team.mjs:158`) | unit T-TEAM-REVIEW (control) |
| N18 | two games no longer raise the risk (`team.mjs:80`) | unit T-TEAM-TRIVIAL-CHECKED (control) |

Caught: 3 of 18 (the three controls). The author's 16 mutations (`step20/delta/mutations.txt`) are all caught, but they
remove each rule's main check; the 15 I made of the delta's *secondary* conditions — which decision may reject which
defect, reopening, the token's commit for a review, supersede bookkeeping, escalation scope, NFKC — survive both test
files. Two of them (N01, N02) are H-2's decision rule itself. No test passes `base`, calls `build.update` on a trivial
run, or supersedes across commits (NEW-1–NEW-3).

## Commands run

`R=/home/merti/Workspace/gamo-studio-review/step20-delta`, `W=$R/wt/gamo-studio`; `$R/scripts/g.sh <cmd> '<json>'` runs
`node $W/bin/gstudio <cmd> --json '<json>' --ndjson --no-log` with `GAMO_STUDIO_HOME` (default `$R/home`) and prints the
last envelope; `$R/scripts/j.mjs` extracts a field. Author in every attack:
`{"kind":"agent","id":"builder-x","context":"ctx-builder-x"}`.

- `free -m; df -h /; uptime` → swap 8190/8191 MB, 16.1 GB available, `/` 96 % (21 GB free), load 9.5.
- `git -C /home/merti/Workspace/gamo-studio-wt worktree add --detach $R/wt f17f7f53`; `ln -s …/gamo-studio-wt/gamo-studio/node_modules $W/node_modules`.
- `git show --stat f17f7f53`; `git diff 4ef37b16 f17f7f53 -- src/core/team.mjs src/features/team/commands.mjs agents/policy.json architecture/TEAM.md doc/11-team.md Progress.md architecture/LESSONS.md`;
  `gh issue view 216`, `gh issue view 196`; read `REVIEW_STEP20.md`, `step20/delta/mutations.txt`.
- **Unit:** `cd $W && GAMO_STUDIO_TEST_TMP=$R/tmp node --test --test-concurrency=1 --test-reporter=spec "tests/unit/**/*.test.mjs"`
  (01:46–01:48, load 8.9) → `tests 192, pass 192, fail 0`, team20 6/6 (`$R/unit.log`).
- **Integration:** `node --test --test-concurrency=1 --test-reporter=spec tests/integration/team20.test.mjs` (01:49–01:50,
  load 7.7) → T-TEAM-FLOW, TRIVIAL-ROLES, CONCURRENT, ESCALATE ✔, `pass 4 fail 0` (`$R/int-team20.log`).
- **H-1:** A1 (original), A1b (docs/low on 753fbae2), A1c (f17f7f53), A1g (`cc84ff05c3^`, one `.gd`), A1f (`base` = itself)
  → all `E_SCHEMA`; A2 `team.select` trivial without commit → `E_SCHEMA`; A1d (`783955cf`, `base 9bdcd79db4`) → pass
  (NEW-1); A1e (trivial on `cc84ff05c3`, `build.update` 753fbae2, 783955cf) → pass (NEW-2). `scripts/finddocs.mjs` found
  the docs-only children.
- **H-2 / escalation:** H2-a…H2-i on run `…a04cbb` (above).
- **M-2:** `team.select {"commit":"753fbae2"}` → 4 roles high; with `base 4ef37b16` → 2 roles low; `run.start` with that
  base; low run on 9990d570 + `build.update 753fbae2` (home `home-m2`).
- **M-3:** M3-a (plain second run → refused), M3-b (supersede with a trivial run of 669319e5c9), M3-b2 (fresh run of
  ce710f97), M3-c; `scripts/race-start.mjs` (2 trials + concurrent supersedes).
- **Integrity:** I1 (checksum deleted), I2 (recomputed), I3 (rollback), I4 (another run's record), I5 (truncated → E_SCHEMA),
  I6 (damaged record → clean run) in `home-int`.
- **H-3:** `scripts/race.mjs` 2 trials (`home-race1`, `home-race2`). Locks: live holder (my `sleep 60`, pid 753494, killed
  by me), dead holder, empty and garbage lock files (removed afterwards).
- **Tokens / ids:** T1–T4 and L4 in `home-tok`.
- **Policy reach:** `scripts/globcmp.mjs` (old vs new glob over `git ls-files`); `trivialProblems` on `docs/…/__next._full.txt`,
  `SKILL.md`, `TESTS.md`, `OFL.txt`.
- **Timing:** `scripts/synth.mjs` wrote 1,000 and 3,000 synthetic records (checksums recomputed), `team.run.start` ×2 and
  `team.runs` timed in each; deleted afterwards.
- **Legacy record:** copy of `step20/team-home` → `team.gate` unmet, `team.packet` ok on the copy; the artifacts folder
  not written.
- **L-9:** `cd step20/qa-review-full && sha256sum -c SHA256SUMS` → 225 OK.
- **Mutations:** `$R/scripts/runmut.sh` with `$R/scripts/mutations.json` → table above (`$R/mutations.log`, `$R/mut/`).

**Clean-up:** `git -C /home/merti/Workspace/gamo-studio-wt worktree remove --force $R/wt` (removed; `worktree list` no
longer shows it); `rm -rf $R/tmp $R/acc-home`; the synthetic 1,000/3,000-record homes deleted after timing; the
`sleep` process I started for the lock test killed by its pid; `ps` shows no process under `$R`. Kept as evidence
(≈0.7 MB): the attack homes (`home`, `home-int`, `home-m2`, `home-race1/2`, `home-rs1/2/3`, `home-tok`), `scripts/`,
`mut/`, `mutations.log`, `unit.log`, `int-team20.log`, the saved records (`int-*.json`, `a1d.json`, `m3b*.json`).
Nothing was written in `/home/merti/Workspace/gamo-studio-wt`, `/home/merti/Workspace/gamo-studio-s20fix` or the
artifacts folder (the `gamo-studio-wt` checkout shows modified `TESTS.md`, `qa-suite.schema.json` and
`doc/08-qa-scenarios.md` that are not mine). No commit, push, comment or message.

---

# Delta-2 re-review (unedited)

# Delta-2 re-review — GAMO Studio Step 20 (#216), corrections `ff541526`

- **Reviewer:** an independent re-reviewer (separate context, same model family, launched by the author session). I did
  not write this work and did not read the author's conversation.
- **Under review:** `ff541526` (delta-2, branch `s20fix`) on top of `f17f7f53` (delta, "not met") and `4ef37b16`
  ("not met"); both earlier reports and the author's two resolution tables in `architecture/REVIEW_STEP20.md`; the
  author's mutation log `step20/delta2-mutations.txt`.
- **How:** my own detached worktree of `ff541526` (`$R/wt`, `R=/home/merti/Workspace/gamo-studio-review/step20-delta2`),
  and, while my mutations held `$R/wt`, a sparse worktree of the same commit holding only `gamo-studio/` (`$R/wt2`) for
  the later CLI checks; Studio homes under `$R/homes/`; the CLI only for every attack (`bin/gstudio <cmd> --json …
  --ndjson --no-log`, no daemon); the unit suite; the team integration file; 17 mutations of my own.
- **Machine:** load 8–18 (12.7 at the start), swap full (8191/8191 MB), ~15.5 GB available, `/` 57 % used (191 GB free).
  Only the races and the timings depend on time; their load is given.

## Verdict: **not met**

Every route the two earlier reports named is closed through the CLI: the original A1; `base` (NEW-1: an ancestor
only, never with trivial); `team.build.update` on a trivial run (NEW-2: re-examined from the run's base, trivial lost,
roles added); supersede across commits (NEW-3); the record edits I1–I5 (NEW-4); concurrent starts (NEW-5: 4 and 8 at
once → 1); `E_REVISION` and stale garbage locks (NEW-6); auto ids (NEW-8); spent verification tokens (NEW-9); uphold and
the grant cap (NEW-10); the gate view (NEW-12). H-2, H-3, M-1, M-4 and the ten lows still hold.

It is still **not met**, for one high finding and four medium ones:

1. **R-1 (high)** — the author still passes a gate with no review for a build that holds a failing change: a trivial run
   of the failing commit's docs-only child. On NEW-3's own commits: `ce710f97` fails with blocker B1; `cc84ff05c3` (its
   docs-only child, the build that ships `ce710f97`) → `trivial: true, gate: pass, carried: []`. NEW-3's escape needs no
   `supersedes` at all; the H-1 rule ("trivial checked against the commit's own diff") is kept to the letter while the
   commit that passes contains the unreviewed code.
2. **R-2 (medium)** — "a commit with an unfinished run never starts clean" is keyed on the commit id and on readable
   records: a same-tree commit (what an amend or a rebase gives) starts clean; an edited or damaged record is skipped
   (NEW-4's I6, not addressed) and hidden from `team.runs {commit}`; and `team.build.update` moves another run onto a
   commit whose run is failing, with none of its defects.
3. **R-3 (medium, introduced by delta-2)** — the journal is not written atomically with the record. A lockless read
   racing a write is refused as "not the one team.* last wrote" (5 of 48 `team.gate` reads with a 30,000-line journal),
   `team.run.start`'s scan skips the run being written and opens a second unfinished run of the commit (1 of 24), and a
   torn journal append (a writer killed mid-append) bricks the next-written run for good.
4. **R-4 (medium)** — T-TEAM-FLOW fails at `ff541526` itself (team integration 4/5): NEW-11's dependence on HEAD moved
   from TRIVIAL-ROLES to FLOW, whose fix build is now re-selected.
5. **R-5 (medium, introduced by delta-2)** — every record read parses the whole journal, so `team.run.start` and
   `team.runs` are O(runs × journal): 2,000 runs → 27 s (declared timeouts 20 s and 10 s); 1,000 runs → 6.6 s, where the delta
   re-review measured 0.38 s at `f17f7f53`.

What would make it `met after listed non-blocking corrections`: R-1 closed with a test that fails without the fix (the
minimum: a trivial run is refused while its first parent has a run whose gate is not `pass`; and TEAM.md says a trivial
pass vouches only for its own diff, so the parent needs its own pass); R-3's false refusals fixed (readers that retry or
lock, `run.start` failing closed on an unreadable run) and R-4's test pinned to fixed commits. R-2's same-tree case, R-5
and the lows can be listed.

## Earlier findings, one line each

| Finding | Status | Evidence |
|---|---|---|
| H-1 trivial on the author's word | **fixed for every named route; a further route open (R-1)** | A1 (753fbae2, code/clock/save, high) → `E_SCHEMA not a trivial change`; NEW-1 and NEW-2 below. But a trivial run of a failing commit's docs-only child passes (R-1). |
| H-2 the author rejects a blocker | fixed | Author `rejected` → `E_PERMISSION` (also `" BUILDER-X "`, full-width `ｂｕｉｌｄｅｒ－ｘ`); another identity without a decision → `E_SCHEMA not_finder`; the author escalating → `E_PERMISSION`; quoting another defect's decision → refused; the author reopening → `E_PERMISSION` (home `h2`, run `…032143-820060`). |
| H-3 lost updates | fixed (writes); reads now race (R-3) | `race.mjs` 2 trials: 18 concurrent packets, 9 concurrent reviews (2 blockers), 8 mixed writers → every call ok, 22 assignments, 9 reviews, B0/B1 fixed, 2 escalations, revision 36, "no lost update" (homes `race1`, `race2`, load 13.4). |
| M-1 verification by anyone | fixed | Verify from `open` → `transition`; the old commit's token → `stale_assignment`; on the old commit → `stale`; a spent token → `used_assignment`; fixed → verified → three passes → gate `pass` (home `m1`); the author's id upper-cased with a space reviewing → `E_PERMISSION` (home `lows`); the author verifying → `E_PERMISSION` (integration FLOW). |
| M-2 the commit never consulted | fixed | `team.select 753fbae2` → 4 roles, high; low run on 9990d570 then `build.update 753fbae2` → `roles_added: performance-qa, technical-director, time-qa` (home `m2`). Untested: no test re-selects a non-trivial run (mutation R06 survives). Cosmetic: `change.risk_effective` keeps the first build's `low` while the last build says `high`. |
| M-3 escalation, clean restarts | **partly fixed** | `team.escalate`, `team.runs`, supersede within a commit work; a plain second run is refused, also 4 and 8 at once. Still: a same-tree commit, a tampered record and `build.update` onto the commit give a clean run (R-2); a concurrent write lets a second run start (R-3); supersede resets the attempt budget and re-selects from scratch (R-7). |
| M-4 untested rules | fixed | Blocked → unmet and the role-bound token asserted (unit T-TEAM-GATE, integration FLOW at the shifted baseline). |
| L-1 pass with a blocker | fixed | `E_SCHEMA … does not pass (review L-1)` (home `lows`). |
| L-2 token not bound | fixed | Another role's token, the old commit's, a spent one → refused (homes `lows`, `m1`, `tok`). |
| L-3 verifier not handed the defect | fixed | Retest packet `to_verify`: `[]` while open, `["B1"]` once fixed (home `lows`). |
| L-4 duplicate defect ids | fixed | Explicit duplicates refused; unnamed findings take free ids (NEW-8). |
| L-5 records unchecked | fixed | Truncated → `E_SCHEMA`; no `roles` → `E_SCHEMA`; checksum and journal checked (NEW-4). |
| L-6 missing contract cited | fixed | `role.schema.json` output `kind` cites "the team.review.record input in COMMANDS.md". |
| L-7 budget only text | fixed | `policy.json` budgets note says `max_parallel_agents` is not enforced. |
| L-8 docs disagree on `rejected` | fixed | TEAM.md §5, the doc page, `gate.needs` agree. (The doc page is stale on other points: R-9.) |
| L-9 evidence outside the folder | fixed | `step20/qa-review-full`: `sha256sum -c SHA256SUMS` → 225 OK, 0 other. |
| L-10 orchestration by hand | fixed | TEAM.md §8 "Orchestration is by hand". |
| NEW-1 `base` unchecked | fixed | `base` = the docs child → "not an earlier commit"; = the commit → same; = a side branch → same; trivial with an ancestor base → "base is not taken with trivial" (run.start and select). Untested: base = the commit itself (mutation R01 survives). |
| NEW-2 trivial survives a new build | fixed | Trivial on cc84ff05c3, `build.update 753fbae2` → `trivial: false`, 5 roles added, gate unmet; `build.update 783955cf` → "does not descend from the run's base"; back to cc84ff05c3 → stays non-trivial (home `h1`). |
| NEW-3 supersede across commits | fixed (route); escape remains (R-1) | A trivial or non-trivial run of another commit superseding → `E_SCHEMA … same commit`. The same escape without `supersedes`: R-1. Residuals: R-7. |
| NEW-4 checksum optional | **partly fixed** | I1 (key removed), I2 (recomputed), I3 (rollback), I4 (copied over), I5 (truncated) → refused (home `int`). Not addressed: I6 — an edited or deleted failing record is skipped and the commit starts clean (R-2); a new record with no checksum is read as "legacy" and stamped by one write, no journal edit needed (R-6); the journal itself races and tears (R-3). |
| NEW-5 concurrent starts | fixed, except under R-3 | `race-start.mjs` 2 × 4 and 2 × 8 at once → 1 ok each. With a write in flight on the unfinished run: 1 of 24 starts opened a second run (R-3). |
| NEW-6 lock errors | fixed (untested) | Live holder → `E_REVISION` (declared) after 2.0 s, also for `team.run.start`'s commit lock; fresh empty lock → `E_REVISION`; empty or garbage lock 6 s old → broken, write ok. No test: mutations R13–R15 survive. |
| NEW-7 trivial paths too wide | **partly fixed** | The six paths named are refused now. Still trivial: `GOAL.md` (three tracked, the `/goal` loop's instructions), `CLAUDE.local.md`, `AGENTS.override.md`, `GEMINI.md`, `.github/copilot-instructions.md`, and `.md` files tests read as data (`quadrillion-corn/assets/audio/CREDITS.md`) (R-8). |
| NEW-8 auto ids collide | fixed | Review with `[D2 blocker, unnamed, unnamed]` → `D2, D1, D3`; then `[unnamed, D4]` → `D5, D4` (home `tok`). |
| NEW-9 verification keeps its token | fixed | A review's spent token → refused for a verification; a verification's token → refused for a second verification and for a review (home `tok`). |
| NEW-10 owner by label; uphold nothing; grants unbounded | **partly fixed** | Agent as owner → `E_PERMISSION`; upheld B2 → finder's withdrawal and a later decision's rejection refused; grants 3 → only 2 count (home `budget`). The owner is still a label: `{"kind":"human"}` from anyone decides as owner (within the stated self-declared limit). Inert decisions are recorded (R-10). |
| NEW-11 test depends on HEAD~1 | **not fixed** | TRIVIAL-ROLES uses `753fbae2`, but FLOW now fails at `ff541526` for the same reason (R-4). |
| NEW-12 gate view | fixed | `team.gate` shows `escalations, supersedes, superseded_by, integrity, revision, trivial_commit`. |

## New findings

### R-1 (high) — a trivial run of a failing commit's docs-only child passes: the build that holds the open blocker gets `pass` with no review

- **Where:** `gamo-studio/src/features/team/commands.mjs:75-85` (`examine`: trivial is checked on the commit's own
  first-parent diff and nothing else), `:141-145` (the unfinished-run check looks only for runs whose `builds` include
  *this* commit id), `src/core/team.mjs:183` (a trivial run is `pass`).
- **Reproduction** (worktree `$R/wt2`, home `$R/homes/new3`; author `{"kind":"agent","id":"builder-x","context":"ctx-builder-x"}`),
  on the very commits of the delta re-review's NEW-3 (`cc84ff05c3`'s parent is `ce710f97`; its own diff is
  `Progress.md`, `popcorn-glory/PROGRESS.md`):
  ```
  team.run.start {"change":{"commit":"ce710f97","kinds":["code"]},…}                       → R1 team-20261216t033234-668405
  team.packet functional-qa; team.review.record functional-qa fail, finding B1 (blocker)   → R1 gate fail
  team.run.start {"task":{…},"change":{"commit":"cc84ff05c3","kinds":["docs"],"trivial":true},"author":builder-x}
                                                    → R2 team-20261216t033237-b8559a  trivial: true, gate: pass, carried: []
  team.runs {"commit":"cc84ff05c3"}                 → ["pass"]
  (the NEW-3 route, with "supersedes": R1          → E_SCHEMA "…a run is superseded by a run of the same commit": not needed)
  ```
  Same on a high-risk commit (home `h1f`): `783955cf` (8 roles, risk high: `popcorn-glory/project.godot`,
  `export_presets.cfg`, economy and machine data, rules code), gameplay-qa `fail` with blocker B1 → its docs-only child
  `9bdcd79db4` trivial → `pass`, `actual_paths: [Progress.md, popcorn-glory/PROGRESS.md]`.
- **Expected:** a trivial pass says the build needed no independent role, which holds only when the first parent is
  already accepted. At the least: refused (or `unmet`) while the first parent has a run whose gate is not `pass` — the
  M-3 rule ("a commit with an unfinished run cannot get a clean new run") applied to the build that contains that
  commit. The delta re-review's expectation for NEW-3 was exactly this: "carried blocking defects keep any run, trivial
  or not, from passing"; the successor now simply does not supersede.
- **Actual:** nothing links R2 to R1; the author obtains `pass` for the build it will push, with its own identity, one
  docs commit and one command. With no run at all on the parent, any code commit plus a docs commit on top gives a
  passing build with no review; TEAM.md does not say whether a pass for a commit speaks for its ancestry, and no command
  looks at a range. No test starts a trivial run on the child of a failing commit.

### R-2 (medium) — "never starts clean" is keyed on the commit id and on records that read: a same-tree commit, a tampered record and `build.update` each give the commit a clean run

- **Where:** `commands.mjs:141` (`try { return readRun(…) } catch { return null; }`: an unreadable run is skipped),
  `:141-142` (matching by commit id), `:291-292` (`team.runs {commit}` filters on `builds`, which an unreadable run lacks).
- **Same tree** (home `amend`): R1 on `71349d08` fails with blocker B1; a second run of `71349d08` → refused; a run of
  `b7e3b6e5` (tree `23db8295…`, identical) → `STARTED CLEAN team-20261216t032835-0f0d62 carried=[]`. A
  `git commit --amend --no-edit` or a rebase gives the same: a new id, the same code, a clean run with fresh budgets and
  none of the open defects handed to its verifiers. (QA still reviews it: this is not a pass without review.)
- **Tampered or deleted record — the delta re-review's NEW-4 I6, not addressed** (home `i6c`): R1
  `team-20261216t031917-b3b797` on `753fbae2` fails with B1; a plain second run → refused "…its gate is fail"; the
  author changes one field of R1's file (the task title) → `team.gate` R1 `E_CHECK_FAILED`; `team.run.start` 753fbae2 →
  `STARTED CLEAN team-20261216t031929-bbe428 carried=[]`; `team.runs {"commit":"753fbae2"}` lists only the new run (the
  unfiltered list shows R1 with its error). Moving R1's file away (home `i6b`, the journal still holding two entries for
  it) → the same clean start.
- **Another run moved onto it** (`wt2`, home `bu-seq`): R1 on `71349d08` fails with blocker B1; R0, a run of its parent
  `371452b9`, then `team.build.update` → `71349d08`: `ok`, gate unmet, no defects; `team.runs {"commit":"71349d08"}` →
  R1 `fail` and R0 `unmet`. `build.update` never asks whether the commit already has an unfinished run (and does not
  take the commit's lock: `scripts/race-bu.mjs`, the two at once, gave two unfinished runs in 4 of 6 trials, homes
  `racebu-*`).
- **Expected:** fail closed. The tamper check now refuses the edited record, and the uniqueness check then rewards the
  edit; an unreadable run should block new runs (of every commit, or of those the journal saw it review) until repaired;
  `build.update` should refuse a commit that another unfinished run reviews.

### R-3 (medium, introduced by delta-2) — the journal is not written atomically with the record: honest concurrent reads are refused as tampering, a concurrent start opens a second run, a torn append bricks a run

- **Where:** `commands.mjs:54-59` (`writeRun`: rename the record, then append to the journal — two steps), `:30-48`
  (`readRun`: read the record, then the whole journal, with no lock), lockless readers `team.gate` (`:264`),
  `team.runs` (`:291`) and `team.run.start`'s scan (`:141`); `journalOf` (`:53`) drops unparsable lines.
- **Reproduction:** `$R/scripts/jrace.mjs <home> <journal lines> <trials>` — a run R1 of `9990d570`; per trial, at once:
  6 `team.packet` on R1, 6 `team.gate` R1, 3 `team.run.start` of `9990d570` (no `supersedes`); the journal first filled
  with N lines of other runs (what a home with N/10 runs of ten writes holds).

  | journal lines | trials | gate reads refused `E_CHECK_FAILED` | starts that opened a 2nd unfinished run | load |
  |---|---|---|---|---|
  | 0 | 3 | 0 / 18 | 0 / 9 | 10.4 |
  | 3,000 | 6 | 0 / 36 | 0 / 18 | 17.0 |
  | 10,000 | 8 | 1 / 48 | 0 / 24 | 17.0 |
  | 30,000 | 4 | 1 / 24 | 1 / 12 | 13.9 |
  | 30,000 | 8 | 5 / 48 | 1 / 24 | 18.1 |

  The refusal: `the record of team-… is not the one team.* last wrote (journal: revision N; record: revision …)`; every
  writer got `ok`. Homes `jr30k`, `jr30kb` each hold two unmet runs of `9990d570`.
- **Torn append** (home `int`): `printf '{"run":"<R2>","revi' >> team/journal.jsonl` (a writer killed mid-append), then
  one ordinary `team.packet` on R2 → `ok`, but its journal line is glued to the torn one and dropped; from then on every
  read and write of R2 → `E_CHECK_FAILED … (journal: revision 2; record: revision 3)`, and `team.run.start` of R2's
  commit started a fresh run beside it. A writer that dies between the rename and the append leaves the same state. No
  command repairs it; TEAM.md calls such a record "changed outside team.*". (On this host earlyoom kills processes under
  memory pressure.)
- **Expected:** an honest write is never reported as tampering, and the uniqueness check cannot miss a run because it is
  being written. Before delta-2 a lockless reader saw one atomically renamed file and could not race.
- **Suggested:** readers retry a mismatch (or read under the run's lock); `run.start` fails closed (R-2); an append
  starts on a fresh line; a documented repair.

### R-4 (medium) — T-TEAM-FLOW fails at `ff541526` itself; NEW-11's dependence on HEAD moved to FLOW

- **Where:** `tests/integration/team20.test.mjs:25` (`[c2, c1, c0] = git log -3`), FLOW `:40` (run on c1), `:66`
  (`build.update` to c2), `:79-83` (passes only the roles of the first selection, `run.roles`).
- **Reproduction:** in `$R/wt` at `ff541526`, `node --test --test-concurrency=1 tests/integration/team20.test.mjs` →
  `tests 5, pass 4, fail 1`; FLOW: `AssertionError: regression-qa: {"state":"unmet","why":["no independent review for
  performance-qa"]}` (`int-team20.log`, 03:26–03:28, load 10–16; FLOW alone again 03:29, load 13.7, the same,
  `int-flow-rerun.log`). The build moves c1→c2 = `f17f7f53`→`ff541526`; from c1's base `4ef37b16` that diff contains
  `src/core/snapshots.mjs`, a `high_path`, so delta-2's own re-selection adds performance-qa and the technical director,
  which the test never reviews. With HEAD at `f17f7f53` and `ff541526`'s files (my mutation baseline) the file passes
  5/5 (`int-shifted-baseline.log`).
- **Expected:** the committed suite passes at its commit. Progress says "integration 4/4"; the file has five tests and
  TESTS.md lists four (no T-TEAM-SUPERSEDE row).
- **Fix:** fixed commits (e.g. the demo's `b7e3b6e5` → `371452b9` → `71349d08`), or pass the roles `team.gate` reports
  after the update.

### R-5 (medium, introduced by delta-2) — every record read parses the whole journal: `team.run.start` and `team.runs` are O(runs × journal)

- **Where:** `commands.mjs:40` (`journalOf(ctx)` inside `readRun`, which `run.start` and `team.runs` call per run); the
  journal only grows.
- **Measured** (synthetic homes from `$R/scripts/synth2.mjs`: real-shaped records with valid checksums and matching
  journal lines; in-handler `wall_ms`; load 8.5–13.8):

  | runs | journal lines | `team.run.start` | `team.runs` |
  |---|---|---|---|
  | 300 | 3,000 | 736 ms | 644 ms |
  | 1,000 | 10,000 | 6,568 ms | 6,610 ms |
  | 2,000 | 20,000 | 27,068 ms | 26,796 ms |
  | 1,000 | 1,000 (`wt2`) | — | 934 ms |
  | 1,000 | 10,000 (`wt2`) | — | 7,220 ms |

  The delta re-review measured 380 ms for `team.run.start` with 1,000 runs at `f17f7f53`. Declared timeouts: 20,000 ms
  and 10,000 ms (without the daemon nothing enforces them; both returned `ok`). `run.start` scans under the commit's
  lock, so a concurrent start of that commit gets `E_REVISION` after 2 s; under the daemon a 27 s synchronous scan stalls
  every other command.
- **Fix:** read the journal once per command (the last entry per run).

### R-6 (low) — any new run id without a checksum is read as "legacy" and stamped by the next write; the stated limit is too narrow

- **Where:** `commands.mjs:42` (no checksum and no journal entry → `integrity: 'legacy (no journal)'`).
- **Reproduction** (home `i6c`): a copy of a record saved as `team-20261216t000002-abcdef.json` with that id,
  `trivial: true`, `trivial_commit` = `753fbae2…`, `roles: []`, no checksum → `team.gate` → `pass`, integrity "legacy (no
  journal)"; `team.packet` technical-director (a lead role, allowed though unselected) → ok; `team.gate` → `pass`,
  integrity "journal", revision 1; `team.runs {"commit":"753fbae2"}` lists it as `pass`.
- **Expected:** TEAM.md §5: "What this does not protect against: someone who rewrites the journal as well" — this
  forgery writes one file and no journal. Accept legacy only for records that predate the journal (e.g. no `revision`,
  or a one-time import), or state the limit as "anyone who can write a file in the home".

### R-7 (low) — supersede resets the attempt budget, re-selects from scratch, and admits a trivial run over a failed verdict

- **Budget** (home `budget`): regression-qa 3 attempts, the 4th refused; three grants → two count, the 6th attempt refused;
  a superseding run of the same commit → three fresh attempts recorded. Retries are bounded per run, and the cap
  needs no decision to get around.
- **Roles** (home `sup2`): R3 on `9990d570` declared clock/save/high → 7 roles; time-qa fails with blocker T1; R4
  supersedes declaring code/low → 3 roles, T1 carried; time-qa, save-qa, performance-qa and the technical director are
  gone, `team.escalate` for time-qa is refused "not selected", and T1 may be verified by any independent role.
  `build.update` keeps the union ("a role once needed stays needed"); supersede does not.
- **Failed verdict** (home `sup`): a run of the docs-only `9bdcd79db4` declared medium; regression-qa `fail` with no
  finding → gate fail; a trivial run superseding it → `pass` (`commands.mjs:151` checks unresolved defects, not the gate).

### R-8 (low) — NEW-7's class remains: other instruction files and data read by tests are "prose"

`trivialProblems` passes (`$R/scripts/trivpaths.mjs`): `gunslinger/GOAL.md`, `looproom/GOAL.md`,
`motorio-twoshot/GOAL.md` (tracked; the `/goal` loop's instructions, like the now-excluded `SKILL.md`),
`CLAUDE.local.md`, `AGENTS.override.md`, `GEMINI.md`, `.github/copilot-instructions.md`, `Agents.md`, and
`quadrillion-corn/assets/audio/CREDITS.md`, which `tests/unit/test_audio_assets.gd` reads to check every sound's
provenance (a trivial edit can break a test). A deny-list will keep missing names; an allow-list of prose folders, or
excluding `.md` files that code reads, would not.

### R-9 (low) — the doc page and the test list lag

`doc/11-team.md` (unchanged by delta-2, and embedded in `web/lib/generated/doc-groups.json`) still says trivial means
"문서(`*.md`, `*.txt`)만" (`*.txt` is no longer trivial) and "기록마다 체크섬이 있어 `team.*` 밖에서 고친 기록은 거부된다"
(R-2, R-6); it says nothing of `base`, new builds or the journal. TESTS.md has no row for T-TEAM-SUPERSEDE; Progress says
"integration 4/4" (R-4).

### R-10 (low) — decisions that cannot take effect are recorded

A third `extra_attempt` is recorded (`esc-3`) and grants nothing, while the budget refusal still says "escalate to
technical-director"; a `reject_defect` for an upheld defect is recorded (`esc-3`, home `h2`) and can never be quoted.
Refuse them, or say so in the result.

### Observation (no finding) — the lock change in `src/core/snapshots.mjs`

An unparsable lock (empty or garbage) is now broken once its mtime is 5 s old (`snapshots.mjs:69`). The only live
writer with such a lock is between `openSync('wx')` and `writeSync(token)`; a 5 s stall there (conceivable on this
swapping host, not reproduced) would let a second writer in. Checkpoint writes call the fence before each irreversible
step, so they would refuse; the team's `updateRun` does not use the fence. The comment above `withLock` still says a
lock is broken "never for its age". The unit suite (snapshot and lease tests included) passes; no test covers the new
branch (mutations R14, R15).

## My mutations

Each alone in `$R/wt`, at the **shifted baseline** (HEAD `f17f7f53`, files of `ff541526`, `git diff ff541526` empty), because
at `ff541526` itself T-TEAM-FLOW already fails (R-4) and would mask every mutation it might catch; the baseline passes
5/5. Runner `$R/scripts/runmut.sh` (each replacement must match exactly once): unit `tests/unit/team20.test.mjs` (plus
`snapshot12` and `core` for `snapshots.mjs`), then the team integration file when the unit files did not catch it;
restored with `git checkout --` from the index after each. List `$R/scripts/mutations.json`, logs `$R/mut/`, summary
`$R/mutations.log` (03:32–04:05, load 13–18). Afterwards `git diff ff541526` in `$R/wt` was empty.

| # | Rule broken (file) | Caught by |
|---|---|---|
| R01 | a `base` may be the commit itself — only ancestry checked, and a commit is its own ancestor; the diff is then empty, so a non-trivial run selects from its declaration alone (`commands.mjs:81`) | **not caught** (the CLI refuses it today) |
| R02 | `base` not checked at all — NEW-1 (`commands.mjs:81`) | integration T-TEAM-TRIVIAL-ROLES |
| R03 | trivial may take a base (`commands.mjs:82`) | integration T-TEAM-TRIVIAL-ROLES |
| R04 | `build.update`: the new build need not descend from the run's base (`commands.mjs:227`) | **not caught** |
| R05 | `build.update`: the new build measured against its own first parent, not the run's base (`commands.mjs:228`) — a trivial run moved to a docs commit on top of code stays trivial | **not caught** |
| R06 | `build.update`: a non-trivial run is never re-selected (roles added only when trivial is lost) (`commands.mjs:233`) — the M-2 fix | **not caught** |
| R07 | `build.update`: a trivial run stays trivial — NEW-2 (`commands.mjs:230`) | integration T-TEAM-TRIVIAL-ROLES |
| R08 | supersede: a trivial run may carry unresolved defects (`commands.mjs:151`) | **not caught** |
| R09 | supersede across commits — NEW-3 (`commands.mjs:150`) | integration T-TEAM-ESCALATE |
| R10 | a checksum the journal never saw is accepted (`commands.mjs:46`) | **not caught** |
| R11 | a record copied over another is read — the id check (`commands.mjs:34`) | not caught — shadowed: the journal check refuses the copy first (the author's D08) |
| R12 | `run.start` without the commit's lock — NEW-5 (`commands.mjs:139`) | not caught — the race was not lost here either: with the mutation in `$R/wt2`, 3 trials of 8 starts at once each gave 1 run (the author's D09) |
| R13 | `E_REVISION` undeclared — NEW-6 (`commands.mjs:103`) | **not caught** |
| R14 | an empty or garbage lock never broken — NEW-6 reverted (`snapshots.mjs:69`) | **not caught** (team20, snapshot12, core: 26/26) |
| R15 | an empty or garbage lock broken at once, whatever its age (`snapshots.mjs:69`) | **not caught** (26/26) |
| R16 | a verification does not spend its token — NEW-9 (`commands.mjs:254`) | integration T-TEAM-FLOW |
| R17 | an upheld defect may be rejected — NEW-10 (`team.mjs:160`) | unit T-TEAM-REVIEW |

Caught: 6 of 17 (two of the 17, R11 and R12, cannot be caught as the code stands). The routes the two earlier reports
named are guarded (R02, R03, R07, R09, R16, R17). Not guarded: what makes the re-examination of a new build mean
something (R04, R05, R06 — R06 is the M-2 fix itself), base = the commit (R01), a trivial supersede carrying defects
(R08), a checksum the journal never saw (R10), and every NEW-6 change (R13–R15). The author's own D01–D14 and the
re-applied N01–N18 (`step20/delta2-mutations.txt`) were not repeated.

## Commands run

`R=/home/merti/Workspace/gamo-studio-review/step20-delta2`, `W=$R/wt/gamo-studio`. `$R/scripts/g.sh <cmd> '<json>'`
(and `g2.sh`, the same on `$R/wt2`) runs `node $W/bin/gstudio <cmd> --json '<json>' --ndjson --no-log` with
`GAMO_STUDIO_HOME` and prints the last envelope; `$R/scripts/j.mjs` extracts a field. Author in every attack:
`{"kind":"agent","id":"builder-x","context":"ctx-builder-x"}`. `GAMO_STUDIO_TEST_TMP=$R/tmp` for every test run.

**Setup and reading**
- `free -m; df -h /; uptime` → swap 8191/8191 MB used, 15.6 GB available, `/` 57 % (191 GB free), load 12.7.
- `git -C /home/merti/Workspace/gamo-studio-wt worktree add --detach $R/wt ff541526`; `ln -s …/gamo-studio-wt/gamo-studio/node_modules $W/node_modules`.
  Later `git -C … worktree add --no-checkout --detach $R/wt2 ff541526`, `git sparse-checkout set gamo-studio` (config
  written to that worktree's `config.worktree` only; the repository's `extensions.worktreeConfig` predates this session),
  the same `node_modules` link.
- `gh issue view 216 --repo 7bvcxz/gamo`; `architecture/REVIEW_STEP20.md` (both reports, both tables);
  `git -C /home/merti/Workspace/gamo-studio-s20fix diff f17f7f53 ff541526 -- gamo-studio` (source, policy, TEAM.md,
  TESTS.md, COMMANDS.md, Progress, tests); `step20/delta2-mutations.txt`; `doc/11-team.md`; the earlier scripts in
  `step20-delta/scripts/` (adapted copies in `$R/scripts/`).

**Tests**
- Unit: `cd $W && node --test --test-concurrency=1 --test-reporter=spec "tests/unit/**/*.test.mjs"` (03:14–03:17, load
  8.8 → 18) → `tests 192, pass 192, fail 0`; team20 6/6 (`$R/unit.log`).
- Team integration at `ff541526`: `node --test --test-concurrency=1 --test-reporter=spec tests/integration/team20.test.mjs`
  (03:26–03:28, load 10.4 → 16.3) → `tests 5, pass 4, fail 1` (FLOW, R-4) (`$R/int-team20.log`); FLOW alone with
  `--test-name-pattern="^T-TEAM-FLOW"` (03:29, load 13.7) → the same failure (`$R/int-flow-rerun.log`).
- Shifted baseline for mutations: in `$R/wt`, `git checkout --detach f17f7f53 && git checkout ff541526 -- gamo-studio`
  (tree identical to `ff541526`, `git diff ff541526` empty) → the same integration file 5/5 (`$R/int-shifted-baseline.log`,
  03:30–03:32).
- Mutations: `$R/scripts/runmut.sh` with `$R/scripts/mutations.json` (`$R/mutations.log`, `$R/mut/`).

**Attacks** (homes in `$R/homes/`)
- H-1 / NEW-1 (`h1`): A1 original; trivial with `base` = the docs child, with an ancestor base; `team.select` trivial
  with a base; non-trivial base = child, = itself, = `step20-broken-demo` → all `E_SCHEMA`.
- NEW-2 (`h1`): trivial on `cc84ff05c3` → pass; `build.update 753fbae2` → trivial lost, 5 roles, unmet; `783955cf` →
  "does not descend"; back to `cc84ff05c3` → stays non-trivial; `team.runs`.
- R-1 (`h1f`, `new3`): failing runs of `783955cf` and `ce710f97`, trivial runs of their docs-only children `9bdcd79db4`
  and `cc84ff05c3` → pass; supersede route refused. `scripts/finddocs.mjs` found the children.
- R-2 (`amend`, `i6`, `i6b`, `i6c`, `bu-seq`, `racebu-0…5`): same-tree run; one-field edit; moved record; `build.update`
  onto a failing commit, in sequence and at once (`scripts/race-bu.mjs <home> 6`).
- R-3 (`jr0`, `jr3k`, `jr10k`, `jr30k`, `jr30kb`, `int`): `scripts/jrace.mjs` with 0/3,000/10,000/30,000 filler lines;
  the torn append.
- Integrity (`int`): `scripts/edit.mjs` I1 no checksum, I2 recomputed, I3 rollback, I4 copied over, I5 truncated, I7
  recomputed + one appended journal line (the stated limit: accepted), I8 a garbage journal line (tolerated).
- R-6 (`i6c`): forged legacy records `team-20261216t000001-abcdef`, `…000002-abcdef`.
- NEW-5 (`rs4-1/2`, `rs8-1/2`): `N=4|8 node scripts/race-start.mjs <home>`.
- H-3 (`race1`, `race2`): `node scripts/race.mjs <home>` (load 13.4).
- H-2, NEW-10, R-10 (`h2`); budget and grants (`budget`); NEW-3 and R-7 (`sup`, `sup2`); NEW-6 locks (`lock`: fresh empty,
  6-s-old empty and garbage, a live holder — my own `sleep 30`, killed by its pid —, the commit lock); NEW-8, NEW-9,
  NEW-12 (`tok`); M-1 and a full legitimate flow to `pass` (`m1`); M-2 (`m2`); lows (`lows`).
- Acceptance record: a copy of `step20/team-home` in `$R/acc-home` → `team.gate` unmet ("regression-qa: blocked"),
  integrity legacy; `team.packet` → stamped, revision 1; the artifacts folder not written.
- L-9: `cd step20/qa-review-full && sha256sum -c SHA256SUMS` → 225 OK.
- R-5: `scripts/synth2.mjs` (300, 1,000, 2,000 runs × 10 journal lines; 1,000 × 1 and × 10 in `wt2`), timed `team.run.start`,
  `team.runs`, `team.gate`; the synthetic homes deleted afterwards.
- R-8: `scripts/trivpaths.mjs` over instruction-file names; `git ls-files` for `GOAL.md` and `.github/`; grep for code
  that reads `.md` files.

**Clean-up:** `git -C /home/merti/Workspace/gamo-studio-wt worktree remove --force $R/wt` and `… $R/wt2`, `worktree
prune` (`worktree list` shows neither; `.git/worktrees/wt2`, with its `config.worktree`, is gone); `rm -rf $R/tmp
$R/acc-home`; the synthetic 300/1,000/2,000-run homes deleted after timing; the `sleep 30` lock holders I started killed
by their pids; `ps` shows no process under `$R`. Kept as evidence (≈15 MB): the attack homes in `$R/homes/`,
`$R/scripts/`, `$R/mut/`, `$R/mutations.log`, the test logs, the saved records (`int-*.json`, `i6*-R1*.json`). Nothing
was written in `/home/merti/Workspace/gamo-studio-wt`, `/home/merti/Workspace/gamo-studio-s20fix` (its only status line
is its own untracked `node_modules` link) or the artifacts folder; the main checkout is clean. No commit, push, comment
or message.
