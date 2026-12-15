# Step 17 (#213) — independent review and its resolution

Reviewer: a fresh agent, at `e8f8d7d7`. Report: `~/Workspace/gamo-studio-artifacts/step17/review/REVIEW.md`,
with its probes and logs. Verdict: **not met**.
- **High:** H-1 (a multi-file change not atomic when the process dies) and H-2 (ids changed by replacement).
- **Medium:** six, M-1 to M-6.
- **Low:** L-1 to L-8.
- **Mutations:** 12 of 12 of the reviewer's one-line changes survived the Step 17 tests.

## Resolution (`267f28b5`)

| Finding | Fix | Test |
|---|---|---|
| **H-1** a writer that dies half-way leaves one file changed and a temporary, and nothing recovers | A fsynced write-ahead journal beside the data lock. Every content command recovers first: before-bytes back, temporaries removed, the writer's record `rolled_back` (recovered), audited in both homes | T-CNT-CRASH (a child killed between its renames; recovered from another home) |
| **H-2** ids changed by replacing an entity or an array; integer duplicates unchecked | Positional id identity across any replacement; duplicates of every scalar type (numbers per collection) | unit T-CNT-CORE-IDS |
| **M-1** `stale_sessions` empty from the CLI and full of stopped sessions from a gateway; the session never told | Live sessions of the project from the home's session lease (the gateway records project and `include_dirty`); `session.get` shows `content_stale` | T-CNT-RUNTIME (CLI and session view) |
| **M-2** "restart it" did not bring the change in | The advice says what each session does: with `include_dirty` at restart, from the commit only after a commit; tested as written | T-CNT-RUNTIME |
| **M-3** `exit.next`, `levels[].scene`, a coin's `item` never read | The game follows `next` to that level's scene and values each coin by its item | T-CNT-DATA-FOLLOWED |
| **M-4** the lock per Studio home; a window after the in-lock read | The lock and journal in git's common directory, keyed by the game folder; each file re-hashed right before its rename; `local_changes` before the lock; the state after the read-back | T-CNT-TWO-HOMES (3 races; the window) |
| **M-5** format 2 changed without a bump | Format 3; 1→2 restored; 2→3 adds the cap at the game's default (99), keeping one already present; fixtures of both shipped files | unit T-CNT-CORE-FORMATS, T-CNT-MIGRATE-SCHEMA |
| **M-6** the price assertion passed for the wrong reason | The price measured on its own | T-CNT-PRICE |
| L-1 `local_changes` misreported Studio's own writes | The latest transaction that touched each file, in time order | — |
| L-2 negative and oversized rects; the exit not checked as built | Positive bounded sizes; `x-centred-bounds` for the exit | unit T-CNT-CORE-BOUNDS |
| L-3 revert audit without ops; a failed read-back audited committed; a dry run made a folder and a lock in the home | Ops from `diffDocs`; `unverified` state; a dry run takes no lock and writes nothing | T-CNT-RUNTIME, T-CNT-LINKS-DRYRUN |
| L-4 untested guarantees | Each correction has a test that fails without it (below) | — |
| L-5 a symlinked data folder or file | Real paths compared; a linked data file refused | T-CNT-LINKS-DRYRUN |
| L-6 a v1 cooldown rounding to 0 | Refused | unit T-CNT-CORE-FORMATS |
| L-7 reference sessions labelled conformance "stale" | Info, predates Step 17; not changed | — |
| L-8 the brief's content categories | CONTENT.md §7 | — |

Each correction was removed in turn, in a separate worktree, and its test failed: 17 of 17
(`step17/mutations_review_fixes.txt`). Runs: content17 integration 9/9 (`step17/fix17r_run1-2.log`); unit
173/0.

## Delta re-check (same reviewer, at `218d63db`)

Report: `~/Workspace/gamo-studio-artifacts/step17/delta/DELTA.md` (SHA-256 `aabf377f201b5d4a0667…`, the full hash in
the appended section).
- **Resolved, each re-measured by the reviewer:** H-1, H-2, M-1–M-6, and L-1, L-2, L-3, L-5, L-6.
- **New:** N-1, N-2, N-3 (medium), N-4 (low).
- **Verdict:** **met after listed non-blocking corrections**, with N-1 to N-3 to be fixed before closing.

**An evidence correction.** The table above said "content17 integration 9/9 (`fix17r_run1-2.log`)". That was
not shown by those logs: run 1 was 8/9, and run 2 re-ran only the failing test after the test had changed.
The reviewer's single run at `218d63db` is 9/9. From here, a count names one run of one commit.

| Finding | Correction | Test |
|---|---|---|
| **N-1** recovery put back old bytes over edits made after the crash, and ran inside reads and dry runs | Recovery runs only in writing commands, under the lock. It puts back only a file that holds the dead writer's bytes; a file changed since is kept and named. A read says `pending_recovery` | T-CNT-CRASH (a read changes nothing; an edit after the crash is kept) |
| **N-2** `next: null` validated and crashed the game | `next` is a string; the game handles a missing one | unit T-CNT-CORE-DELTA |
| **N-3** a renumbered level, or a level pointed at another scene, validated and broke the game | `x-scene-sets`: a level's scene must declare that level (`scene_mismatch`) | unit T-CNT-CORE-DELTA |
| N-4 a session stale after a revert of its change | A revert of the change that marked a session clears its mark | T-CNT-LOCAL-REVERTS |
| N-4 L-6's refusal as `E_INTERNAL` | A migration that refuses a file answers `E_CHECK_FAILED` | — |
| N-4 sessions of other homes not named | Stated (CONTENT.md §5) | — |
| Surviving guarantees: R01 `..` asset guard, R02 vertical bounds, R03 "changed by Studio", R07 revert over a later change, R08 revert twice, R11 the exit's place, R12 the player's speed | Tests that fail without each | unit T-CNT-CORE-DELTA, T-CNT-LOCAL-REVERTS, T-CNT-DATA-FOLLOWED2 |
| R05 `intact` always true; R06 the read-back; R09 another project's sessions; R10 `coin_toast` | Stated: `intact` is false only when a rollback's own rename fails (not injectable here); the read-back is nearly unreachable behind the shared lock and the re-hash; another project's session needs a second adopted game (Step 27); the toast's text is not in the game's readable state | — |

## Appended: the reviewer's report (unedited)

# Independent review — GAMO Studio Step 17 (#213): Game Data, Transactional Config and Content Authoring

- Reviewer: a fresh agent context that did not build Step 17. Everything below was run by the reviewer; nothing
  is taken from the designer's logs unless it says so.
- Commit under review: `e8f8d7d7` (origin/main). Step 17 itself is `a33f064e`; Step 18 (`f94ed6c8`) changed
  the content schema, data and migration (see M-5).
