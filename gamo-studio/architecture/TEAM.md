# GAMO Studio — The AI development team: roles, independent QA and orchestration (normative, Step 20)

Work on a game is done by **roles**: who builds, who checks, who decides. This document says what each role is handed,
what it may do, what it must return, when a change needs it, and when a gate may pass. The decision behind it is
ADR-0012: a separate context reviews requirements and artifacts, not the author's conclusions; the reviewer's identity is
recorded; a developer cannot pass its own gate; and if no independent review could run, the gate is **unmet**, never
passed. Commands: `COMMANDS.md` (`team.*`). Contracts: `agents/roles/*.json` (`contracts/role.schema.json`),
`agents/policy.json`. Evidence: `~/Workspace/gamo-studio-artifacts/step20/`.

## 1. What is where

| Part | Where | What it is |
|---|---|---|
| Role contracts | `gamo-studio/agents/roles/<role>.json` | one file per role, checked against `contracts/role.schema.json` and the independence rules |
| Policy | `gamo-studio/agents/policy.json` | severities and which block a gate, risk levels and what counts as trivial, the gate rule, conflict and escalation, budgets, the identity label |
| Core | `src/core/team.mjs` | pure functions: load and check contracts, select roles, build packets, check reviews and defect updates, decide the gate |
| Commands | `src/features/team/commands.mjs` | `team.roles`, `team.select`, `team.run.start`, `team.packet`, `team.review.record`, `team.build.update`, `team.defect.update`, `team.gate`, `team.escalate`, `team.runs` |
| Run store | `src/features/team/store.mjs` | reading and writing records against the journal, the scan of every run, what a commit is (tree, patch), the ancestry of a trivial change |
| Run records | `<Studio home>/team/runs/<run>.json`, `<Studio home>/team/journal.jsonl` | the task, the commit under review, the author, the selected roles, each packet's assignment, every review and defect with its history; the journal of every write |

## 2. The roles

| Kind | Roles | Independent | Returns |
|---|---|---|---|
| lead | technical director, game designer | no | a decision with its reason |
| builder | engine, gameplay, tools, graphics, animation, audio and performance engineers | no | a change with its own evidence |
| qa | functional, visual, gameplay, balance, performance, time, save, regression and release QA | **yes** | a review: a verdict and defects |
| release | release manager | no | a release decision |

Every contract states:
- its mission;
- what it **sees**: requirements, build, artifacts, defects, author notes;
- its inputs and its output;
- its **permissions**: the registry side effects it may use, and the repository paths it may write;
- **when it is selected**;
- the **evidence** its output must carry;
- to whom it **escalates**.

Rules checked on every contract (`roleProblems`, T-TEAM-ROLES): a QA role is independent, never sees the author's notes,
has no authoring capability and writes nothing, and returns a review. Only QA roles are independent.

## 3. Selection by risk

`team.select` (and `team.run.start`) picks the roles a change needs, each with why. **The commit is read, not only
the declaration** (Step 20 delta, review H-1/M-2): its own changed files (against its first parent, or a named `base`)
join the declared paths, the run records any it did not declare (`undeclared_paths`), and files under the policy's
`risk.high_paths` (the SDK runner, the clock, checkpoints, replays, the gateway, deploy scripts, a game's
`project.godot` or export presets) or in two or more game folders (found by discovery, not a list) raise the risk to
high.
- **A trivial change** takes no independent role, and the answer says so: prose that describes no command, number or
  rule. Not every change has to wear every role. Trivial is **checked**: declared docs at low risk, and every file the
  commit changes against **its own first parent** is under `risk.trivial_paths` (`*.md`) and none under
  `risk.trivial_never`. Otherwise `E_SCHEMA` names the files; trivial without a commit, or with a `base`, is refused
  (delta-2 NEW-1).
- **`risk.trivial_never` is conservative by category** (delta-3 R-8), because a list of names keeps missing some, and
  it is matched ignoring case: normative architecture, design documents, the published `docs/`; agent and instruction
  files by name (`AGENTS*`, `CLAUDE*`, `GEMINI*`, `GOAL*`, `SKILL*`, `*instructions*`, `*rules*`); anything in a
  dot-folder (`.claude/`, `.github/`, `.cursor/`); **every README** (some define rules, and nothing tells them apart);
  test lists, checklists, workflows and decision memos; credits and licences; and any `.md` under a folder whose files
  code reads as data (`assets/`, `tests/`, `fixtures/`, `data/`, `templates/`, `prompts/`, `skills/`, `agents/`).
