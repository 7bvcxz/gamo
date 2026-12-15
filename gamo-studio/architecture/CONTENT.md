# GAMO Studio — game data, transactional config and content authoring (normative, Step 17)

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
declares none and has no `content.*` commands (`E_UNSUPPORTED`).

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
  changed, it is refused (`E_REVISION`). A hand edit outside Studio is never overwritten.
  `content.get` reports such edits against the committed files (`changed outside Studio`, or `untracked`
  before the data is committed).
- **All files or none.** Each changed file is written to a temporary beside it, then renamed over it. If a
  rename fails, the files already replaced get their previous bytes back. The answer is `E_RUNTIME` with
  `rolled_back: true` and `intact` (every file checked by hash), and no temporary is left (T-CNT-REFUSE
  breaks the second rename of a two-file change).
- **Canonical text.** Studio writes 2-space JSON with number arrays on one line and a final newline, so the
  game's files stay diff-friendly. The reference files are already canonical.
- **Undo**: `content.revert` writes the exact before-bytes, as a new transaction. It is refused if the data
  changed after the reverted one (revert later ones first), and a transaction is reverted at most once.
- **Audit**: every transaction (apply, revert, migrate; committed or rolled back) with its reason,
  revisions, files and changes.
- **Never a save**: only the declared data files can be written, and only inside the game folder. Studio
  never writes saves, preferences or anything else.

## 5. When the game sees a change

The adapter declares it (`content.reload`), and every plan and apply says it (`takes_effect`):

| `reload` | Meaning |
|---|---|
| `restart` (the reference) | the game reads its data when it builds a scene. A running session keeps the values it was built with, and the answer names those sessions (`stale_sessions`). A new session started with `include_dirty: true`, or one started after the change is committed, uses the new ones. Never claimed live. |
| `level` | read again at each level load |
| `live` | read every tick |

T-CNT-RUNTIME shows it on the reference. The dash cooldown went from 30 to 10 ticks (two presses 12 ticks
apart: 1 dash, then 2), and the exit price from 3 to 4 coins (the route's three coins no longer open the
exit). The landmark's asset became the cyan `beacon_alt.png`, seen in the rendered picture. Block 1 moved to
x 420 (a walk right stops at 412 instead of 292), and the DASH button reads "GO". A session started before
the change still dashes once. The revert gives the exact bytes back, and play is as shipped again.

After a change the game still runs tick for tick the same in step mode and at 10x and 20x (T-CNT-SPEEDS:
the same state hash at tick 300).

## 6. Migrations

`content.migrate` reads the file's `format_version`, applies the adapter's steps up to the schema's version,
validates, and writes as one transaction (a dry run returns the plan). The reference's 1 → 2 converts the
cooldown from seconds to ticks (× 60) and renames `coins_needed` to `price_coins`. A v1 file migrates to the
shipped v2 file byte for byte (T-CNT-MIGRATE-SCHEMA).

## 7. Not done, stated

- Derived files: the reference needs none. A game that generates files from its data does so itself, or
  through a migration.
- Live reload: the reference reads at scene build only (`restart`).
- Merging two people's concurrent edits: the revision refuses the second; nothing is merged.
- The editor (Step 23) uses these same commands.