- Worktree: `/home/merti/Workspace/gamo-studio-review/step17/wt` (detached at `e8f8d7d7`). Studio homes:
  `/home/merti/Workspace/gamo-studio-review/step17/home/<probe>`. Test temp: `.../step17/tmp`.
- Probes: `/home/merti/Workspace/gamo-studio-review/step17/probes/`. Logs: `.../step17/logs/`.
  `SHA256SUMS` covers both, and this file.
- Host while measuring: load 0.4–5.5, `MemAvailable` 9.2–12.2 GB, swap full (8191/8191 MB) throughout.
  Each log starts and ends with `uptime` and `free -m`. No timing-sensitive test failed, so nothing needed a
  rerun for load.

## Verdict

**NOT MET.**

The headline flow works. Through the CLI I changed the reference game's cooldown, price, landmark asset,
block area and a UI string as one two-file transaction. Each change showed up in new Godot sessions. The
revert gave the files back byte for byte, and play went back to how it was. After the change, step mode and
engine-fixed-step at 1x, 10x and 20x gave the same state hash, including across the level change.

Three acceptance items are only partly met:

- **Role violations.** The protection against editing ids is easy to get around. Studio accepts a change that
  renumbers level 1 and calls the data valid, and the game then fails to build the level (H-2).
- **Transaction failure.** A process that dies between the two renames leaves the change half-written. It
  leaves no audit entry and Studio cannot undo it (H-1).
- **Stale revision.** The compare-and-set holds inside one Studio home. With two homes on one checkout, both
  writers were told "committed" and one change was lost (M-4).

There are also several medium findings in what the design document promises:

- the stale-session report (M-1, M-2);
- data fields the game never reads (M-3);
- a format change made without a version bump (M-5);
- an acceptance test whose price assertion passes for the wrong reason (M-6).

## Acceptance criteria (#213)

| # | Criterion | Result | Evidence |
|---|---|---|---|
| A1 | Change the reference cooldown, price, asset and area through the CLI and see the change at runtime | **MET** (its test is confounded: M-6) | `logs/int_content17_run1.log`: content17 integration 4/4 (153 s), T-CNT-RUNTIME as designed. The probes measured each change on its own (`logs/p06_runtime.log`): price 4 alone leaves the player at the exit (x 603) with 3 coins and no exit (`price_only`). Moving the block alone stops the route at 2 coins (`block_only`). The cooldown, asset and wall results reproduce. |
| A2 | Rollback restores the exact result | **MET** | Integration T-CNT-RUNTIME passes (sha256 of both files; play back to dashes 1, level 2, wall 292). `logs/p02_tx.log`: revert B then A gives the original revision and bytes (`exact: true`). A file hand-formatted with 4-space indentation comes back to its exact bytes. `logs/p07_cli_daemon.log`: the CLI revert leaves `content.json` byte-identical (`cmp`). |
| A3 | Reject dangling references | **MET** for what Studio checks, but the game ignores both checked references (M-3) | `logs/p01_core.log` and unit T-CNT-CORE-REFS: `next: level-9` and a coin item `gem` are refused. Removing the only item is refused, with 5 dangling references listed. |
| A4 | Reject invalid units | **MET** as documented (§2: a change that *names* another unit) | `logs/p01_core.log`: `s` for ticks, `px` for px/s, 0.5 ticks and −1 ticks are refused. A change that names no unit is accepted (by design). Negative sizes are a bounds gap (L-2). |
| A5 | Reject role violations | **PARTLY** | Editing an id or the format in place is refused. Replacing the whole entity, or the array that holds it, changes or duplicates ids freely, and the game breaks (H-2). |
| A6 | Reject a stale revision | **PARTLY** | One home: 6 rounds of 6 concurrent writers gave exactly one commit per round, the rest `E_REVISION` (`logs/p04_race.log`). Two homes: 5 of 6 rounds had two "committed" writers and one change was lost (M-4). A hand edit saved after the in-lock re-read is overwritten (`logs/p10_window.log`). |
| A7 | Reject transaction failure | **PARTLY** | An in-process failure (the `faults` hook) is rolled back byte-exact and audited `rolled_back` (integration T-CNT-REFUSE). A process killed between renames leaves a half-written, unaudited change that cannot be undone (H-1, `logs/p03_crash.log`). |
| A8 | 1x/10x/20x compatibility after a config change | **MET** | Integration T-CNT-SPEEDS passes. `logs/p06_runtime.log` `speeds`: step = EFS 1x = 10x = 20x, sha256 `af999aba…` at tick 300. `logs/p06c_runtime.log` `speeds_level2`: across the level 1 → 2 scene rebuild (data read again; level 2 block, level 2 price and a string changed), all four are `c33cbaea…` at tick 700, level 2. |

Other parts of the execution prompt and the Global contract:

| Item | Result | Evidence |
|---|---|---|
| Hot reload vs restart stated; never a claimed live update | **PARTLY** | No live claim: `reload: restart`, and a running session keeps its values (`p07`: dashes 1 after the change). The report of which sessions are stale is wrong both ways (M-1), and the restart advice does not work (M-2). |
| Canonical data consumed by the actual game | **PARTLY** | Cooldown, speeds, dash length, wallet, coin places, blocks, exit place, size and price, landmark asset and frames, and the strings are read. `exit.next`, `levels[].scene`, `coins[].item` and the values of items other than `"coin"` are not (M-3). |
| Immutable ids / editable balance / runtime state kept apart | **PARTLY** | H-2. Runtime state (position, coins, saves) is not in the data: correct. |
| Revision CAS, atomic multi-file change | **PARTLY** | H-1, M-4. |
| Dry run | **MET** for the game (no data file changes: integration and `p02`) | A dry run does create `content/<project>/tx/` in the Studio home (L-3). |
| Undo | **MET** | A2. Reverting out of order is refused; a second revert is refused; a revert of a revert (redo) works (`p02`). |
| Migration | **PARTLY** | v1 → v2 is exact (integration). The v2 file that Step 17 itself shipped can no longer be migrated or edited (M-5). |
| Permission | **MET** | `E_PERMISSION` without `--allow authoring`, also for `--dry-run` (`p02`). The integration CLI check passes. |
| Audit log tells the truth | **PARTLY** | A crash leaves no entry (H-1). Revert entries have no `op`. A commit that fails its read-back is audited `committed` while the caller gets `E_RUNTIME` (L-3). |
| Protect gameplay saves and existing source changes | **MET** for saves (only declared data files are written; there is no save path in `content.*`; a `file` of `../x` and a transaction id of `../../etc` are refused by the input schema, `logs/cli_readonly.log`) | Source changes: M-4 (race window); L-5 (a symlinked data folder lets the write leave the game folder). |
| Content registry for world/entity/item/upgrade/tool/ability/talent/economy/robot/UI/localization/audio/FX | **PARTLY**, design choice | Game-owned schemas plus generic annotations; the reference covers world, entity, item, economy, UI and localization strings, and assets. The other categories are neither modelled nor named in CONTENT.md §7 "Not done" (L-8). |