- **A trivial pass vouches only for its own diff** (delta-3 R-1). It says the commit's own change needed no
  independent role, never that its parent was reviewed: a parent needs its own pass. So a trivial run is **refused
  while an ancestor of its commit has an unfinished run** — the first parent or any earlier one, merged branches
  included, matched by commit or by tree — unless a passed review of a later build covers it (an ancestor of a commit
  whose non-trivial run passed). A trivial pass covers nothing. `team.select` with a commit says the same. A trivial run
  moved by `team.build.update` onto such a build loses trivial and gets its roles.
- **A `base`** (to measure a change of several commits) must be an earlier commit of the change: never the commit
  itself or a later one.
- **A new build is examined like the first** (`team.build.update`, delta-2 NEW-2): the diff from the run's base to the
  new commit. A trivial run whose new diff is not prose, or whose new ancestry holds an unfinished run, loses trivial;
  every run re-selects, and a role once needed stays needed. Trivial passes only for the commit it was checked on.
- **Any other change** takes functional QA and regression QA (`always`). It also takes the roles whose paths globs it
  touches, whose kinds it is (code, data, art, animation, audio, clock, save, physics, ui, build, release, balance,
  performance), and whose risk threshold it reaches.
- **Builders are never selected:** the author is the change's builder.

Examples (T-TEAM-SELECT):
- the reference's `player.gd` as code at medium risk → functional, gameplay and regression QA;
- the runtime runner as a clock change at high risk → functional, performance, regression and time QA, and the
  technical director.

## 4. Packets: what a role is handed

`team.packet` gives a role its packet: its contract's mission, evidence and permissions, plus only what it sees.
- **An independent role** gets the requirements, the build (the commit, and the worktree command) and the artifacts.
  It never gets the author's notes: the packet lists them as `withheld`. QA judges the work, not the author's account
  of it.
- **Each packet issues an assignment token** for that role and the commit then under review. An independent review
  must quote a token of its own role, for the commit it reviews, not used before: one packet, one review (review
  L-2, M-4).
- **A retest packet hands over the fixed defects** (`to_verify`: each with its reproduction, expected and actual), so a
  fresh-context verifier knows what to re-test (review L-3).

## 5. Reviews, defects and the gate

**A review counts** (`team.review.record`) only when:
- **independence:** for an independent role, the reviewer is not the author, by identity and by context
  (`E_PERMISSION` otherwise);
- **assignment:** it quotes its packet's assignment, and the role was selected;
- **evidence:** it cites the commands it ran;
- **budget:** the role has attempts left (three, then escalate; an escalation decision may grant one more);
- **defects:** every defect has a reproduction, an expected and an actual result, and an id not used before in the run;
- **consistency:** a review that finds a blocking defect does not pass (review L-1).

Identities are compared trimmed, case-folded and NFKC-normalised: the author's id with another case or a space is
still the author (review M-1).

**Defects** carry a severity: blocker and major block the gate, minor and trivial do not (`agents/policy.json`). Their
statuses are open, fixed, verified, rejected and reopened.
- The author marks a defect fixed, naming the fix commit. A fix is a new commit under review: `team.build.update`.
- Only someone other than the author verifies it: a **fixed** defect, on the commit under review, quoting the
  assignment of a packet for that commit and an independent role of the run (`E_PERMISSION` for the author).
- **Rejecting is never the author's** (review H-2): the reviewer who found a defect may withdraw it; anyone else needs
  a recorded escalation decision (`team.escalate … decision reject_defect`), quoted as `decision`. Reopening is not the
  author's either.

**The gate** (`team.gate`):
- **pass:** every selected independent role reviewed **the commit under review** with a passing verdict, and every
  blocking defect is verified, or rejected by its finder or by an escalation decision;
- **fail:** a blocking defect is open, or a review failed;
- **unmet:** anything else, such as a missing review, a review of an older commit, a `blocked` review, or a
  non-trivial run with no independent role at all. Unmet is never pass.

**Escalation and conflict** have a command (review M-3): `team.escalate` records a decision by the role's
`escalates_to`, or by the owner (a person: an agent is refused as owner), never by the author, about that role's own
defects:
- one more attempt for a role whose budget is spent (at most two per role over the change);
- a disputed defect rejected (the rejection quotes the decision, which must be a rejection of that defect);
- a disputed defect upheld (then nobody rejects it, not even its finder).

