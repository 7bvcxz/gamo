# GAMO Studio — game data, transactional config and content authoring (normative, Steps 17 and 36)

A game's canonical data is the files the game itself reads. Studio reads, checks and changes them, as
transactions. CLI, MCP and the editor reach the same commands. The commands are in `COMMANDS.md`, the runs
in `~/Workspace/gamo-studio-artifacts/step17/`.

## 1. One source, owned by the game

| What | Where | Who |
|---|---|---|
| Data files | the game folder, declared by the adapter (`studio.json` `content.files`); the reference has `data/content.json` (player balance, items, levels with coins, blocks and exits, the landmark) and `data/strings.json` (UI words) | the game reads them when it builds a scene (`main.gd` `_load_content`) |
| Schema | the adapter folder (`content.schema.json`): JSON Schema per file, each field annotated | the game's own model: Studio is generic only about the annotations below |
| Migrations | the adapter folder (`content.migrations.mjs`): format steps `from → to` | the game's own; Studio runs them |
| Transactions, audit | `<studio home>/content/<project>/tx/*.json`, `audit.ndjson` | Studio |

Gameplay rules are not modelled in Studio: the reference keeps its exit rule, its dash and its collisions in
its own code, and reads only their numbers, places and assets from the data. A game that has no data file
declares the scripts that hold its numbers instead (§4b): they are read, never written.