## Findings

### H-1 (high) — A multi-file change is not atomic when the process dies; nothing notices or recovers

- **Reproduction:** `node probes/p03_crash.mjs <wt>/gamo-studio <home>` (`logs/p03_crash.log`).
  - A child process applies a two-file change (cooldown 13, `coin_toast` "+1!").
  - `fs.renameSync` is wrapped to `SIGKILL` the process at the second data-file rename. This is what the OOM
    killer, a power loss or Ctrl-\ does. This host has lost its network twice to memory exhaustion.
- **Observed:**
  - `content.json` was replaced (cooldown 13); `strings.json` was not.
  - A temporary `.strings.json.studio-<pid>-<hex>` was left in the game's `data/` folder, where git shows it
    as untracked.
  - The transaction record stays `"state":"prepared"`.
  - No `audit.ndjson` entry exists; in this home, no audit file exists at all.
  - `content.history` does not mention it.
  - `content.get` reports Studio's own half-write as `"changed outside Studio"`.
  - `content.revert` of the prepared transaction is refused (`only a committed transaction can be reverted`).
  - A new `content.apply` on top of the half-written data is accepted.
- **Why it matters:** the prompt asks for an "atomic multi-file change", and CONTENT.md §4 says "All files or
  none". The rollback only covers an exception thrown in the same process; T-CNT-REFUSE tests only that.
  The prepared record already holds both the before bytes and the after hashes, so recovery is possible
  but is never attempted.
- **Suggested fix:**
  - Treat the prepared record as a write-ahead journal: fsync it, and fsync the temporaries and the folder
    before the first rename.
  - At the start of every content command, inside the lock, find `prepared` records. Put back the before
    bytes of every file whose hash is not its before hash. Remove `.studio-*` temporaries. Mark the record
    `rolled_back (recovered)` and audit it.
  - Add a test that kills a child process between renames, then runs `content.get` and checks that both files
    are back, there is an audit entry and no temporary remains.

### H-2 (high) — Immutable ids can be changed, duplicated and renamed by replacement; the data is called valid and the game breaks

- **Reproduction:**
  - In the content core: `node probes/p01_core.mjs <wt>/gamo-studio` (`logs/p01_core.log`).
  - In Godot, each change made through `content.apply`: `node probes/p06_runtime.mjs <wt>/gamo-studio <home>
    level_id_bypass duplicate_level` (`logs/p06_runtime.log`).
- **Observed:**
  - `set /levels/0/level 3` is refused (`role`). But `set /levels/0` with `{…level 0…, level: 3}` is
    accepted, and validation finds no problem. `level` is annotated `x-role: id`; it is the key `main.gd`
    looks levels up by.
    - The game then logs `ERROR: reference: res://data/content.json has no level 1` and
      `SCRIPT ERROR: Invalid access to property or key 'exit'`, and builds level 1 with no blocks and no exit
      (a walk right reaches x 417).
  - Adding a second entity with `level: 1` is accepted. `validateDocs` checks duplicate ids only when the id is
    a string (`content.mjs:95`), so integer ids are never checked.
    - The game silently builds the duplicate: the wall is at 420, not 292.
  - Replacing `/levels/0/coins`, `/levels` or `/items` with renamed ids is accepted. Line 133 checks only an
    object whose own schema has an `id` property, not an array of entities. CONTENT.md §2 says "a
    replacement that renames is refused".
- **Suggested fix:**
  - Check ids by identity across the whole change, not at the path that changed. Collect every `x-role: id`
    value (with its entity path) before and after the change. Refuse any entity whose id changed while its
    position stayed, unless the change is an explicit remove plus add.
  - Detect duplicates for every scalar type.
  - Add tests for the entity-replacement, array-replacement and integer-duplicate cases, and a runtime test
    that validated data always builds both levels.

### M-1 (medium) — `stale_sessions` is wrong in both directions, and the session itself is never told

- **Reproduction:**
  - `bash probes/p07_cli_daemon.sh <wt>/gamo-studio <home>` (`logs/p07_cli_daemon.log`).
  - `node probes/p06_runtime.mjs …` (any scenario; `logs/p06_runtime.log`).
- **Observed:**
  - **Missed through the CLI.** A daemon holds a ready session of the reference game (`daemon.status` lists
    it). `gstudio content.plan` and `gstudio content.apply --allow authoring` both answer
    `"stale_sessions":[]`.
    - `content.*` are `stateful: false`, so `src/cli/main.mjs:146` runs them in the CLI process.
    - There, `ctx.sessions` is undefined (`commands.mjs:68`).
    - That session then still dashes once with the new cooldown, so it really is stale.
  - **Overreported through a gateway.** `takesEffect` lists every session the gateway has ever held for the
    project, including stopped and crashed ones (`gateway.mjs:110` keeps stopped sessions in the map). In
    `p06_runtime.log`, the list grows to 11 sessions, all of them already stopped.
  - **The session is not told.** `session.get` of the running session shows nothing about content.
  - T-CNT-RUNTIME checks the name only through the test's in-process `Gateway` (`g.invoke('content.plan')`),
    never through the CLI's answer that it prints.
- **Suggested fix:**
  - When a daemon runs, have the content commands ask it for its sessions, or route them through it.
  - List only `starting`/`ready` sessions.
  - Mark each session's copy: whether it was built with `include_dirty`, and its source-tree hash. Report a
    session as stale only if its copy differs from the new data, and record that on the session (a
    `content_revision` in `session.get`, or an event).
  - Test it through the CLI with a daemon.

### M-2 (medium) — The advice "restart it (session.restart)" does not bring the change in

- **Reproduction:** `p06_runtime.mjs restart_nondirty` (`logs/p06_runtime.log`).
- **Observed:**
  - A session started the default way (`include_dirty: false`) dashes once.
  - Then `content.apply` sets the cooldown to 10, and `session.restart` is run as `takes_effect.when` advises.
  - The restarted session still dashes once (`after_session_restart: 1`).
  - Restart re-copies with the session's original input (`gateway.mjs:258–261`), so a non-dirty session
    restarts from HEAD.
- **Suggested fix:** say "a session started with `include_dirty: true` (restart keeps that setting), or commit
  the change". Or let `session.restart` take `include_dirty`. Test the advice as written.

### M-3 (medium) — Data the schema advertises, and Studio validates, that the game never reads

- **Reproduction:** `p06_runtime.mjs next_ignored item_ignored` (`logs/p06_runtime.log`).
- **Observed:**
  - Setting level 1's `exit.next` to `level-1` (valid) still takes the route to level 2.
    `main.gd:497` hard-codes `loader.begin("res://level2.tscn" if level == 1 else "res://main.tscn")`.
    `levels[].scene` (an `asset`) is ignored for the same reason. Setting level 1's scene to
    `res://level2.tscn` validates.
  - Adding item `gem` worth 5 and pointing level 1's coins at it (valid) still gives 3 coins for 3 pickups.
    `main.gd:125–127` reads the value only of the item whose id is the literal `"coin"`, and ignores each
    coin's `item`.