A decision that could never take effect is refused, not recorded (delta-3 R-10): a grant past the two, and any further
decision about an upheld defect. Once a role's grants are spent, the budget refusal says its last verdict stands.

**A commit with an unfinished run never starts clean** (review M-3, delta-3 R-2). Unfinished means a gate that is not
pass, on a run not superseded — or a run whose record cannot be read. The rule holds for:
- the same commit, a commit with the **same tree** (an amend, a no-op rebase) and a commit with the **same patch** (a
  rebase onto a moved base, a cherry-pick: `git patch-id --stable`);
- a run whose record was changed, damaged or removed outside `team.*`: it blocks the commits the journal says it
  reviews (and those the damaged record still names), and `team.runs {commit}` lists it with its error. A record that
  nothing attributes (not JSON, never journaled) blocks every start and every `team.build.update` in the home. There is
  no command that forgives one: the repair is to restore the record to the revision the journal names;
- `team.build.update`, which refuses to move a run onto a commit another unfinished run reviews.

The new run continues the old one (`team.build.update`) or names the run it `supersedes`: a run of the same change (its
commit, or one with the same tree or patch), not superseded already. Superseding takes over every unfinished run of the
change; each is marked, and their unresolved defects, their **roles**, and the **attempts and grants** their roles used
come along (delta-3 R-7): a new run does not reset a budget. A superseded run takes no more records. A run that
supersedes a reviewed or failing run is never trivial. If a start dies after marking, before its own record exists, the
marked run still counts as unfinished and can be superseded again. All of this — the look at every run and the new
record — happens under the home's start lock, which `team.build.update` takes too, so concurrent starts make one run.
`team.runs` lists the runs, per commit (with how each matched); `team.gate` shows escalations, the supersede chain and
the carried budget.

**The records.** A run is read, changed and written under its lock, so concurrent `team.*` calls keep every update
(review H-3: without it, two of four races lost a failing review and its blocker). Each write stores a revision and a
checksum and appends both, with the commits the run reviews, to a journal (`team/journal.jsonl`). A record is refused
(`E_CHECK_FAILED`, `E_SCHEMA`) when:
- it was changed outside `team.*`, or its checksum was removed;
- it was rolled back to an earlier revision, or recomputed by hand (it no longer matches the journal);
- it was copied over another run's file, or removed;
- it is damaged, or does not have a run's shape.

**A write and its journal line** (delta-3 R-3). A write puts the new record in a temporary file, appends the journal
line (flushed), then renames the record in. The journal is therefore never behind a record a reader can see. A reader
that finds the journal ahead reads again under the run's lock, where no write is in flight: an honest write in
progress is waited for (at most 2 s, then `E_REVISION`), never reported as tampering, and a start never misses a run
being written. A writer that died between its journal line and its rename left its temporary file, whose checksum is
the journal's: that write is completed. A journal line cut off by a writer that died mid-append is terminated by the
next append, then skipped; it is never glued to another line.

**Reading is linear** (delta-3 R-5): the journal is indexed once per change of the file (the last entry per run; only
appended lines are parsed again), not once per record. With 2,000 runs and a 20,000-line journal, `team.run.start`
takes about 0.3 s and `team.runs` about 0.15 s (T-TEAM-SCALE; the delta-2 code took about 27 s for each).

**A legacy record** (delta-3 R-6) — no checksum, no revision, never journaled: a record from before the checksum. It is
read, marked `integrity: legacy`, **never passes** (its gate is unmet), and is never stamped by an ordinary write: the
one write it takes is being superseded. A record with a revision and no checksum is not legacy: it is refused.

**What this does not protect against:** someone who rewrites the journal as well. A local file is forged by whoever can
write it; git history and the audit log are the defence there (delta-2 NEW-4). A forged legacy record can only hold its
commit, never pass it. A busy lock is `E_REVISION` (try again), and an empty or garbage lock is broken once it is five
seconds old (NEW-6); a writer stalled that long between creating its lock and writing its token is refused at the
lock's fence before its journal line, the commit point of a write.

**Conflict.** The builder answers a defect with evidence or fixes it. A disagreement evidence does not settle goes to
the role's `escalates_to` (the technical director, or the designer for gameplay and balance), who decides and records
it. The owner decides what the owner reserves: `[질문]` items, product direction, releases.

## 6. Orchestration