| Game | Files that can be changed | Its own judge (§4a) | Scripts that can be read (§4b) |
|---|---|---|---|
| the reference | `content.json`, `strings.json` | the schema alone | its scripts |
| Quadrillion Corn | the art manifest | the schema alone | `scripts/` |
| Popcorn & Glory | `economy.json`, `machines.json` | `PopEconomy` (of the economy; the machines by type and the game's tests) | `app/`, `art/`, `core/`, `variants/` |
| Windup | `balance.json`, `variants.json` | `Balance.problems()`, for the balance and each variant over it | `src/` |
| Momonium | its eight tables | `GameData.validate()` | `src/` |
| Motorio | none | — | `scripts/` |
| the Fun Lab, Bubble Wrap Empire, Snowball Relay | none | — | their scripts |

## 2. What each field is

| Annotation | Meaning |
|---|---|
| `x-role: id` | an entity's identity: **immutable**. A change adds a new entity and removes the old one; a replacement that renames is refused. |
| `x-role: format` | the file's format and version: changed only by `content.migrate` |
| `x-role: balance`, `area`, `asset`, `ref`, `text` | editable: numbers, places and rects, files of the game, references to other entities, words |
| `x-unit` | the field's unit (ticks, px, px/s, coins, frames). A change that names another unit is refused, and ticks are whole numbers (game time is counted in ticks: the time contract). |
| `x-ref: "<file>:<pointer with *>"` | a typed reference: the value must be one of the ids found there (a coin's item, an exit's next level) |
| `x-asset: {ext}` | a `res://` file that must exist in the game folder with that extension |
| `x-bounds: [x, y, w, h]` | a point or rect that must stay in the arena |

### 2a. What the data says of itself (Step 36)

Three games keep about 4,000 values in their files, half of them numbers, and their rules in their own loaders. A second description of every field would be stale the
day a table grows, so a schema may leave a file, or a part of it, to the file: **`x-by-data: true`**.

- What the schema does not describe there is what the file has: a number, a text, a flag, a record with these names. A name that the file
  does not have is no field, and a value of another type is refused ("must be number, as the game's file has it"). In a list whose values are of
  several kinds (a colour and its share) each keeps the kind of its own place.
- A number's unit is read from its name where the name says it (`_ms`, `_seconds`, `_ticks`, `_px`, `_deg`).
- A list whose records each have a text `id` of their own has identities in it; one added to the list needs what all of them have.
- **Told and not refused** (`warnings`, by plan, validate and apply):
  - a *fraction* where the file has whole numbers alone: a loader that reads whole numbers cuts it off without a word, one that does not takes it (where
    the adapter knows, `type: integer`, it is refused);
  - fields that a change *removes*: the game may read them, and once they are gone they are no fields; `content.revert` brings them back;
  - a value where the file shows *no example* (an empty list, a `null` that is the only one): what it may be only the game can say.
- What the adapter does say of a field wins, with where it is from (`x-why`, in the refusal). **No range is Studio's own**: each number's range in the three
  schemas is one that the game's loader keeps too (T-CNT-JUDGE asks the loader about every one of them). One bound is not the loader's: Windup's dolls
  stand in the 1280 by 720 rectangle that its data file names.

Runtime state is not data: the player's position, coins carried and saves live in the game and its saves.
Studio never writes a save (§4).

## 3. Commands

| Command | Does |
|---|---|
| `content.schema` | every field with its role, unit, reference and bounds; the files; `reload`; the migrations |
| `content.list` | the entities (objects with an id), by kind |
| `content.get` | a file or a field (JSON pointer), with the **revision** to change it against, its role and unit, and whether each file is canonical and committed (`local_changes`) |
| `content.validate` | the data as it is, or with proposed changes: schema types and ranges, unique ids, references, assets, bounds |
| `content.diff` | field by field: proposed changes, the working files against `HEAD`, or a transaction's before and after |
| `content.plan` | changes planned without writing: the diff, the problems, the files and their new hashes, the new revision, when the game sees it, which running sessions keep the old values |
| `content.apply` | **authoring** (`--allow authoring`; `--dry-run` writes nothing): one transaction |
| `content.revert` | **authoring**: a committed transaction undone as a new transaction, with the exact bytes back |
| `content.migrate` | **authoring**: the adapter's migrations up to the schema's format |
| `content.history` | the audit log |

A change is `{file, path, op: set|add|remove, value, unit}`. `add` appends to an array (`…/-`), and `remove`
removes an element or a key.

## 4. Transactions

- **One revision** over all the data files: a hash of each file's name and bytes. A change names the revision
  it was planned against. Inside a lock, right before writing, the revision is read again: if anything
  changed, it is refused (`E_REVISION`). Each file is hashed again right before its own rename. An edit saved
  in between is kept, and the change refused with `hand_edit` (review M-4). A hand edit outside Studio is
  never overwritten.
- **The lock lives beside the data**, not in a Studio home: in git's common directory
  (`gamo-studio-locks/content-<key>`, keyed by the game folder's real path). Every writer of these files takes
  the same lock: two Studio homes, two worktrees' gateways, the CLI and the daemon (review M-4: two homes
  on one checkout both committed against one revision; T-CNT-TWO-HOMES races them three times).
  `content.get` reports such edits against the committed files (`changed outside Studio`, or `untracked`
  before the data is committed).
- **All files or none.** Each changed file is written to a temporary beside it, then renamed over it. If a
  rename fails, the files already replaced get their previous bytes back. The answer is `E_RUNTIME` with
  `rolled_back: true` and `intact` (every file checked by hash), and no temporary is left (T-CNT-REFUSE
  breaks the second rename of a two-file change).
- **A writer that dies is recovered** (review H-1). Before the first rename, a write-ahead journal beside the
  lock records every file's before-bytes and temporary, made durable with fsync, as are the temporaries.
  A journal found under the lock means its writer died mid-change (the OOM killer, a power loss).
  - The next command that writes (apply, revert, migrate) recovers it first.
  - It puts back only what the dead writer put there: a file that holds its bytes. A file changed since the
    crash is kept and named (`kept_changed_since`).
  - It removes the temporaries, marks the writer's transaction `rolled_back` (recovered) in the writer's
    own home, and audits it there and in its own.
  - A read never recovers: it says `pending_recovery` and changes no file (delta N-1).
  - If the recovery changes the revision the caller read, the write is refused with `E_REVISION`, naming
    what was put back.

  T-CNT-CRASH kills a child writer between its two renames, edits the other file after the crash, and
  recovers from another home.
- **A level and its scene agree** (delta N-3): each `.tscn` declares its own level number, so a level's
  `scene` must be the one that declares that level (`x-scene-sets`). A renumbered level, or a level
  pointed at another level's scene, is refused (`scene_mismatch`). `exit.next` names a level, never null
  (N-2).
- **Ids by identity** (review H-2). An entity's id is immutable however the change is written: a field, the
  entity replaced whole, or an array of entities replaced. A replacement keeps the id at every place that
  exists before and after, while appending or dropping at the end are allowed. Ids are unique: strings
  across the file, numbers (a level's number) within their collection.
- **Links refused**: a data file that is a symbolic link, or that reaches outside the game through one, is
  refused (review L-5).
- **Recorded after the read-back**: a transaction is `committed` only once the data reads back at its new
  revision, and `unverified` otherwise (review L-3). A dry run takes no lock and writes nothing, not even
  in the Studio home.
- **Canonical text.** A file in Studio's own layout (2-space JSON, number arrays on one line, a final newline) stays in it: the reference's are.
- **A file that a person laid out keeps its layout** (Step 36, `core/jsontext.mjs`): only the bytes of the values changed are written, so one number is
  one line of the diff. `10.0` replaced by 12 is written `12.0`, and a record keeps the line ends of the place it is written in. Should the text and the values ever
  disagree, the whole file is written instead and the answer says so (`reformatted`). A file that is not UTF-8 all through is refused.
- **Undo**: `content.revert` writes the exact before-bytes, as a new transaction. They are judged by what the data says of itself once they are back, and by
  the game: a field that the change took away is none of the data as it is now (review C1 of Step 36: such an undo was refused). It is refused if the data
  changed after the reverted one (revert later ones first), and a transaction is reverted at most once.
- **Audit**: every transaction (apply, revert, migrate; committed or rolled back) with its reason,
  revisions, files and changes.
- **Never a save**: only the declared data files can be written, and only inside the game folder. Studio
  never writes saves, preferences or anything else.

## 4a. The game's own judge (Step 36)

An adapter may name the game's own loader (`content.check`: a small script beside the adapter, the game's scripts it needs, and who that is).
`content.validate`, `plan`, `apply`, `revert` and `migrate` ask it about the **proposed** bytes and refuse what it refuses, in its words
(`game: click.pops: must rise strictly, 3 after 3`). It knows what no schema says: that prices rise, that a recipe's building lists it, that
every letter's research exists.

- It runs in a project of its own that holds those scripts and the files and nothing else: no import, no scene, about 0.2 s. It never sees the
  player's folders, and the project is removed.
- It is asked before the lock is taken; under the lock the revision is compared again, so what is written is what it judged.
- A loader that dies on the data has refused it (`the game's own code fails on this data: …`), unless it dies on the data as it is, too.
- **That it could not be asked is no judgement** (`E_RUNTIME`, nothing is written): the engine does not start or is stopped, the script does not end in 15 s, gives no
  answer, two, or one without a list of problems, or needs a script that the game has moved. `adapter.conform` asks it once about the data as it is.
- While a dead writer's journal waits, a dry run cannot ask and says so (`game_check.skipped`, `pending_recovery`).
- It is not asked about what the schema refuses already (`game_check.skipped`).

## 4b. Numbers in code (Step 36)

`content.code` names scripts (or a folder of them) whose constants `content.get` reads, as the engine evaluates them: `gstudio content.get --project motorio
--file defs --path /DAY_SECONDS`. So is what a `static var` begins as (not a private one), and the constants of a class within the script, under its name. A script
comes with the classes it names; a picture, a scene or another script is `null`. They are **read only**: a change to one of these names is refused with where it
stands, because it is a change of the game's code. A whole number beyond 2^53 is given as text, and of the keys `1` and `"1"` the later is named with its type.

To load a script is to run what its constants and static variables are made with: in the small project, with private folders. **Not read**: a number written in the
middle of a function, and what a variable of an instance begins as (Corn's `Audio.gd` `volume`). A static variable that the game sets as it starts is given as it is before
that (Corn's `Iso.px_per_unit`: 0).

## 5. When the game sees a change

The adapter declares it (`content.reload`), and every plan and apply says it (`takes_effect`):

| `reload` | Meaning |
|---|---|
| `restart` (the reference) | the game reads its data when it builds a scene. A running session keeps the values it was built with. The answer names those sessions (`stale_sessions`) and says how each picks the change up (`sessions`): one started with `include_dirty: true` at its `session.restart`, one started from the commit (the default) only once the change is committed (review M-2: the advice was tested as written). The sessions come from the Studio home's session lease, so the CLI names the daemon's too; only live sessions of the project are listed. Each is told: `session.get` shows `content_stale` (review M-1), and a revert of that very change clears it. Sessions of *another* Studio home on the same checkout are not named (their lease is that home's). Never claimed live. |
| `level` | read again at each level load |
| `live` | read every tick |

T-CNT-RUNTIME shows it on the reference. The dash cooldown went from 30 to 10 ticks (two presses 12 ticks
apart: 1 dash, then 2). The landmark's asset became the cyan `beacon_alt.png`, seen in the rendered picture. Block 1 moved to
x 420 (a walk right stops at 412 instead of 292), and the DASH button reads "GO". A session started before
the change still dashes once. The revert gives the exact bytes back, and play is as shipped again.

The exit's price is measured on its own (T-CNT-PRICE): at 4 coins, the route reaches the exit with its three
coins and it stays shut. In the combined change, the moved block alone would also keep the exit shut (review M-6).

The game reads every field the schema types (review M-3). A coin is worth its item's value, and the exit leads
to the scene of the level its `next` names. In T-CNT-DATA-FOLLOWED a gem of 5 makes the route's coins 5, 6,
7, and `next: level-1` sends the exit back to level 1.

After a change the game still runs tick for tick the same in step mode and at 10x and 20x (T-CNT-SPEEDS:
the same state hash at tick 300).

## 6. Migrations

`content.migrate` reads the file's `format_version`, applies the adapter's steps up to the schema's version,
validates, and writes as one transaction (a dry run returns the plan). The reference's formats:

- **1 → 2** converts the cooldown from seconds to ticks (× 60) and renames `coins_needed` to `price_coins`. A
  cooldown that would round to 0 ticks is refused (review L-6).
- **2 → 3** adds the wallet's cap (`wallet_max`, Step 18) at the game's own default (99), so a migrated game
  plays as it did. A cap already present is kept.

Step 18 had added the cap to version 2 itself, which made every shipped version-2 file invalid (review M-5).
Every file that shipped is kept as a fixture (`tests/fixtures/content/`, from git) and migrates to the
current format. Step 18's file becomes the shipped file byte for byte (T-CNT-CORE-FORMATS,
T-CNT-MIGRATE-SCHEMA).

## 7. Not done, stated

- Derived files: the reference needs none. A game that generates files from its data does so itself, or
  through a migration.
- Live reload: the reference reads at scene build only (`restart`).
- Merging two people's concurrent edits: the revision refuses the second; nothing is merged.
- The editor (Step 23) uses these same commands.
- Moving a game's numbers out of its code: each is a change of that game and its owner's to decide (ADOPTION.md §6).
- Content categories the brief lists (upgrades, tools, abilities, talents, robots, audio, FX) are each game's
  own schema; the reference has none of them (review L-8).
- Entities are not reordered by a replacement: a reorder changes the id at a place, and is refused. Remove
  and add instead.