- **Why it matters:**
  - The two typed cross-references that acceptance criterion A3 is shown with have no effect at runtime.
  - CONTENT.md §2 gives exactly these two as its examples ("a coin's item, an exit's next level").
  - For these fields a constant in the game wins over the data — the question the prompt asks.
- **Suggested fix:**
  - Have the game follow `next` to that level's `scene`, and value each coin by its `item`.
  - Or remove these fields from the schema, or mark them as not consumed.
  - Add a runtime test per reference field (change it, see it in play).

### M-4 (medium) — The compare-and-set lock lives in the Studio home, but the data lives in the checkout; there is also an unchecked window

- **Reproduction:** `node probes/p04_race.mjs <wt>/gamo-studio <homeA> <homeB> 6` (`logs/p04_race.log`) and
  `node probes/p10_window.mjs` (`logs/p10_window.log`).
- **Observed:**
  - **Same home:** correct (36 writers in 6 rounds, one commit per round).
  - **Two homes:** in 5 of 6 rounds both writers got `ok: true` with a transaction id against the same
    expected revision. One change was silently lost, e.g. 100 was overwritten by 101.
    - In the sixth round one writer wrote, read back another revision, and answered `E_RUNTIME`.
    - Its transaction and audit entry still say `committed` (`commands.mjs:115–117`: the state is written
      before the read-back).
    - Two homes on one checkout is the normal situation here: every integration test uses a temporary home,
      on the repository's real data files.
  - **Unchecked window:** after the in-lock re-read, validation, two `git show` runs and the transaction
    record come before the rename. The last read of `content.json` is still ≥ 3.7–5.1 ms before the rename.
    A hand edit saved in that window (speed 199) was overwritten (`hand_edit_kept: false`, apply ok).
    CONTENT.md §4 says "A hand edit outside Studio is never overwritten."
- **Suggested fix:**
  - Lock beside the data: a repository-scoped lock (for example in `.git/` or a git-ignored file in the game's
    data folder), keyed by the data files' real paths.
  - Compute `local_changes` before taking the lock.
  - Re-hash each file immediately before its rename, and roll back if it moved.
  - Write the transaction state after the read-back.
  - Add a two-home race test.

### M-5 (medium) — Format 2 changed without a version bump; Step 17's own v2 file can no longer be migrated or edited

- **Reproduction:** `node probes/p05_migrate.mjs <wt>/gamo-studio <home> <wt>` (`logs/p05_migrate.log`).
- **Observed:**
  - Step 18 (`f94ed6c8`) added `player.wallet_max` to the required fields of format 2, and to the data, but
    kept `format_version: 2` and added no migration.
  - The `content.json` Step 17 shipped (`a33f064e`) now fails validation: `must have required property
    'wallet_max'`.
  - `content.migrate` answers `E_CHECK_FAILED`: the file is "already" at format 2, so no step runs and the
    result does not validate. Every `content.apply` on it fails the same way. Only a hand edit gets it out.
  - The v1 → v2 step now adds `wallet_max: 9` ("v1 had no cap"). The game's own default for a missing cap is
    99 (`main.gd:28`). The migration therefore changes how a migrated v1 game plays.
  - T-CNT-MIGRATE-SCHEMA cannot see this: its "v1" fixture is made from the current v2 and keeps `wallet_max`.
- **Suggested fix:**
  - Make it format 3, with a 2 → 3 step that adds the cap at a value that keeps v2 behaviour.
  - Keep a fixture of every format that was shipped (from git history) and test that each one migrates to
    the current one.

### M-6 (medium) — T-CNT-RUNTIME's price assertion passes for the wrong reason (the designer's surviving mutation)

- **Reproduction:** `p06_runtime.mjs price_only block_only`. Compare with the test's single transaction.
- **Observed:**
  - The test changes the price (3 → 4) and moves block 1 to x 420 in the same transaction, then asserts
    `route: {level: 1, exit: false}`.
  - With only the block moved (price still 3), the route collects 2 coins and ends at (603, 309) with no exit.
    The assertion holds whatever the price.
  - That is why the designer's mutation "the game ignores the exit price" (`return 3`) survived
    (`~/Workspace/gamo-studio-artifacts/step17/mutations.txt`).
  - The price does work: with the price changed alone, the player reaches the exit (x 603) with 3 coins and
    it stays closed.
  - CONTENT.md §5 presents T-CNT-RUNTIME as showing "the exit price from 3 to 4 coins (the route's three coins
    no longer open the exit)". That is not what the test establishes.
  - The issue comment disclosed the survivor. The Step 17 section of Progress.md says "Mutations: … (13)"
    without saying that one survived.
- **Suggested fix:** measure the price on its own (coins = 3 at the exit, exit closed), or assert coins = 3 in
  the combined run. Correct §5.

### L-1 (low) — `local_changes` says "changed outside Studio" about Studio's own writes

- **Reproduction:** `node probes/p02b_lastafter.mjs` (`logs/p02b_lastafter.log`) and `p02_tx.mjs`
  (`logs/p02_tx.log`).
- **Observed:**
  - After a `content.json` transaction and then a `strings.json`-only one, `content.json` is reported
    "changed outside Studio". `lastAfter` looks only at the last committed transaction (`commands.mjs:65`).
  - Transactions are ordered by file name, `tx-<second>-<random hex>`, so two in the same second come out in
    random order. 7 of 12 same-second pairs were misreported.
- **Suggested fix:** order transactions by a sequence number. For each file, use the after-hash of the latest
  committed transaction that touched it.

### L-2 (low) — Bounds miss negative and oversized areas

- **Reproduction:** `p01_core.log`; `p06_runtime.mjs negative_rect`.
- **Observed:**
  - Block rect `[340, 220, -40, -80]` is accepted. Godot then logs `ERROR: RectangleShape2D size cannot be
    negative` and the wall moves to x 302.
  - Exit size `[5000, 5000]` is accepted (no maximum, no bounds).
  - Exit `at [630, 350]` is accepted although the game centres a 20×60 rect there, half outside the arena.
- **Suggested fix:**
  - Rect width and height `exclusiveMinimum: 0`.
  - A maximum for sizes.
  - Check the exit as the rect the game builds (`at ± size/2`).

### L-3 (low) — Audit and dry-run details

- Revert audit entries have changes without `op` (`p02`: `revert_change_ops` all undefined), because the revert
  diff comes from `diffDocs`.
- A commit that fails its read-back is audited `committed` while the caller gets an error (M-4).
- `--dry-run` writes nothing in the game, but creates `content/<project>/tx/` in the Studio home and takes and
  drops the lock file (`p02`: `home_new_entries`). CONTENT.md §3 says "--dry-run writes nothing".
