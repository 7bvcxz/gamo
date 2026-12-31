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
| Run store | `src/features/team/store.mjs` | reading and writing records against the journal, the scan of every run, what a commit is (tree, files, patch), which builds each run holds open and the ancestry of a commit |
| Run records | `<Studio home>/team/runs/<run>.json`, `<Studio home>/team/journal.jsonl` | the task, the commit under review, the author, the selected roles, each packet's assignment, every review and defect with its history, what the record learned later about who built the change (`learned_authors`); the journal of every write |
| Claims | `claim` lines of `<Studio home>/team/journal.jsonl` (a delta-6 home's `team/claims.jsonl` is still read) | each `team.run.start` the tool refused: the commit and the author who said it built it (delta-6 Q-2, delta-7 S-4, §5) |

## 2. The roles

| Kind | Roles | Independent | Returns |
|---|---|---|---|
| lead | technical director, game designer | no | a decision with its reason |
| builder | engine, gameplay, tools, graphics, animation, audio and performance engineers; documentation writer | no | a change with its own evidence |
| qa | functional, visual, gameplay, balance, performance, time, save, regression and release QA | **yes** | a review: a verdict and defects |
| release | release manager | no | a release decision |

The **documentation writer** (#307) writes the progress entry, the test list and the report of a step from the diff,
the records and the reviews. It states no result that no record holds, and closes nothing. Like every builder it is not
selected (§3): whoever orchestrates calls it.

How much of this an ordinary step takes, and what waits for the batch checkpoint, is said in the root `AGENTS.md`
("검증의 박자") and only there.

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
  code reads as data (`assets/`, `tests/`, `__tests__/`, `testdata/`, `e2e/`, `fixtures/`, `data/`, `templates/`,
  `prompts/`, `skills/`, `agents/`, `levels/`) or named as a prompt (delta-4 N-9). The published doc pages
  (`gamo-studio/doc/`, `qa-docs/`) stay trivial on purpose: a trivial change to one is published without review, and the
  site build checks only their front matter, links and anchors.
- **A trivial pass vouches only for its own diff** (delta-3 R-1). It says the commit's own change needed no
  independent role, never that its parent was reviewed: a parent needs its own pass. So a trivial run is **refused
  while its commit or an ancestor holds a build another run holds open** — the first parent or any earlier one, merged
  branches included. What a run holds and what covers it is in §5 ("Which builds a run holds open"). A trivial pass
  covers nothing. `team.select` with a commit gives the same answer as `team.run.start`: a record nobody can attribute,
  the commit's own unfinished run, and a held build in its ancestry each refuse it (delta-4 N-10).
- **A `base`** (to measure a change of several commits) must be an earlier commit of the change: never the commit
  itself or a later one.
- **A new build is examined like the first** (`team.build.update`, delta-2 NEW-2): the diff from the run's base to the
  new commit. A trivial run whose new diff is not prose loses trivial; every run re-selects, and a role once needed
  stays needed. Trivial passes only for the commit it was checked on. A move onto a build that holds another run's open
  change is refused (§5, delta-4 N-4). **Only the run's author moves it**, and never an identity that acted for an
  independent role on it (delta-5 P-1): another identity's change gets a run of its own. A commit that does not descend
  from the run's base but holds a copy of the run's first build (an amend, or the same patch: the change rebased or
  backported to another branch) is measured from that copy's parent, recorded as the build's `base` (delta-5 P-2).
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
- **An independent role** gets the requirements, the build (the commit, and the command that takes a copy of it: no worktree is made, the owner, 2026-12-27) and the artifacts.
  It never gets the author's notes: the packet lists them as `withheld`. QA judges the work, not the author's account
  of it.
- **Each packet issues an assignment token** for that role and the commit then under review. An independent review
  must quote a token of its own role, for the commit it reviews, not used before: one packet, one review (review
  L-2, M-4). A packet taken before the run moved on still answers for its commit: that review is recorded against the
  build it reviewed (it can withdraw a pass the run recorded there, §5), and as the role's last review it leaves the
  current build without that role's review until the role reviews it. **This holds after a supersede too** (delta-7
  S-1): the superseded run takes a failing or blocked review answering one of its own packets — never a pass — and
  what that review finds is carried into the line's run (§5, "Superseding").
- **A retest packet hands over the fixed defects** (`to_verify`: each with its reproduction, expected and actual), so a
  fresh-context verifier knows what to re-test (review L-3).

## 5. Reviews, defects and the gate

**A review counts** (`team.review.record`) only when:
- **independence:** for an independent role, the reviewer is not the author, by identity and by context
  (`E_PERMISSION` otherwise) — nor any identity that put a build of the run under review (`builds[].builder`; a record
  written before delta-5 kept only its id, `builds[].by`), nor an author or builder of a run it superseded
  (`carried_authors`): the identity that built a change is not independent for it (delta-5 P-1). Nor is an identity
  that **built a commit of the run's change outside the run** (delta-6 Q-2, Q-3) — the change is what the current
  build adds to its base (`git rev-list <base>..<build>`): one whose `team.run.start` of such a commit was refused (the
  refusal is recorded in `team/claims.jsonl`: it is the only place the record learns that a second developer made a
  commit that the line's author later takes into its run), and the author or a builder of any other journaled run with
  a build that is one of those commits, has its tree (an amend, or that snapshot elsewhere) or makes its change (the
  same zero-context patch: a cherry-pick, a backport, a rebase) — so the author of a passed change does not review its
  backport, whichever run came first. A claim is matched the same three ways, and both are matched a fourth way: **a
  commit folded into the change** (delta-7 S-3) — every changed line of that commit's own diff, or of its run's change
  up to it, is a changed line of the change (a squash of a change and its fix, a squash merge, a commit taken into
  another with `reset --soft`) — and a fifth: **a part of the source's work** (delta-8 T-2) — every changed line of the
change, or of one commit inside it, is a changed line of that commit's own diff or of its run's change up to it (one
commit of a multi-commit run backported alone, some of a commit's lines carried by hand, a second developer's commit
cherry-picked into another's run; a diff from no parent, a whole snapshot, is not taken for this, as it holds every
line of its tree) — and a sixth: **the source's work carried together with lines of the carrier's own in the same
commit** (delta-9 V-3: `cherry-pick -n` and a version bump, a line of a fix carried beside an edit). Over the files both
the change (or one commit inside it) and the source's diff touch, and their **telling** lines (at least 8 characters
without whitespace, a letter or a digit among them: not a brace, `else:`, `pass`), compared as above: the lines in
common hold **two or more added lines of the source**, or **one**, when the lines in common are at least half of either
side's telling lines there. Two people who change the same line differently share only its removal, which is not an
added line of the source. Unverified records lend no authorship, and a run whose record cannot be read and may
  hold a commit of the change — or that nothing attributes — refuses the independent act (`E_CHECK_FAILED`, delta-7 S-4):
  who built that commit is unknown. **Independence is read as the record is now** (delta-7 S-2): a later `team.run.start`
  (accepted or refused; a refused start asks the question its checks asked, the change from the start's base: delta-9)
  or `team.build.update` (accepted or refused: a refused move is a claim too, delta-8 T-6) that
  shows an identity built a commit of a run's change marks that run
  (`learned_authors`, with the builds whose change holds the commit), and from then on its passing acts there — passing
  reviews, verifications, rejections and escalation decisions — no longer count for the gate (unmet or fail, saying
  why) nor for a pass the run recorded on those builds; acts that hold a gate back stand. The command learns from every
  run as it is **after its own write** (delta-8 T-4), and an independent act watches the journal from before it reads
  who built what until its own record is journaled: a claim by the acting identity, or a run whose builds changed,
  appended in between abandons the act's write (nothing is written) and the act is checked again (at most five times,
  then `E_REVISION`) — so an act and a start that land in the same instant always see each other one way or the other.
  A run that **cannot be read** is not skipped (delta-8 T-5): what its damaged record still says (unverified, used only
  to make an answer stricter) — or, when nothing of it reads, the builds the journal gives it, each alone — is asked,
  and the mark is kept as a journal line (`learned`), read with the record once it reads again. And **a reviewer does
  not start a run of a change it reviewed** (`E_PERMISSION`, as it does not move one; a damaged record that still names
  it as a reviewer counts): the refusal is a claim, so its passes there stop counting;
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
  assignment of a packet for that commit and an independent role of the run (`E_PERMISSION` for the author, a builder
  of the run, an author of a run it superseded, or an identity that built a commit of its change, as above).
- **Rejecting is never the author's** (review H-2): the reviewer who found a defect may withdraw it; anyone else needs
  a recorded escalation decision (`team.escalate … decision reject_defect`), quoted as `decision`. Reopening is not the
  author's either. A reopen may name the build on which the fix was found not to hold (`commit`); a reopen that names
  none withdraws every verification of that defect (delta-6 Q-1, below). A defect a superseded run verified or rejected
  was not carried: it is reopened on that run, and the reopen is carried into the line's run (delta-7 S-1).

**The gate** (`team.gate`):
- **pass:** every selected independent role reviewed **the commit under review** with a passing verdict, and every
  blocking defect is verified, or rejected by its finder or by an escalation decision — each by an identity still
  independent for the run as the record knows it now (delta-7 S-2);
- **fail:** a blocking defect is open, or a review failed;
- **unmet:** anything else, such as a missing review, a review of an older commit, a `blocked` review, or a
  non-trivial run with no independent role at all. Unmet is never pass.
- A run's gate is reported **as its line knows it** (delta-8 T-1): a pass its own reviews make but its line has since
  contradicted about that build (below) is `fail` (or `unmet` for a blocked review), saying so; a line never turns a
  run's unmet or fail into a pass. `team.gate` reads every run of the home for this, and so does each command that
  returns a gate after its write.
- **…and as every line knows that build** (delta-9 V-1): a pass of a build that **another line** knows is broken (a
  failing last review there, a blocking defect found there and not verified there, a verification there reopened) is
  reported `fail` — `unmet` when that line's word is a blocked review — with a `why` naming that line and its reason, and
  `gate.line_state: pass` keeping the line's own judgment, which the holds read (below). `team.gate` lists such a build
  under `contested_passes` (with the reasons), not under `passed_builds`, and gives `commit_state`: the current build's
  state over every run of the home that reviews it, computed as `team.runs {commit}` computes it (its `state`, each
  run's row). A line that has recorded nothing about the build (a fresh run not reviewed yet) contradicts nothing: the
  gate still passes, and `commit_state` says `unmet`. Every command that returns a gate (a review, a defect update, an
  escalation, `team.build.update`: delta-9 V-4) returns the gate `team.gate` reports.

**Escalation and conflict** have a command (review M-3): `team.escalate` records a decision by the role's
`escalates_to`, or by the owner (a person: an agent is refused as owner), never by the author or a builder of the run
(nor anyone not independent for it, as above), about that role's own defects:
- one more attempt for a role whose budget is spent (at most two per role over the change);
- a disputed defect rejected (the rejection quotes the decision, which must be a rejection of that defect);
- a disputed defect upheld (then nobody rejects it, not even its finder).

A decision that could never take effect is refused, not recorded (delta-3 R-10): a grant past the two, and any further
decision about an upheld defect. Once a role's grants are spent, the budget refusal says its last verdict stands.

**A commit with an unfinished run never starts clean** (review M-3, delta-3 R-2). Unfinished means a gate that is not
pass, on a run not superseded — or a run whose record cannot be read. A run is superseded only by a successor that
really did it (delta-4 N-3): its record reads, checks against the journal, and names the run in `supersedes` or
`also_supersedes`. A mark whose successor was never written (a start that died after marking), or whose "successor" is
a file nobody journaled (a forged or legacy-shaped record at that name), supersedes nothing. The rule holds for:
- the same commit, a commit with the **same tree** (an amend, a no-op rebase, that snapshot committed elsewhere such
  as a squash — but **not an older state the build recreated**, as a revert or an empty commit recreates its parent's:
  that old snapshot is not the build's change, delta-5 P-2. An older state is **the build's base or an ancestor of it**
  (delta-6 Q-4): a commit between the base and the build with the build's tree — inside the change under review, as a
  feature commit whose experiment on top was reverted — is that very code and matches. The base is the change's, or,
  from a build moved onto a rebased or backported copy on, that copy's parent) and a commit with the **same patch**
  (a rebase onto a moved base, a cherry-pick: `git patch-id --stable` of the **zero-context** diff, so a nearby line
  edited on the new base does not change it, delta-5 P-3; a rename is not followed);
- a run whose record was changed, damaged or removed outside `team.*`: it blocks the commits the journal says it
  reviews (and those the damaged record still names) and every build that holds them (below), and `team.runs {commit}`
  lists it with its error. A record that
  nothing attributes (not JSON, never journaled) blocks every start and every `team.build.update` in the home. There is
  no command that forgives one: the repair is to restore the record to the revision the journal names;
- `team.build.update`, which refuses to move a run onto a commit another unfinished run reviews.

The new run continues the old one (`team.build.update`) or names the run it `supersedes`: a run of the same change (its
commit, or one with the same tree or patch), not superseded already. Superseding takes over every unfinished run of the
change; each is marked, and their unresolved defects, their **roles**, and the **attempts and grants** their roles used
come along (delta-3 R-7): a new run does not reset a budget. Only counts a record can honestly hold are carried —
non-negative integers; anything else in an older record (a forged legacy record's `-50`) carries nothing (delta-4 N-7).
**A superseded run takes only late evidence** (delta-7 S-1): a failing or blocked review by an independent role
answering one of its own packets (taken before it was superseded, for a build it reviewed), and a reopen of a defect it
verified or rejected. Both can only withdraw a pass the run recorded (below), never add one: a passing review, a packet,
a fix, a verification, a rejection, an escalation and a move are refused there, and the refusal names the line's run,
where they go. What late evidence finds — a new defect, a reopened one — is **carried into the line's run** (its last
successor), as a supersede carries an unresolved defect, so the line's gate holds it as it would had no supersede
happened; the late review itself stays on the superseded run and does not take the role's last review on the line's
run (a carry that fails — the line's run busy past the wait — is reported in `carried_to.error` with the ids not
carried; the late record stands). The line's run refuses a predecessor's packet and the reopen of a predecessor's
resolved defect by naming the run that takes them. A late record that lands on the run between a supersede's mark and its new record (when the run does
not yet know) is caught by that start, which carries it after writing. A run that supersedes a reviewed or failing run
is never trivial. If a start dies after marking, before its own record exists, the marked run still counts as unfinished
and can be superseded again.
All of this — the look at every run and the new record — happens under the home's start lock, which `team.build.update`
takes too, so concurrent starts make one run. `team.gate` shows escalations, the supersede chain and the carried budget.

**Which builds a run holds open** (delta-4 N-1, N-2, N-4; delta-5 P-2). A pass vouches for the build it passed on, not for
the builds before it. A run's *line* is the run and each run that really superseded it. A run **passed on** its current
build when its gate passes (non-trivial, journaled), and on each build it was moved off while passing:
`team.build.update` marks that build `passed` (delta-5 P-2; a run moved before delta-5 has no such mark). The line
passed on every build any of its runs passed on — so a pass on a backport does not undo the pass on main — **while the
line holds no contradiction about that build** (delta-8 T-1).

**A build is judged by its whole line** (delta-8 T-1; `store.judgeLines`, the one answer every view reads). A build here
is the commit and every amend of it (the same tree on the same parent tree). Each run judges its own builds (its gate,
its `passed` marks, the withdrawal below); the line then reads **all its runs' records** about each build, and a pass any
of its runs recorded there stands only while none of them holds:
- an independent role's **last review of that build across the line** that is not a pass, or is a pass that no longer
  counts on its run — the last by the time it was recorded (one run's reviews in their own order; on a tie, the one that
  is not a pass);
- a **blocking defect found on that build** whose latest copy across the line (a supersede or a late carry copies it;
  the copy with the latest history entry is its state) is neither rejected nor verified on that build without a later
  reopen naming it or no build;
- a blocking defect **verified on that build and reopened** afterwards, naming it or no build.
So a re-review of the same commit (or of an amend) by supersede that fails it, and a late review on a superseded run
recorded after the line's run passed that build, withdraw every earlier pass of it; a later pass of that role (or the
defect verified there) restores it: the latest word about a build decides. The holds, the unfinished check (the line's
run is unfinished again, and a fresh start is told to continue it), the remedies, `team.gate`, `team.runs` and the gates
the mutating commands return all read it. **Lines are judged apart for the holds**: a fresh run of the same commit that
does not supersede the passing run is another line; it holds the build through its own holds (its gate fails there),
and the first line's pass still counts for the first line's own holds (a contradiction across lines in the holds would
hold each line's fix against the other's: neither could move onto it). **What is reported reads every line** (delta-9
V-1): the first line's `team.gate` and its rows in `team.runs` say `fail` for that build (`line_state` / `line_gate`
`pass`), and `team.runs {commit}` gives the commit's state over every line (`state`).