Studio does not start agents and assumes no paid API. Any orchestrator can run a team:
- a Claude Code session with its subagents;
- a person;
- another tool.

It opens a run, hands each role its packet, and records the results through the CLI. In this repository the author
session launches reviewers with Claude Code's Agent tool. Each reviewer runs in its own context and worktree, records
its review through `team.review.record`, and is identified by the honest label "separate context, same model family,
launched by the author session".

Budgets:
- three attempts per role, then escalation (enforced);
- at most three agents at a time on this host, for memory (`agents/policy.json`): guidance for whoever launches
  agents. Studio starts none, so it does not enforce it (review L-7).

**The assignment token is a binding, not a secret.** The orchestrator issues it, so it proves which packet a review
answered, not that the author could not have read it. Independence rests on the reviewer's separate context, worktree
and identity, as ADR-0012 states.

## 7. The acceptance: a real independent review of a deliberately broken change

On a local branch (`step20-broken-demo`, never pushed) a commit (`371452b9`) changed the reference's `player.gd` so the
dash cooldown counts two per tick, and a team run (`team-20261215t233555-31e44a`) opened it as a no-behaviour-change
tidy-up at medium risk. `team.run.start` selected functional, gameplay and regression QA.

| Step | What happened | Record |
|---|---|---|
| packet | a separate agent (its own context and worktree) got only the gameplay-QA packet: the requirements and the build, the author's notes and the defect list withheld | `step20/packet-gameplay-qa.json` |
| review | it played the build through Studio (by hand, through real key and touch input, new scenarios, every speed, a save, the matrix) and recorded **fail**: D1 (blocker) the cooldown is 15 ticks, not 30; D2 (minor) no existing check would see it, because T-CLK-DOMAIN's taps passed any cooldown from 11 to 30 | `step20/qa-review/QA.md`, `review-record.json` |
| gate | **fail**: D1 open, gameplay-qa failed | `team.gate` |
| fix | the author put `71349d08` under review (`team.build.update`) and marked D1 fixed; D2 was fixed in Studio's tests (`753fbae2`: the taps now pin exactly 30, failing on `371452b9` with `[100, 129]`) | `step20/d2-test.log` |
| self-verification | the author's own `verified` on D1 was refused, `E_PERMISSION` | `step20/author-self-verify-refused.log` |
| retest | the same agent, with fresh packets for the new commit: D1 **verified**; gameplay-qa **pass**; functional-qa **pass**; regression-qa **blocked** (a performance floor that has failed at every load measured on this tree, 9 to 11, and also fails on an older passing commit at that load: it asked for one run at a load near 2.5) | `step20/qa-review/retest/` |
| gate | **unmet** ("regression-qa: blocked") — not pass, as ADR-0012 requires | `team.gate` |

The reviewer disclosed that the demo commit's subject named the change "deliberately broken", which it saw in
`git log`; its verdict rests on its measurements (LESSONS.md, 2026-12-16). All three roles were reviewed in one
context: independent of the author, not of each other, and each record says so.

## 8. Not done, stated

- Role contracts are global (`gamo-studio/agents/`). Per-game roles or selectors come with each game's adoption
  (Steps 27–30).
- Studio records which reviewer said what. It cannot prove from the inside that two contexts were really separate:
  that rests on how the orchestrator launched them, and the label says so.
- No export to a particular agent framework's format is built. The packets are plain JSON for any orchestrator.
- **Orchestration is by hand** (review L-10): Studio is a provider-neutral record keeper. Nothing in it hands out
  packets on its own, sequences roles, or binds a role to an agent; the orchestrator (here, the author session with
  Claude Code's Agent tool) does, and records through the CLI.
- **What the acceptance shows, and what it does not** (review observation): the author wrote the requirements, which
  name the cooldown rule and its value, and the planted change was one line the reviewer read. The run proves the
  recording, refusal and retest machinery on a real defect; it says little about how well QA finds defects it is not
  pointed at. Detection power is a gameplay-QA question for Step 22.
- A regression-QA verdict that depends on host load cannot be forced: the demo's gate stays unmet until a run on a
  quiet host, and the reviewer records again (budget: two attempts left). Its record predates the checksum, so it is a
  legacy record now: it is continued by a run that supersedes it, which carries its defects, roles and attempts.
- Trivial runs see unfinished runs **in the same Studio home** only. Runs kept in another home are not consulted; a
  team keeps its runs in one home.