- Applying to a hand-formatted file rewrites the whole file into canonical form. The revert gives the exact
  bytes back (`p02`), and §4 documents the canonical form.

### L-4 (low) — Untested guarantees (the reviewer's surviving mutations)

See the mutation table below. Each guarantee is real in the code (the probes show it), but no Step 17 test
fails when it is removed:

- the asset traversal guard (`..`). The unit test's example path does not exist, so it fails as "missing"
  anyway;
- vertical bounds;
- "changed by Studio" reporting;
- the write lock itself;
- the `intact` report;
- the read-back check;
- revert ordering;
- "reverted at most once";
- the project filter of `stale_sessions`;
- the reading of `coin_toast`, the exit place and the player speed from data.

### L-5 (low) — A symlinked data folder lets the write leave the game folder

- **Reproduction:** `node probes/p09_symlink.mjs` (`logs/p09_symlink.log`).
- **Observed:**
  - When `data/` is a symlink to a folder outside the game, `content.apply` writes `strings.json` there.
    The containment check in `commands.mjs:40` is lexical (`path.resolve`, no `realpath`).
  - A data file that is itself a symlink is silently replaced by a regular file. The outside target is not
    written.
  - Git can commit either kind of symlink.
- **Suggested fix:** use `fs.realpathSync` on the data files and the game folder before the containment check.
  Refuse symlinked data files.

### L-6 (low) — v1 → v2 rounding can silently turn the cooldown off

- 0.004 s becomes 0 ticks (`p05`), so the cooldown is disabled; 0.51 s becomes 31 ticks.
- **Suggested fix:** refuse, or warn about, a non-zero value that rounds to 0.

### L-7 (info) — Every reference session is conformance "stale" / verdict NOT-MEASURED

- `p06b_runtime.log` `conformance`: even a clean `HEAD` session is `conformance: stale` and `session.verdict`
  NOT-MEASURED. `reference/adapter/studio.json` has no `verified_source_tree_sha256`.
- So the T-CNT-SPEEDS hashes come from sessions that Studio itself labels as not evidence.
- This predates Step 17 and is not counted against it. Running `adapter.conform` once on the reference would
  settle it.

### L-8 (low) — The content categories in the prompt are not addressed in "Not done"

The prompt lists upgrade, tool, ability, talent, robot, audio and FX content. The design deliberately leaves
schemas to each game, which is reasonable. CONTENT.md §7 should say that these categories are left to each
game's schema, and that the reference has none.

## Mutation testing (reviewer's worktree only)

The script is `probes/mut_review.py` and the results are in `logs/mutations_review.txt`. Each mutation
changes one line, runs the named test, and restores the file; a sha256 check confirms the restore.

All 12 survived: every Step 17 test still passes.

| # | Mutation (file) | Test run | Result | What would catch it |
|---|---|---|---|---|
| R01 | the `..` traversal guard of `x-asset` removed (`content.mjs`) | unit content17 | **survived** | an asset path through `..` to a `.png` that exists |
| R02 | the vertical (y, h) bounds check removed | unit | **survived** | a rect below the arena |
| R03 | every local change reported "changed outside Studio" (`commands.mjs`) | T-CNT-REFUSE | **survived** | asserting "changed by Studio" after an apply (L-1) |
| R04 | the write lock removed (`withLock` → a direct call) | T-CNT-REFUSE | **survived** | `probes/p04_race.mjs` catches it: with the lock gone, 4 of 4 rounds commit 4–6 writers on one revision and lose 3–5 updates (`logs/mut_r04_race.log`) |
| R05 | `intact` reported `true` without checking | T-CNT-REFUSE | **survived** | a rollback whose restore fails |
| R06 | the read-back after commit not checked | T-CNT-REFUSE | **survived** | the two-home race (M-4) |
| R07 | revert ignores later changes | T-CNT-RUNTIME | **survived** (108 s) | `p02`: revert A while B is newer |
| R08 | a transaction can be reverted twice | T-CNT-RUNTIME | **survived** (185 s) | `p02`: revert A twice |
| R09 | `stale_sessions` of every project | T-CNT-RUNTIME | **survived** (193 s) | a session of another project |
| R10 | the game ignores `strings.coin_toast` (`main.gd`) | T-CNT-RUNTIME | **survived** (185 s) | changing the string and reading the toast |
| R11 | the game ignores the exit place | T-CNT-RUNTIME | **survived** (115 s) | moving the exit |
| R12 | the game ignores `player.speed_px_s` | T-CNT-RUNTIME | **survived** (121 s) | changing the speed (only T-WEB-PACKDIFF does, and only in the pack diff) |

- R10–R12 survive because the code defaults equal the shipped values. They show that no content test changes
  these fields, so a constant winning over the data would go unnoticed. That is the M-3 question.
- Host during the run (`logs/mutations_review.run.log`): load 2.3–2.7, `MemAvailable` ≈ 10 GB.
- Another reviewer's Step 18 probes were running on the host at the same time. Nothing timed out.

The designer's 13 mutations (`step17/mutations.txt`) were not re-run. Their one survivor is explained by
M-6.

## Docs against behaviour

- CONTENT.md §2 "a replacement that renames is refused": false (H-2).
- §4 "All files or none": false on process death (H-1).
- §4 "Inside a lock … A hand edit outside Studio is never overwritten": only within one Studio home, and not
  in the post-check window (M-4).
- §4 "Audit: every transaction (apply, revert, migrate; committed or rolled back)": not after a crash (H-1).
- §5 "the answer names those sessions (`stale_sessions`)": not through the CLI, and it also names stopped
  sessions (M-1).
- §5 the restart advice (M-2); the price example (M-6).
- §6 "A v1 file migrates to the shipped v2 file byte for byte": true for the test's fixture. The v2 that
  Step 17 shipped cannot be migrated (M-5).
- §2 x-ref examples: both name fields the game ignores (M-3).
- Progress.md, Step 17: "A running session keeps its values and is named". It keeps them (reproduced); it is
  named only in-process (M-1). "1/10/20x equal after a change" is reproduced, and I extended it to EFS 1x and
  to a level crossing. "Mutations … (13)" leaves out that one of the 13 survived (M-6).
- COMMANDS.md and `--help` agree with the registry; the integration test checks CLI = registry for four read
  commands.

## The designer's evidence against my reproduction