**A pass the record contradicts is withdrawn** (delta-6 Q-1). The mark vouched for the build as the gate stood when
the run left it; the record can learn more afterwards (a review answering a packet taken before the move, a defect
reopened). The pass on a build the run left no longer counts once the record holds any of:
- an independent role's **last review of that build** that is not a pass — also recorded on a superseded run — or that
  is a pass by an identity the record has since learned built the change (delta-7 S-2);
- a **blocking defect** found on that build, on an earlier one, or carried into the run — one the pass relied on, or
  found on that very build — that is neither rejected nor verified on that build or an earlier one, by an act that
  still counts: a defect found on it after the move and fixed on a later build still withdraws it, because that build
  has the defect;
- a **verification the pass relied on, reopened** — after its last verification on that build or an earlier one,
  naming no build or one of those builds. A reopen that names a later build says the fix does not hold there, which
  does not contradict the measurement on this one.

A defect found on a later build withdraws nothing (that build's change may have brought it), and neither does a
rejected one. The rule reads the record as it is, so the order in which a move and a late review land does not change
the answer (the re-review's race: 3 of 8 rounds kept the pass before). A withdrawn build is held like any build its
line has not passed on (`held_as: withdrawn`, with the reasons): its docs child is not trivial, a run on it does not
start clean (the line's author is told to move the line there, which carries the defect), no refusal names it to build
on, and `team.runs` says `fail`. The mark itself stays in the record (it says what was true when the run left);
`team.gate` and `team.runs` list `passed_builds` and `withdrawn_passes`. **A run moved back onto a build it passed on and
left** is judged there by its current gate alone (delta-7 S-5): while it is the current build the old mark is not
read, so the holds, the remedies, `team.runs` and `team.gate` give that commit one state. Every build
of every run is **held**, except the builds its line passed on and the builds checked trivial (prose, their ancestry
clean at the time). A held build is matched in a commit's ancestry by commit, tree (as above: never an ancestor whose
tree it recreated) or zero-context patch — a rebase or cherry-pick of a held commit is the same change, as
`team.run.start` says. It is **covered** only when a build its line passed on — that commit, or an amend of it (the same
tree on the same parent tree) — is in the commit's ancestry and descends from the matched build: that build holds the
change and what the line passed with it (a fix). Another run's pass covers nothing: it was never told what the line
found. So:
- **a trivial run** is refused while its commit or an ancestor holds an uncovered build (§3);
- **a run is not started on a build that holds an uncovered build of another line**, nor moved onto one by
  `team.build.update`: it would be selected from its own diff and never told the line's defects. That line reviews the
  build instead, with its roles, defects and attempts;
- **the broken commit a run moved past** (it failed there, then passed on its fix) is held: its docs child is not
  trivial, and it gets no fresh run that would not know the defect. A rebased or backported copy of a reviewed branch
  is covered only by a pass on that commit or an amend of it: it is reviewed again.

**What a refusal names** (delta-5 P-1, P-2). The refusal of a start or a move lists, in words and in
`details.remedies`, only what is open to the caller, and each remedy is first checked with the checks its own command
runs, so none is refused in turn:
- `move` — the line's author continues the line's run on the commit (`team.build.update`, also onto a rebased or
  backported copy of its change); named only to that author:
  another identity is never told to put its commit into someone else's run, where it would be a builder of a change it
  could not review, reviewed against another author's task;
- `supersede` — a run of the same change (the commit is the line's current build, or has its tree or its patch: an
  amend, a backport) supersedes the line, carrying its defects, roles and attempts — open to any identity that did not
  act for an independent role on the line (delta-7 S-2), whose run it then is; the line's authors and builders are
  carried too, and stay non-independent for it;
- `build_on` — a commit to build on instead: a build the line passed on, or the parent of the held build, each clean;
- `wait` — the line's run is unfinished on a build the commit descends from, and the commit's ancestry is checked
  again with that build counted as passed: `wait` is named only if nothing of that line is then held (delta-6 Q-6; a
  merge that also holds the line's earlier, broken build is not told to wait).
The runs a start supersedes, and the run being moved, are its own line. A record refused on a superseded run names the
line's run, where it goes, and what the superseded run still takes; a record refused on the line's run that belongs on a
predecessor (its packet, its resolved defect) names that predecessor (delta-7 S-1).

`team.runs` lists the runs, each with the builds it passed on (`passed_builds`). Of a commit (`team.runs {commit}`), it
lists every run with a build that is that commit, has its tree (as above) or makes its change (its patch), and every run
that cannot be read and may be one of them. Each row says how it matched (`matched_by`), which build (`matched_build`),
that build's own `gate` — **its line's state of that build** (delta-8 T-1: one build, one state in a line, whichever of
its runs is asked), but never `pass` while another line knows that build is broken or blocked (delta-9 V-1: `fail` or
`unmet`, with `line_gate: pass` and `other_lines`, the reasons) — the run's gate on its current build as `team.gate`
reports it (`run_gate`) and the build it passed on (`passed_on`); and `state`, the commit's state over every row:
`fail` when a row fails, else `unmet` when a row that is the build itself or an amend is not a pass (or a run that may
review it cannot be read), else `pass`.
`build` is `current` or `earlier` for the build itself or an amend of it (the same tree on the same parent tree). Of an
earlier build, `fail` is decided first: where the run passed on it and left it but the pass was withdrawn (above;
`unmet` if only a blocked review withdrew it), then `pass` where the run passed on it and moved on, else `fail` where a
review of it failed or a blocking defect was found on it, else `unmet` (delta-4 N-1, delta-6 Q-1). A pass vouches for a
build — a change from its base, with the roles its own diff selected — not for a tree: a commit matched **by patch
only** (delta-5 P-4) or **by the same tree on another parent** (another diff, which nobody reviewed and which may select
other roles: delta-6 Q-5) is `build: copy` (with `copy_of`), and its gate is `fail` where the build it copies failed,
else `unmet` — never `pass`. `matched_by` stays `tree` for both an amend and a same-tree copy.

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
takes about 0.3 s and `team.runs` about 0.15 s (T-TEAM-SCALE; the delta-2 code took about 27 s for each). **Patch ids
are computed only where file lists collide** (delta-4 N-5): a patch id needs a full diff (9.7 s over this repository's
1,059 commits), a commit's file list only a tree comparison (0.11 s for the same commits), and two commits with the same
patch change the same files. So a home whose records hold no facts (written by delta-2) costs one file-list pass per
command, not a diff per run (T-TEAM-FACTS). A commit a record names and the repository does not have (a run of another
clone, a commit gone with its branch) has no file list; it no longer shifts the others of its batch onto the wrong
commits (found while verifying delta-7: it hid a patch copy of a held commit; T-TEAM-FOREIGN-COMMITS).

**A legacy record** (delta-3 R-6) — no checksum, no revision, never journaled: a record from before the checksum. It is
read, marked `integrity: legacy`, **never passes** (its gate is unmet), and is never stamped by an ordinary write: the
one write it takes is being superseded. A record with a revision and no checksum is not legacy: it is refused.

**What this does not protect against:** someone who rewrites the journal as well. A local file is forged by whoever can
write it; git history and the audit log are the defence there (delta-2 NEW-4). A forged legacy record can only hold its
commit, never pass it, never supersede another run, and never lend its facts (tree, patch) to another commit: only
journaled records are a source of facts. A busy lock is `E_REVISION` (try again) — also when a command's look at every
run meets a writer stalled past the wait: it never calls that run "changed outside team.*" (delta-4 N-6). An empty or
garbage lock is broken once it is five seconds old (NEW-6); a writer stalled that long between creating its lock and
writing its token is refused at the lock's fence before its journal line, the commit point of a write. **A record of
delta-1** (`14451eec`: a checksum and a revision, no journal) is "a checksum the journal never saw": it blocks its
commit and cannot be superseded or repaired, because the journal names no revision to restore it to; the way out is to
remove the file (delta-4 N-8). Only review homes hold such records.

**Conflict.** The builder answers a defect with evidence or fixes it. A disagreement evidence does not settle goes to
the role's `escalates_to` (the technical director, or the designer for gameplay and balance), who decides and records
it. The owner decides what the owner reserves: `[질문]` items, product direction, releases.

## 6. Orchestration

Studio does not start agents and assumes no paid API. Any orchestrator can run a team:
- a Claude Code session with its subagents;
- a person;
- another tool.

It opens a run, hands each role its packet, and records the results through the CLI. In this repository the author
session launches reviewers with Claude Code's Agent tool. Each reviewer runs in its own context, on its own copy of the
commit (a worktree until #307), records its review through `team.review.record`, and is identified by the honest label
"separate context, same model family, launched by the author session".

Budgets:
- three attempts per role, then escalation (enforced);
- at most three agents at a time on this host, for memory (`agents/policy.json`): guidance for whoever launches
  agents. Studio starts none, so it does not enforce it (review L-7).

**The assignment token is a binding, not a secret.** The orchestrator issues it, so it proves which packet a review
answered, not that the author could not have read it. Independence rests on the reviewer's separate context, copy of the
commit and identity, as ADR-0012 states.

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
- **The descendant rule is strict on purpose** (delta-4 N-4): while a run holds a build open, no other run starts on,
  or moves onto, a build that holds it — so a run left unfinished (a regression review blocked by host load, say) holds
  every later build of its line until it is moved forward, passes or is superseded. On a shared line, a second
  developer's commit on top of an open run waits for that run to pass, or is built on the held build's parent (the
  refusal says which): only the run's author moves the run (delta-5 P-1). Carrying the line's defects and roles into a
  fresh run of another author was considered and not built: that run would review the first author's change against
  the second author's task.
- A run moved off a passing build before delta-5 has no `passed` mark on it: its earlier builds count as held, as
  delta-4 had it, and their descendants need the run's later pass in their ancestry. A mark written by delta-5 is read
  with the delta-6 withdrawal rule like any other: the rule reads the reviews and defects as they are, not when they
  were recorded.
- **`wait` is checked against its own line only** (delta-6 Q-6): once that line passes there, another line may still
  hold the commit; the refusal the caller then gets names that line's remedies.
- **Patch matching is by zero-context patch id** (delta-5 P-3): a rename on the new base (the rebased change then edits
  another path) and a failing merge's merged branch (its tip is not the merge's first-parent diff) are not recognised
  as the held change; a docs commit on them is trivial, as on any code nobody reviewed ("a parent needs its own pass").
  Zero context also makes the same lines added or removed at another place in the same file the same patch: stricter
  for holds, and a supersede across such a pair is allowed.
- **A tree is the held change unless it is an older state of it** (delta-5 P-2, delta-6 Q-4): the build's base or an
  ancestor of it with the build's tree (a revert's target, an empty commit's parent) is not held; the same snapshot
  anywhere else (an amend, a squash, a copy committed on another parent, a commit inside the change) is. A record that
  names no base (a legacy record without `change.base`) falls back to the delta-5 rule: any ancestor of the build.
  Commits inside a multi-commit change whose tree and patch equal no build are not held at all (the general form of
  the failing merge's branch above): a parent needs its own pass.
- **Who wrote the code is known only as far as someone told the tool** (delta-6 Q-2, Q-3; delta-7 S-2 to S-4). An
  identity is not independent for a run when it put a build of it under review, authored a run it superseded, authored
  or built another run with a build in, copied into or folded into the run's change, had a start of such a commit
  refused, or the record has since learned any of this (`learned_authors`). A person who wrote a commit and never tried
  to start a run of it, and never had one, is unknown to the record and counts as independent. What the record learns
  later, it learns at a `team.run.start` or a `team.build.update`, accepted or refused (delta-8 T-6), reading every run
  as it is after its own write (T-4); the command that learns writes the marks, under each run's lock, and reports them
  (`learned`); a mark for a run that cannot be read is a journal line, read with the record once it reads (`pending`,
  T-5); a mark it could not write (a lock held past the wait) is reported with its error and not retried. A refused
  start learns what its checks asked, the change from the start's base (delta-9; before, only the commit's own diff, so
  a reviewer refused for a change it reviewed from a base was not learned there, though the refusal said so). For a
  record that does not read at all, the builds the journal gives it are asked alone (no base): a commit inside its
  change that is not one of its builds is not found there. A claim can be made in another identity's name, which makes that identity
  not independent wherever the commit is (strict side only; the delta-6 re-review's O-2).
- **Claims are journal lines** (delta-7 S-4): forgetting one means rewriting the journal (§5: "What this does not protect
  against"), and a journal that cannot be read stops every command. A delta-6 home's `team/claims.jsonl` is still read
  and is not journaled: removing it forgets the claims it holds; a claims file that exists and cannot be read refuses
  every independent act in the home (`E_CHECK_FAILED`) until it reads or is removed. Recording a claim is best effort: a
  home that cannot be written still refuses the start.
- **A folded commit is matched by its changed lines** (delta-7 S-3), compared without their position or whitespace (as a
  patch id is) and by path (a rename is not followed): the folded commit's own diff, or its run's change up to it, must
  be inside the change line for line. A fold whose lines were edited while folding (a conflict resolved by hand, a line
  of the commit changed again in the same squash) is not recognised — the edited line is in neither diff; and a commit
  whose changed lines all appear in a change for another reason makes its builders not independent there (strict
  side). A diff with no changed line but blank ones is no evidence. Only the acting identity's own sources are diffed
  (the file lists first), so the cost follows what that identity built, not the home.
- **A part of a change is matched the same way, the other direction** (delta-8 T-2): the change, or one commit inside
  it, must be inside the source's own diff or its run's change line for line. A part whose lines were edited when it
  was carried over (a conflict resolved by hand) is not recognised, as an edited fold is not; a part of a part (some
  lines of one commit of a multi-commit change) is recognised only inside the source's run change or the source commit's
  own diff, and a source is a run's build or a claim, not every commit between its base and its build. A diff from no
  parent (a root commit's whole snapshot) is not taken as a source for this direction: every small change whose lines
  exist in that tree would match. Strict side: a small change whose lines all appear in an identity's larger change
  makes that identity not independent there.
- **A part carried with lines of the carrier's own in the same commit** (delta-9 V-3) is matched by what the two have
  in common over the files both touch and their telling lines (§5): two or more added lines of the source, or one that
  is at least half of either side's telling lines there — `cherry-pick -n` with a version bump, a line of a fix carried
  beside an edit of the same file (the delta-8 re-review's X3 and X3b: the author is now `E_PERMISSION` ×3). **Not
  recognised, so the author of the source can still review it:** exactly one added telling line of its change in
  common, when the lines in common are under half of the carrier's telling lines in those files **and** under half of the
  source's there — one line diluted on both sides (pinned as the limit: one of four lines among three of the
  carrier's, T-TEAM-CARRIED-PART); a carried line whose
  text was edited; and a part made only of lines that are not telling (`}`, `pass`, `else:`, under 8 characters
  without whitespace). **Strict side:** two changes that add the same two telling lines to the same file, or one that
  is half of either side's telling lines there, make each one's builder not independent for the other, by coincidence
  too; a learning start then withdraws that builder's passes there.
- To know all this, an independent review, a verification, rejection or reopen, and an escalation decision read every
  run of the home (as a start does) before taking the run's lock, and again under it if the run moved in between: a
  writer stalled past the wait anywhere in the home makes them answer `E_REVISION` (try again). They watch the journal
  from before that read until their own journal line (delta-8 T-4): a claim by the acting identity, or any run whose
  builds changed (a start or a move by anyone), appended in between abandons the write and the act is checked again;
  five such rounds in a row answer `E_REVISION`. A home where starts and moves land every few hundred milliseconds can
  make an act retry; nothing is ever written half-checked.
- **A late review of a build the run has left is accepted** (its packet was for that build): it is evidence about that
  build and can withdraw a pass recorded there (Q-1). Refusing it would lose that evidence. Because it becomes the
  role's last review, the current build needs that role's review again before the gate can pass. After a supersede it is
  recorded on the superseded run (delta-7 S-1): there it withdraws, and what it found reaches the line's run, but the
  line's run keeps its own last review for that role. A passing review that lands on a run in the instant between a
  supersede's mark and its new record is recorded as an ordinary one (the run cannot yet tell it is superseded); what a
  failing one finds in that instant is carried by the start.
- The cost of a start, a move and `team.select` grows with the commit's ancestry (one `git log` of it, a file list for
  each ancestor whose tree is not known): about 1 s at 20,000 commits and 5 s at 100,000 (the delta-4 re-review's P-5).
  A refusal checks each remedy it names, so it costs a few ancestry walks more.
- **What a start costs with its caller's history** (delta-8 T-3, delta-9 V-2). A start asks whether each run its caller
  acted on holds the commit (the reviewer check, the remedies' check, the learning). Delta-7 asked git four times for
  every build of every such run, inside the start lock: 13.5 s refused / 7.8 s accepted at 200 reviewed runs, 96.6 s /
  61.4 s at 2,000 (`delta8/logs/bench10-before.log`). Delta-8 asked it in one batch — 2.1 s / 0.56 s at 200, 2.3 s /
  0.64 s at 2,000 one-commit changes (`bench10-after-*.log`) — but compared lines over whole changes: when the reviewed
  runs are multi-commit changes that share a file with the started commit (every Studio step touches `TESTS.md`), each
  such change's whole patch was produced and parsed, twice on a refusal, inside the lock. Now (delta-9):
  - each comparison reads only the files both of its sides touch: the line diffs carry that pathspec (literal paths; a
    name git quotes is read back; at most 2,000 paths a process) and are kept per tree pair with the files they cover;
  - a refused start's learning reuses the start's facts: the same diffs are not made twice;
  - the reviewer check's git work runs **before the start lock**, and again under it with the same facts, where only a
    run whose revision changed meanwhile is asked of git: other starts do not wait behind it.

  Measured with the delta-8 re-review's bench (`delta9/logs/bench12-*.log`: its bench11, plus an accepted start of an
  orphan commit holding only `TESTS.md` and the patch bytes each call caused; 2,000 synthetic journaled runs over the
  real repository, each a DEPTH-commit change; each start in a fresh process; the timeout is 20 s):

  | Reviewed changes | Refused start, delta-8 | Refused start, now | Accepted `TESTS.md` start, delta-8 | now |
  |---|---|---|---|---|
  | 10 × 45 commits | 3.5 s (60 MB of patch) | 0.93 s (0.6 MB) | 2.2 s (30 MB) | 0.80 s (0.5 MB) |
  | 50 × 45 | 15.5 s (319 MB) | 1.16 s (2.1 MB) | 8.1 s (160 MB) | 1.05 s (1.9 MB) |
  | 200 × 45 | 32.5 s (517 MB) | 1.82 s (5.1 MB) | 16.7 s (259 MB) | 1.52 s (4.9 MB) |
  | 1,000 / 2,000 × 45 | 30.4 / 31.5 s (re-review) | 2.65 / 3.05 s | — | 2.45 / 2.51 s |
  | 10 × 20 | 1.9 s (16 MB) | 0.86 s (0.3 MB) | 1.2 s (8 MB) | 0.80 s (0.3 MB) |
  | 50 × 20 | 8.1 s (158 MB) | 1.06 s (1.2 MB) | 4.1 s (79 MB) | 0.97 s (1.1 MB) |
  | 200 × 20 | 22.0 s (384 MB) | 1.52 s (2.9 MB) | 11.2 s (192 MB) | 1.32 s (2.7 MB) |
  | 1,000 / 2,000 × 20 | — / 22.5 s (re-review) | 2.03 / 2.24 s | — | 1.76 / 1.88 s |

  Delta-8: `bench12-before.log` (the code of `22ecc9b4`, load 19–23; the 1,000 / 2,000 rows are the re-review's bench11,
  load 11–17); now: `bench12-final.log` (load 14–19). A refused start makes one line diff, not two. While qa-all (2,000
  reviewed changes) is refused in 3.2 s, starts by another identity launched 0.3, 1, 3 and 13 s in answer as usual in
  0.78–0.83 s each, with no `E_REVISION` (lock12; the re-review's lock11 had them answer `E_REVISION` during a 30 s
  start).

  **Not bounded: a wide start.** What remains grows with the reviewed changes' lines **in the started change's files**.
  An identity that reviewed 10 or 50 of the 45-commit changes and starts a 200-commit change of 2,862 files (`e9bf910d`
  from its 200th first-parent ancestor, the `wide` kind) is refused `E_PERMISSION` in 2.7 / 11.1 s (it reviewed a part
  of that change, as the delta-8 code also answers); at 200, 1,000 and 2,000 reviewed changes the comparison passes
  git's 256 MiB buffer, and the start is refused `E_CHECK_FAILED` ("too large for one command") in 7.6 / 8.9 / 10.7 s.
  That work runs before the start lock: starts by others launched 0.3, 1 and 3 s into such a start answered as usual,
  in about 0.75 s each, with no `E_REVISION` (`delta9/logs/lock12-wide.log`). Such an identity cannot start that change
  (another identity can); a comparison git could not finish is never read as "nothing in common", as the delta-8 code
  read a diff cut off at the buffer.
- **What the line's judgment costs** (delta-8 T-1): `team.gate` and the gate a review, a defect update or an
  escalation returns now read every run of the home (its line, and the build classes in it). With 2,000 runs, a
  20,000-line journal and 500 claims (`delta8/logs/bench8.log`, load 12–17): `team.gate` 135–143 ms (18–22 ms when it
  read the run alone), a QA review 287–306 ms (137–156 ms), a review refused to the identity that built a commit of the
  change 197–207 / 349–359 / 1,751–1,836 ms for changes of 4 / 45 / 200 commits (181–188 / 288–291 / 1,602–1,637 ms).
  Since delta-9 (V-1) `team.gate` also computes `commit_state` (the rows of `team.runs {commit}` for its current build):
  with 2,000 runs (`delta9/logs/bench8.log`, load 19–26, a busier host than delta-8's 12–17) `team.gate` 329–435 ms
  (one reading of 911 ms at load 26.5), a QA review 293–356 ms (one of 940 ms), a review refused to the identity that
  built a commit of the change 245–252 / 477–493 / 888–901 ms for changes of 4 / 45 / 200 commits — the last faster
  than delta-8's, its line diffs now limited to the files both sides touch. All far inside the 10 s timeouts.
- **Lines are judged apart for the holds** (delta-8 T-1, delta-9 V-1): for the holds, a pass is withdrawn by its own
  line's records, not by another line's. Another line that fails the same commit holds it through its own holds (a docs
  child, a start on it, a move onto it are refused); judging across lines there would let each line's held build refuse
  the other line's fix (the delta-8 fixer's deadlock). **What is reported reads every line:** the first line's
  `team.gate`, its rows in `team.runs` and the gate a command returns say `fail` (`unmet` for a blocked review) for that
  build, naming the other line, with the line's own `pass` as `gate.line_state` / `line_gate`; `passed_builds` leaves
  the build out and `contested_passes` lists it; `commit_state` (team.gate) and `state` (team.runs {commit}) give the
  commit's state over every run. The release manager's contract reads that gate and `commit_state`. Two limits, both
  measured (`delta9/logs/probes-d9-X5.log`, `T-TEAM-LINES-REPORTED`): the cross-line report is about the build and its
  amends, not their descendants — when line 1 passed G, then moved to its child N and passed N, and line 2 then fails G,
  `team.gate` of line 1's run on N says `pass` (with G under `contested_passes`) and `team.runs {N}` says `pass`, while a
  docs child of N and a start on N's child are refused by line 2's holds; and a run of the build that has recorded
  nothing yet makes `commit_state` `unmet`, not the gate (it knows nothing against the build). Review times across a
  line's runs are compared by the time each was recorded (`at`, milliseconds; a tie counts the review that is not a
  pass).
- Markdown that code reads outside the listed folders and names is still trivial (delta-4 N-9): the class is closed by
  category, not by reading what each file is used for.