| Designer claim | Reproduced? |
|---|---|
| unit 4/4, integration 4/4 (`step17/run1.log`, `run2.log`; the first run 2/4 was fixed) | Yes: unit 4/4 (`logs/unit_content17.log`), integration 4/4 in 153 s (`logs/int_content17_run1.log`). |
| Full regression `regress_e6263a12.log`: unit 159/159, integration 193/193 | The log says so, and no file is marked failing (`grep -c "^✖ tests/"` = 0). I did not re-run the whole suite (memory rule; not needed for Step 17). |
| Every change shows in play | Yes. The price evidence is confounded (M-6); the price works when measured alone. |
| Running session keeps its values and is named | Keeps: yes. Named: in-process only (M-1). |
| Revert byte-exact | Yes. |
| 1/10/20x equal after a change | Yes, and also at EFS 1x and across a level change. |
| Mutations 12/13; the exit-price survivor caught by Step 18 T-SCN-REGRESSION | The Step 18 rerun log says it is caught. The reason Step 17's own test misses it is M-6. |

Nothing I checked was fabricated or mislabelled. One claim passes for the wrong reason (M-6). Two claims are
stated more broadly than the code supports (H-1 "all files or none", M-1 "named").

## Clean-up

- Every session I started was stopped:
  - the gateways in the probes closed in `finally`;
  - the p07 daemon was stopped with `daemon.stop`.
- After every probe, the worktree's data files were restored and compared by sha256 against the originals
  (`files_restored: true`). `git status` showed only the `node_modules` symlink.
- The node_modules symlink and then the worktree were removed at the end. This directory is kept.

SHA-256 of the report file: `977558c471efef284c491c316b16748a0654be6830ec2c4c040579182f92d0a4` (archive `~/Workspace/gamo-studio-artifacts/step17/review/REVIEW.md`).

## Appended: the delta re-check report (unedited)

# Delta re-check — GAMO Studio Step 17 (#213), corrections at `218d63db`

- Reviewer: the same agent that wrote `../step17/REVIEW.md` (verdict there: NOT MET at `e8f8d7d7`).
- What was checked:
  - the code corrections in `267f28b5`;
  - the docs in `218d63db`;
  - the other Steps' fixes that landed since `e8f8d7d7`, in the content area.
- Setup:
  - Worktree: `/home/merti/Workspace/gamo-studio-review/step17-delta/wt`, detached at `218d63db`, node_modules
    symlinked.
  - Studio homes: `.../step17-delta/home/<probe>`. Test temp: `.../step17-delta/tmp`. Godot ran only through
    Studio sessions.
  - Probes: `.../step17-delta/probes/` (my original p01–p10 re-run unchanged except where noted, plus p11).
    Logs: `.../step17-delta/logs/`.
- Host: load 2.3–4.9, `MemAvailable` 9.9–12.2 GB, swap full. Each suite log starts and ends with `uptime` and
  `free -m`. No timing failure occurred, so there was nothing to rerun for load.

## Verdict

**MET AFTER LISTED NON-BLOCKING CORRECTIONS**

Every high and medium finding of the review is corrected, and I re-measured each one myself (L-4 is only partly addressed; see the mutation table):

- **H-1:** a writer killed between its renames is now rolled back by the next command. The temporary is
  removed, the record says `rolled_back`, and the audit says `rolled_back (recovered)`.
- **H-2:** replacing an entity, or an array of entities, can no longer change ids. Duplicate numbers are found.
- **M-1:** the CLI names the daemon's running session, and `session.get` shows `content_stale`.
- **M-3:** the game now follows `exit.next` and values each coin by its item.
- **M-4:** two homes no longer both commit. The window between the last read and the rename is now 0–0.2 ms.
- **M-5:** Step 17's v2 file migrates and accepts edits.
- **M-2, M-6:** the restart advice now matches what each session does, and the price is measured on its own.
- **L-1, L-2, L-3, L-5, L-6:** confirmed, each by a probe.

The suites pass at `218d63db`:

- unit: 173/173;
- content17 integration: 9/9, in one run.

1x, 10x and 20x still match after a change across the level change: the same `c33cbaea…` hash at tick 700.

The corrections brought two new problems (N-1, N-2), one residual of H-2 remains (N-3), and there are some
low items (N-4). All have narrow triggers, so I count none as blocking:

- **N-1 (medium):** after a crash, recovery puts back the "before" bytes of every file in the journal,
  whatever is there now. Hand edits made after the crash are overwritten. Recovery also runs inside **read**
  commands and **dry runs**, so `content.get` writes the game's files.
- **N-2 (medium):** `next: null` is valid in the schema, but since M-3 it crashes the game at the exit. The
  game then waits forever for the next level to load (`time.advance`: `E_TIMEOUT` after 590 s).
- **N-3 (medium, the H-2 residual):** the documented way to replace an id (remove the entity, add a new one)
  can still renumber level 1. Studio calls the data valid, and the game does not build level 1. Pointing a
  level's `scene` at the wrong `.tscn` also validates, and plays the wrong level.
- **N-4 (low):** further small items, listed below.

Apply N-1 to N-3, each with a test that fails without it, before closing. None reopens an acceptance criterion: each is a guard the correction made necessary, and each fix is small.

## Each finding re-checked

| Finding | Status | My evidence at `218d63db` |
|---|---|---|
| **H-1** crash mid-transaction | **Resolved**, with **N-1** | `logs/p03_crash.log`: the child was SIGKILLed at the second rename (content.json written, strings.json not, temporary left, record `prepared`). The next `content.get` gave `revision_is_before: true`, and the audit has `rolled_back (recovered)` with `restored: [content.json]`. `logs/p11_recover_edges.log` (c): killed after the record said `committed` but before the journal was removed. Recovery rolled both files back, record `rolled_back`, audit `rolled_back (recovered)`: consistent, all-or-none. |
| **H-2** ids by replacement; integer duplicates | **Resolved** for every reported path, with **N-3** | `logs/p01_core.log`: a level renumbered by replacement, a coins/levels/items array replaced with renamed ids, and a second level 1 are all refused. In Godot (`logs/p06_runtime.log`): `level_id_bypass` and `duplicate_level` are refused before any session; the wall stays at 292. |
| **M-1** stale sessions | **Resolved** (low residuals in N-4) | `logs/p07_cli_daemon.log`: with a daemon holding a ready session, CLI `content.plan` and `content.apply` name it and say how it picks the change up. `session.get` shows `content_stale` (transaction, revision, `picks_up`). The session still dashes once (no live update). After `session.stop` the list is empty. |
| **M-2** restart advice | **Resolved** | `p06` `restart_nondirty`: a default (from-commit) session restarted after an apply still dashes once. That is now what the advice says ("only once the change is committed"). T-CNT-RUNTIME checks both cases as written. |
| **M-3** fields the game ignored | **Resolved**, with **N-2** | `p06` `next_ignored`: with level 1's `next = level-1`, the route's exit now returns to level 1 (`level: 1, exit: true`). `item_ignored`: coins of item `gem` (value 5) give 5 for the first pickup, and the wallet cap of 9 refuses the second (`coins: 5`). |
| **M-4** lock per home; window | **Resolved** | `logs/p04_race.log`: one home, 6 writers × 6 rounds, one commit per round. Two homes, 4 writers × 6 rounds, one commit per round, none lost (it was 5/6 lost). `logs/p10_window.log`: the last read is 0–0.2 ms before the rename (was ≥ 3.7–5.1 ms). My probe can still lose an edit, but only by injecting it *inside* the patched `renameSync`, after the re-hash: an unavoidable check-then-act gap, not a defect. |
| **M-5** format 2 changed in place | **Resolved** | `logs/p05_migrate.log`: the `a33f064e` file migrates (`applied: true`), and an apply on it then succeeds. v1 → 3 gives cooldown 31 and cap 99. |
| **M-6** confounded price test | **Resolved** | T-CNT-PRICE passes. `p06` `price_only`: 3 coins, at the exit (x 603), exit shut. `block_only` still stops at 2 coins, now kept apart from the price. |
| L-1 local changes | **Resolved** | `logs/p02_tx.log`: same-second pairs misreported 0/12 (was 7/12). `logs/p02b_lastafter.log`: both files "changed by Studio" (was "outside"). |
| L-2 bounds | **Resolved** | `p01`: negative rect, a 5000×5000 exit and an exit built outside the arena are all refused. In Godot, `negative_rect` is refused. |
| L-3 audit and dry run | **Resolved** on the normal path; see N-1 for the dry run after a crash | `p02`: revert audit ops are `set`; a dry run leaves `home_new_entries: []`. |
| L-4 untested guarantees | **Partly** | Of my 12 mutations, 1 is now caught (R04, the lock) and 11 still survive. R03 among them guards the L-1 correction itself. The resolution table only claims that each correction has its own test; for the corrections that holds, apart from D14 and D16 (see Mutations). |
| L-5 links | **Resolved** | `logs/p09_symlink.log`: a linked data file gives `E_PATH` ("symbolic link") and the link is untouched. A linked data folder gives `E_PATH` ("leads outside the game folder") and nothing is written outside. |
| L-6 rounding to 0 | **Resolved** (wrong error class: N-4) | `p05`: 0.004 s is refused. |
| L-7 conformance stale | unchanged (info, predates Step 17) | — |
| L-8 categories | **Resolved** | CONTENT.md §7 names them. |

Acceptance criteria of #213, re-judged:

| # | Criterion | Before | Now |
|---|---|---|---|
| A1 | the change seen at runtime | met | **MET** |
| A2 | exact rollback | met | **MET** |
| A3 | dangling refs refused | met (refs ignored at runtime) | **MET**; the refs are followed now |
| A4 | invalid units refused | met | **MET** |
| A5 | role violations refused | partly | **MET** for the reported paths; N-3 is a data-model gap, not an id edit |
| A6 | stale revision refused | partly | **MET** (one and two homes) |
| A7 | transaction failure refused | partly | **MET** (crash between renames, and after commit); N-1 is a defect of the recovery, not of atomicity |
| A8 | 1x/10x/20x after a change | met | **MET** (`p06` `speeds_level2`: step = EFS 1/10/20 = `c33cbaea…` at tick 700, level 2) |

## New and residual findings

### N-1 (medium) — Recovery overwrites edits made after the crash, and runs inside read commands and dry runs

- **Reproduction:** `node probes/p11_recover_edges.mjs <wt>/gamo-studio <home>` (`logs/p11_recover_edges.log`).
- **(a) Hand edits are overwritten:**
  - A child writer is killed between its renames (content.json replaced, strings.json not).
  - A person then edits both files by hand: speed 222, `dash_notice` "HAND!". A person who sees a half-written
    file might well fix it by hand.
  - Then the user runs `content.get` (side effect `read`, default ceiling, no `--allow authoring`).
  - Its answer carries `recovered`, and **both hand edits are gone** (`hand_speed_kept: false`,
    `hand_notice_kept: false`). Both files are back to the bytes from before the crash.
  - This includes `strings.json`, which the dead writer never replaced: its rename never happened.
- **(b) A dry run writes:** after a crash, a `--dry-run` apply that is then refused (`E_REVISION`) has already
  rewritten `content.json` (`game_file_written_by_dry_run: true`). Recovery runs in `load()`, before any
  command logic.
- **Why:**
  - `recover()` (`commands.mjs`) restores any file whose current hash differs from the journal's
    `before_sha256`, without asking whether the current bytes are the dead writer's (`after_sha256`).
  - `load()` runs `recover()` for every content command (`L.recovered = fs.existsSync(L.journal) ? …`).
  - CONTENT.md §4 says both "A hand edit outside Studio is never overwritten" and "A dry run takes no lock and
    writes nothing".
- **Suggested fix:**
  - Put a file back only if its current hash is the journal's `after_sha256` (the dead writer's bytes) or it
    is missing.
  - Any other file is a hand edit: leave it, and report a conflict in `recovered`.
  - In read commands and dry runs, report "a recovery is pending" without writing. Recover only in authoring
    commands, or in an explicit `content.recover`.
  - Test: kill, hand-edit, `content.get`; the edits are kept.

### N-2 (medium) — `next: null` is valid data that now freezes the game at the exit

- **Reproduction:** `p06_runtime.mjs next_null` (`logs/p06_runtime.log`).
- **Observed:**
  - Level 1's `exit.next` set to `null`, which the schema allows (`"type": ["string", "null"]`), with level 2
    pointed back at level 1. `content.apply` accepts it.
  - In play, at the exit the game logs `SCRIPT ERROR: Invalid call. Nonexistent 'String' constructor.` (in
    `next_scene()`: `String(null)`), then `ERROR: Resource file not found: res://`.
  - The loader never finishes and `changing` stays true, so the world waits forever. `time.advance` answered
    `E_TIMEOUT` ("runner did not answer clock.advance within 590000 ms") after about 10 minutes.
  - Before the M-3 correction the game ignored `next`, so this path is new.
- **Suggested fix:**
  - Either the schema forbids `null` (`"type": "string"`), or the game gives `null` a meaning (for example,
    the run ends) and reads it with a null check.
  - Add a runtime test for `next: null`.
  - Separately: a load that fails should end the hold, or Studio should time it out quickly, rather than
    hang a 10-minute advance.

### N-3 (medium, the H-2 residual) — Validated data that the game cannot build: level numbers and scenes

- **Reproduction:** `p06_runtime.mjs renumber_remove_add scene_mismatch`.
- **Renumbering by remove and add:**
  - The documented way to replace an id ("remove the entity and add a new one") is three changes: remove
    `/levels/0`, add a copy numbered 3 (`level-3`), and point level 2's `next` at it.
  - Studio accepts it.
  - In play: `ERROR: reference: res://data/content.json has no level 1`, then
    `SCRIPT ERROR: Invalid access to property or key 'exit'`, and the player cannot move (a walk right stays
    at x 60).
  - The cause: `main.tscn` carries `level = 1` in the scene file, and the data cannot say so.
- **Scene mismatch:** set level 2's `scene` to `res://main.tscn`. It validates (an existing `.tscn`). Level
  1's exit (`next: level-2`) then plays level **1** again, because the scene file decides the level, not the
  data.
- **Why this matters:** since the M-3 correction the game identifies a level twice: by the data (`id`,
  `scene`) and by the scene file's own `level`. Studio checks only the first.
- **Suggested fix:**
  - Make one of them the source. Either the game reads its level from the data (the scene does not carry a
    number), or the adapter declares that each `levels[].scene` fixes `levels[].level` (a checked mapping).
  - Declare that level 1 must exist (for example the adapter's own check hook, or `x-required-ids`).
  - Add a test that every validated data set builds every level.

### N-4 (low) — Small items

- **Other homes not named:** stale sessions come from the current Studio home's lease. A session in another
  home on the same checkout, which shares the data files and now the lock, is not named.
  - `logs/p07x_other_home.log`: plan from home A gives `[session]`; from home B, `[]`.
  - Either say so in CONTENT.md §5, or read every home's lease that the shared lock folder knows of.
- **Stale after a revert:** after a revert that puts the data back to what the session was built with, the
  session is still listed stale, and its `content_stale` names the revert (`p07`, the `revert` line).
  Conservative, but it says something untrue.
- **Wrong error class for L-6:** the refusal of a cooldown that rounds to 0 comes back as `E_INTERNAL` (the
  migration throws a plain `Error`), not as a refusal (`E_CHECK_FAILED`).
- **Evidence label:** REVIEW_STEP17.md reports "content17 integration 9/9 (`fix17r_run1-2.log`)".
  - run1 was 8/9: T-CNT-RUNTIME failed with "session … is stopped" at `play`.
  - run2 re-ran only that test, after the test had evidently changed (it now takes the restarted session's
    new id).
  - So 9/9 at one commit was not shown by those logs. My single run at `218d63db` is 9/9
    (`logs/int_content17_run1.log`), so the claim now holds.

## Mutations

The original 12 were re-run with their anchors moved to the corrected code, plus 10 of my own on the
corrections. The script is `probes/mut_delta.py` and the results are in `logs/mutations_delta.txt`. Each
mutation changes one line in my worktree, runs the named test(s), and restores the file; a sha256 check
confirms the restore.

22 mutations in total: the original 12 and my 10 on the corrections.

The original 12 (the untested guarantees of L-4): 1 is now caught, 11 still survive.

| # | Mutation | Test run | Result |
|---|---|---|---|
| R01 | `..` traversal guard removed | unit content17 (7 tests) | survived |
| R02 | vertical bounds not checked | unit | survived |
| R03 | every local change called "outside Studio" | T-CNT-REFUSE | **survived**: the L-1 correction has no test (its row says "—") |
| R04 | write lock removed | T-CNT-TWO-HOMES, T-CNT-REFUSE | **caught** (T-CNT-TWO-HOMES) |
| R05 | `intact` always true | T-CNT-REFUSE, T-CNT-TWO-HOMES | survived |
| R06 | read-back not checked | T-CNT-REFUSE, T-CNT-TWO-HOMES | survived (now nearly unreachable: the shared lock and the re-hash) |
| R07 | revert ignores later changes | T-CNT-RUNTIME | survived (95 s) |
| R08 | revert twice | T-CNT-RUNTIME | survived (76 s) |
| R09 | stale sessions of every project | T-CNT-RUNTIME | survived (101 s) |
| R10 | game ignores `coin_toast` | T-CNT-RUNTIME, T-CNT-DATA-FOLLOWED | survived (193 s) |
| R11 | game ignores the exit place | T-CNT-RUNTIME, T-CNT-DATA-FOLLOWED | survived (156 s) |
| R12 | game ignores `speed_px_s` | T-CNT-RUNTIME, T-CNT-DATA-FOLLOWED | survived (173 s) |

The corrections (mine, independent of the designer's 17): 8 caught, 2 survived.

| # | Mutation | Test run | Result |
|---|---|---|---|
| D13 | no recovery when a command loads | T-CNT-CRASH | **caught** |
| D14 | no recovery inside the write lock | T-CNT-CRASH | **survived**. Load-time recovery covers the test. The in-lock recovery matters only when a writer dies between another command's load and its lock. |
| D15 | no re-hash before a rename | T-CNT-TWO-HOMES | **caught** |
| D16 | the lock (and journal) back in the Studio home | T-CNT-TWO-HOMES | **survived**: the re-hash alone keeps two homes to one commit. **D16b**, the same change under T-CNT-CRASH (recovery from another home), is **caught**. |
| D17 | sessions not told (`content_stale`) | T-CNT-RUNTIME | **caught** |
| D18 | number ids not checked for duplicates | unit | **caught** (T-CNT-CORE-IDS) |
| D19 | exit not checked as built | unit | **caught** (T-CNT-CORE-BOUNDS) |
| D20 | game ignores a coin's item | T-CNT-DATA-FOLLOWED | **caught** |
| D21 | game ignores `exit.next` | T-CNT-DATA-FOLLOWED | **caught** |
| D22 | 2→3 adds the old cap 9 | unit | **caught** (T-CNT-CORE-FORMATS) |

Host during the run: load 3.6–4.9, `MemAvailable` ≈ 10 GB (`logs/mutations_delta.run.log`).

- D16b's failing run left a temporary in the data folder. That was the mutated code: its journal sat in the
  test's own home, so the other home could not find it. I removed the temporary, and `git status` was clean
  afterwards.
- Every file was restored and checked by sha256.

The designer's 17 removals (`~/Workspace/gamo-studio-artifacts/step17/mutations_review_fixes.txt`): 17/17
caught, according to that file. I did not re-run them; D13–D22 above overlap with them and were run
independently.

## Other Steps' changes since `e8f8d7d7`, in the content area

- All 173 unit tests pass (`logs/unit_all.log`). Content17 integration passes 9/9.
- `withLock` (`snapshots.mjs`) now records the writer's process start time. Content uses it for its shared
  lock, and both races passed (`p04`).
- Step 16 added an optional `landmark.anchor`. It is declared in the content schema, and its test writes it
  with `content.apply`. No conflict.
- Nothing in my area was broken.

## Clean-up

- Every session and daemon I started was stopped (gateways closed in `finally`; `daemon.stop`).
- The `next_null` session ended when `time.advance` timed out and the probe stopped it.
- After every probe, the worktree's data files were restored and checked (`files_restored: true`). `git status`
  showed only the node_modules symlink, and the shared lock folder was left empty.
- The node_modules symlink and then the worktree were removed. This directory is kept, with `SHA256SUMS`.

SHA-256 of the report file: `aabf377f201b5d4a06677be66712ffd058d78a3024412e71aabca2fd8b5220d4` (archive `~/Workspace/gamo-studio-artifacts/step17/delta/DELTA.md`).
