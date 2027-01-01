# GAMO Studio — command reference

Generated from the registry (version 0.2.1) by `npm --prefix gamo-studio run docs`. Do not edit by hand: a test fails when this file differs from the registry.

Every command: `gstudio <id> [--key value …] [--json OBJ] [--allow CLASS,…] [--dry-run] [--ndjson] [--stream] [--no-log] [--registry-version V]`; `artifact.get` also takes `--output FILE` (written only when the bytes hash to the descriptor). Help: `gstudio help <id>`. Result: one JSON envelope on stdout; progress (`--stream`) and diagnostics on stderr; exit codes per ADR-0011. Every invocation is logged to `$GAMO_STUDIO_HOME/logs/commands.ndjson` (`--no-log` skips it; privileged `--allow` grants are always recorded in `grants.ndjson`); a log replays with `gstudio batch <log>`.

## adapters

### `adapter.conform` (v1.0.0)

Run adapter conformance (static checks and a live session) and record the verified source tree in the adapter manifest.

side effect **authoring** · timeout 300000 ms · cancellable · idempotent · revisioned · dry run · runs in the daemon

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes |  |
| `--expected-revision` | string | yes | the manifest SHA-256 this change applies to (adapter.conformance shows it) |
| `--include-dirty` | boolean |  |  |

Errors: `E_UNSUPPORTED`, `E_REVISION`, `E_CHECK_FAILED`, `E_SESSION`, `E_RUNTIME`.

```
gstudio adapter.conform --project gamo-studio-reference-sandbox --expected-revision <sha256> --allow authoring
```

### `adapter.conformance` (v1.0.0)

Static adapter conformance of a project: census, seams, names, engine-fixed-step eligibility, verified source.

side effect **read** · timeout 30000 ms · idempotent

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes |  |

Errors: `E_UNSUPPORTED`.

```
gstudio adapter.conformance --project gamo-studio-reference-sandbox
```

## animation

### `animation.capture` (v1.1.0)

Play a clip in the engine, one tick a frame (≥10, a full cycle): each frame measured — feet, height, frame and facing (pixels vs reference renders), grip — against the clip and the engine trace.

side effect **capture** · timeout 600000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--project` | string | yes |  |
| `--clip` | string | yes | a clip name |
| `--at` | array [canvas pixels] |  | where the draw anchor lands (the game's canvas) |
| `--scale` | number [ratio] |  | the draw scale (Corn: 0.5) |
| `--face` | "left" \| "right" |  | the direction to show: the art's own, or its mirror about the draw anchor (a proxy) |
| `--rule` | "anchor" \| "cell" |  | how a mirror is placed: about the draw anchor (correct, default); `cell` flips the cell in place at its unmirrored position — the H-001 defect class, for negative fixtures |
| `--with-tool` | boolean |  |  |
| `--ticks` | integer [ticks] |  | ticks to capture, one rendered frame each (default: one full cycle, at least 10) |
| `--slow-fps` | integer [frames per second] |  | the slow-motion file's rate (one frame a tick; default 6): needs ffmpeg, else the frames and the sheet only |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`, `E_CHECK_FAILED`, `E_SESSION`, `E_RUNTIME`.

### `animation.define` (v1.0.0)

Define a clip over an atlas: kind, the art's facing, frames with durations in game ticks, ground/draw anchors, chest and grip points, a tool, residual limits.

side effect **capture** · timeout 20000 ms · idempotent

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes |  |
| `--clip` | string | yes | a clip name |
| `--kind` | "idle" \| "walk" \| "action" \| "transition" | yes |  |
| `--facing` | "left" \| "right" | yes | which way the art faces: the other direction is drawn as its mirror (a proxy), never assumed |
| `--facing-source` | string | yes | where the facing is known from (the game code that flips it, the art brief): pixels cannot tell which way a body faces |
| `--atlas` | string | yes | a file in the repository (relative to its root) or under the Studio home |
| `--manifest` | string |  | a manifest JSON whose sprites carry rect, anchor, chest (Quadrillion Corn's; a Studio atlas.json) |
| `--frames` | array | yes |  |
| `--loop` | boolean |  | default: true except for a transition and an action |
| `--register` | object |  |  |
| `--next` | string |  | the clip that follows (a transition's target): animation.validate checks the seam |
| `--spec` | object |  |  |
| `--overwrite` | boolean |  |  |
| `--tool` | object |  |  |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`, `E_CHECK_FAILED`.

### `animation.inspect` (v1.0.0)

Measure every frame of a clip from its pixels — content box, height, centroid, feet — beside what the clip declares (anchors, chest, grip, durations).

side effect **read** · timeout 20000 ms · idempotent

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes |  |
| `--clip` | string | yes | a clip name |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`, `E_CHECK_FAILED`.

### `animation.list` (v1.0.0)

List a project's clips: kind, facing, frames, ticks, loop, registration, the clip that follows.

side effect **read** · timeout 10000 ms · idempotent

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes |  |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`, `E_CHECK_FAILED`.

### `animation.observe` (v1.0.0)

Check the game's own animated sprite tick by tick: the frame the engine draws (its trace), its pixels against the clip's frames, its timing against the clip's ticks, where it is drawn.

side effect **capture** · timeout 600000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--project` | string | yes |  |
| `--clip` | string | yes | a clip name |
| `--node` | string | yes | the game's sprite node (its path in the scene, as the capture lists it) |
| `--origin-tick` | integer [ticks] |  | the tick the game's animation counts from (its phase 0); default 0 |
| `--entity` | string |  | the adapter entity whose x, y is the sprite's draw anchor in the world (default: none, the drawn rect is not placed) |
| `--ticks` | integer [frames] |  |  |
| `--natural` | boolean |  | capture the frames the screen shows at the session's speed (ticks apart at 10x/20x) instead of every tick |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`, `E_CHECK_FAILED`, `E_SESSION`, `E_RUNTIME`.

### `animation.play` (v1.0.0)

Play a clip in a rendered session above the game, frame by frame on game ticks (the engine draws it); the other direction as a mirror about the draw anchor; a tool on its grip.

side effect **capture** · timeout 20000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--project` | string | yes |  |
| `--clip` | string | yes | a clip name |
| `--at` | array [canvas pixels] |  | where the draw anchor lands (the game's canvas) |
| `--scale` | number [ratio] |  | the draw scale (Corn: 0.5) |
| `--face` | "left" \| "right" |  | the direction to show: the art's own, or its mirror about the draw anchor (a proxy) |
| `--rule` | "anchor" \| "cell" |  | how a mirror is placed: about the draw anchor (correct, default); `cell` flips the cell in place at its unmirrored position — the H-001 defect class, for negative fixtures |
| `--with-tool` | boolean |  |  |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`, `E_CHECK_FAILED`, `E_SESSION`, `E_RUNTIME`.

### `animation.stop` (v1.0.0)

Take a played clip off the screen (its id from animation.play), or every clip Studio plays in the session.

side effect **capture** · timeout 10000 ms · idempotent · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--id` | integer [clip id] |  | the clip animation.play answered; omitted: all |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`, `E_CHECK_FAILED`, `E_SESSION`, `E_RUNTIME`.

### `animation.validate` (v1.0.0)

Check a clip from its pixels: feet on the ground anchor, body height, motion within the declared bob, flicker, chest and grip landmarks, loop and transition seams.

side effect **read** · timeout 30000 ms · idempotent

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes |  |
| `--clip` | string | yes | a clip name |
| `--spec` | object |  |  |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`, `E_CHECK_FAILED`.

## artifacts

### `artifact.get` (v1.0.0)

Fetch one artifact of a run, verified by SHA-256 (against an expected hash when given), bounded in size.

side effect **read** · timeout 30000 ms · idempotent

| Input | Type | Required | Description |
|---|---|---|---|
| `--run` | string | yes |  |
| `--path` | string | yes |  |
| `--sha256` | string |  |  |
| `--max-bytes` | integer |  |  |

Errors: `E_SESSION`, `E_PATH`, `E_CHECK_FAILED`.

### `artifact.list` (v1.0.0)

Every file under a run's artifacts folder with its size and SHA-256.

side effect **read** · timeout 30000 ms · idempotent

| Input | Type | Required | Description |
|---|---|---|---|
| `--run` | string | yes |  |

Errors: `E_SESSION`.

## assets

### `asset.export` (v2.0.0)

Export a packed atlas with Godot import settings into Studio's folder and import it with Godot in a scratch project as proof; never into a game's folder.

side effect **capture** · timeout 300000 ms · idempotent

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes | the project the assets are for |
| `--name` | string | yes | an asset set name |
| `--version` | integer [versions] |  |  |
| `--mipmaps` | boolean |  |  |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`, `E_CHECK_FAILED`, `E_REVISION`, `E_RUNTIME`.

### `asset.import` (v1.0.0)

Import a PNG into the Studio asset store: the original kept once, content-addressed and read-only, with licence, author, origin, tags and version.

side effect **capture** · timeout 30000 ms · idempotent

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes | the project the assets are for |
| `--name` | string | yes | an asset set name |
| `--path` | string | yes | a PNG in the repository (relative to its root) or in the Studio home |
| `--license` | string | yes | the licence the asset is used under (e.g. CC0, owner-supplied); required, not blank |
| `--author` | string |  |  |
| `--origin` | string |  | where it came from (a URL, a pack, a commission) |
| `--tags` | array |  |  |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`, `E_CHECK_FAILED`, `E_REVISION`.

### `asset.inspect` (v1.0.0)

Measure a PNG from its pixels: size, real alpha or an opaque paper background, and per cell the content box, transparent margins, islands and edge fringe; never writes.

side effect **read** · timeout 30000 ms · idempotent

| Input | Type | Required | Description |
|---|---|---|---|
| `--path` | string | yes | a PNG in the repository (relative to its root) or in the Studio home |
| `--grid` | object |  |  |
| `--rects` | array |  |  |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`, `E_CHECK_FAILED`, `E_REVISION`.

### `asset.list` (v1.0.0)

The asset sets of a project: versions with licence and provenance, and whether each was sliced, validated and packed.

side effect **read** · timeout 10000 ms · idempotent

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes | the project the assets are for |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`, `E_CHECK_FAILED`, `E_REVISION`.

### `asset.pack` (v1.0.0)

Pack the accepted cells into atlas pages, deterministically (padding, extrusion, page limit), with each sprite's page, rect and source hash and rect.

side effect **capture** · timeout 120000 ms · idempotent

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes | the project the assets are for |
| `--name` | string | yes | an asset set name |
| `--version` | integer [versions] |  |  |
| `--padding` | integer [pixels] |  |  |
| `--extrude` | integer [pixels] |  |  |
| `--max-page` | integer [pixels] |  |  |
| `--power-of-two` | boolean |  |  |
| `--include-rejected` | boolean |  | pack rejected cells too (they stay listed as rejected) |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`, `E_CHECK_FAILED`, `E_REVISION`.

### `asset.preview` (v1.0.0)

Draw a packed sprite in a rendered session at the project's draw scale and check the picture: content where and as large as the spec says, transparent margins unchanged.

side effect **capture** · timeout 60000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--project` | string | yes | the project the assets are for |
| `--name` | string | yes | an asset set name |
| `--version` | integer [versions] |  |  |
| `--sprite` | string | yes | an asset set name |
| `--scale` | number [ratio] |  | default: the project's draw scale (assets.json), else 1 |
| `--position` | array |  |  |
| `--mipmaps` | boolean |  |  |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`, `E_CHECK_FAILED`, `E_REVISION`, `E_SESSION`, `E_RUNTIME`.

### `asset.slice` (v1.0.0)

Cut an imported asset into cells (a fixed grid, named rects or a manifest), optionally cutting detached islands away; deterministic PNGs with source rects.

side effect **capture** · timeout 60000 ms · idempotent

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes | the project the assets are for |
| `--name` | string | yes | an asset set name |
| `--version` | integer [versions] |  |  |
| `--grid` | object |  |  |
| `--rects` | array |  |  |
| `--manifest` | string |  | a manifest JSON whose sprites[] carry id (or name) and rect (Corn GridPack and Studio atlas files) |
| `--names` | array |  | names for grid cells, row by row |
| `--drop-islands-below` | number [ratio] |  | cut away detached islands smaller than this share of the body (FX, sparks) |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`, `E_CHECK_FAILED`, `E_REVISION`.

### `asset.validate` (v1.0.0)

Check sliced cells against a cell spec: margins, body size, anchor, islands, fringe, overlap, opaque paper; write the accepted and rejected candidates with reasons.

side effect **capture** · timeout 60000 ms · idempotent

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes | the project the assets are for |
| `--name` | string | yes | an asset set name |
| `--version` | integer [versions] |  |  |
| `--cell` | string |  | a cell kind of the project's assets.json |
| `--spec` | object |  |  |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`, `E_CHECK_FAILED`, `E_REVISION`.

## build

### `build.compare` (v1.0.0)

Compare two builds: the same inputs should give the same outputs; every differing file is named (reproducibility and its limits here).

side effect **read** · timeout 10000 ms · idempotent

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes |  |
| `--a` | string | yes |  |
| `--b` | string | yes |  |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`, `E_CHECK_FAILED`, `E_RUNTIME`, `E_SESSION`, `E_CANCELLED`.

### `build.export` (v1.1.0)

Export a project from a clean session copy of a commit into a build in the Studio home: inputs (dirty or not), hashed outputs, pack and bridges in a sealed manifest.

side effect **capture** · timeout 1800000 ms · cancellable · runs in the daemon

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes |  |
| `--commit` | string |  | default HEAD |
| `--include-dirty` | boolean |  | default false: a clean commit, as a clean clone would build it; true copies uncommitted changes and the build is recorded dirty (never releasable) |
| `--preset` | string |  | default Web |
| `--label` | string |  |  |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`, `E_CHECK_FAILED`, `E_RUNTIME`, `E_SESSION`, `E_CANCELLED`.

```
gstudio build.export --project gamo-studio-reference-sandbox
```

### `build.inspect` (v1.1.0)

What building and releasing a project involves: presets, version, engine, adapter, its QA and fixture bridges with their gates, the deploy target and what is deployed now.

side effect **read** · timeout 20000 ms · idempotent

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes |  |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`, `E_CHECK_FAILED`, `E_RUNTIME`, `E_SESSION`, `E_CANCELLED`.

```
gstudio build.inspect --project gamo-studio-reference-sandbox
```

### `build.matrix` (v1.1.0)

The compatibility matrix of every game and nested project: engine, Web preset and threads, templates, adapter, public or not, how it is deployed and whether it is now.

side effect **read** · timeout 30000 ms · idempotent

No input.

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`, `E_CHECK_FAILED`, `E_RUNTIME`, `E_SESSION`, `E_CANCELLED`.

### `build.verify` (v1.1.0)

Verify a build: outputs, a readable pack with nothing of Studio, gated bridges, and Chromium on desktop and mobile (engine started, drawn, still running, no error); sealed.

side effect **capture** · timeout 600000 ms · cancellable · idempotent · runs in the daemon

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes |  |
| `--build` | string | yes |  |
| `--browser` | boolean |  | default true; false skips Chromium, and such a verification never counts toward a release |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`, `E_CHECK_FAILED`, `E_RUNTIME`, `E_SESSION`, `E_CANCELLED`.

### `release.check-deployed` (v1.1.0)

After deploy-web.sh: is docs/<game>/ the release-verified build? Pack, version, the page, runner, loader and engine it made, other pages scanned for bridges, Chromium; else E_CHECK_FAILED.

side effect **read** · timeout 600000 ms · idempotent

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes |  |
| `--build` | string | yes |  |
| `--browser` | boolean |  | default true: open the deployed game-<hash>.html from docs/ over local HTTP, desktop and mobile |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`, `E_CHECK_FAILED`, `E_RUNTIME`, `E_SESSION`, `E_CANCELLED`.

### `release.plan` (v1.1.0)

What releasing would take: the version policy (patch +0.0.1; minor or major only with the owner's recorded request), the gates, the rollback, the deploy and its check.

side effect **read** · timeout 20000 ms · idempotent

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes |  |
| `--build` | string |  |  |
| `--bump` | "patch" \| "minor" \| "major" |  |  |
| `--owner-request` | string |  | where the owner asked for a minor or major version (an issue or comment URL, a Decision id): recorded with the plan |
| `--owner-asked` | boolean |  | not a record: minor and major need owner_request (where the owner asked) |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`, `E_CHECK_FAILED`, `E_RUNTIME`, `E_SESSION`, `E_CANCELLED`.

### `release.rehearse` (v1.1.0)

A rollback artifact and its restore, rehearsed in an isolated copy: what is deployed saved and hashed, the candidate put in place, restored and proven identical.

side effect **capture** · timeout 600000 ms · cancellable · runs in the daemon

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes |  |
| `--build` | string | yes |  |
| `--current` | string |  | for a project that is not deployed (the reference): the build that stands for what is deployed now |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`, `E_CHECK_FAILED`, `E_RUNTIME`, `E_SESSION`, `E_CANCELLED`.

### `release.verify` (v1.2.0)

Is a build releasable? Sealed verification (with the browser), clean pack, gated bridges, QA gate of the same clean commit and tree, version, rollback; the verdict is journalled.

side effect **capture** · timeout 120000 ms · idempotent · runs in the daemon

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes |  |
| `--build` | string | yes |  |
| `--qa-run` | string |  |  |
| `--bump` | "patch" \| "minor" \| "major" |  |  |
| `--owner-request` | string |  | where the owner asked for a minor or major version (an issue or comment URL, a Decision id): recorded with the plan |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`, `E_CHECK_FAILED`, `E_RUNTIME`, `E_SESSION`, `E_CANCELLED`.

## cli

### `batch.run` (v1.0.0)

Run a list of commands in order with a fail policy and a time budget; a command log replays as a batch.

side effect **control** · timeout 3600000 ms · cancellable · dry run · runs in the daemon

| Input | Type | Required | Description |
|---|---|---|---|
| `--steps` | array | yes |  |
| `--fail-policy` | "stop" \| "continue" |  | stop (default): the first failed step ends the batch; continue: run every step |
| `--keep-sessions` | boolean |  | keep the sessions this batch started even when it fails (default: they are stopped) |
| `--timeout-ms` | integer |  | budget for the whole batch; steps not started in time are skipped |

Errors: `E_CHECK_FAILED`, `E_CANCELLED`.

```
gstudio batch steps.ndjson --fail-policy stop
```

### `docs.commands` (v1.0.0)

The command reference as Markdown, generated from the registry.

side effect **read** · timeout 10000 ms · idempotent

No input.

```
gstudio docs.commands
```

## content

### `content.apply` (v1.1.0)

Change the game's data as one transaction: all files or none, against the revision you read; recorded for undo and in the audit log; says when the game sees it.

side effect **authoring** · timeout 30000 ms · revisioned · dry run

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes |  |
| `--changes` | array | yes |  |
| `--expected-revision` | string | yes | the content revision this change applies to (content.get shows it) |
| `--reason` | string |  |  |

Errors: `E_SCHEMA`, `E_UNSUPPORTED`, `E_CHECK_FAILED`, `E_PATH`, `E_RUNTIME`, `E_REVISION`.

```
gstudio content.apply --project gamo-studio-reference-sandbox --json '{"changes":[{"path":"/player/dash_cooldown_ticks","value":10}]}' --expected-revision <rev> --allow authoring
```

### `content.diff` (v1.0.0)

Field-by-field difference: proposed changes against the data, or the data against the committed files (HEAD), or a transaction's before and after.

side effect **read** · timeout 20000 ms · idempotent

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes |  |
| `--changes` | array |  |  |
| `--against` | "HEAD" |  |  |
| `--transaction` | string |  |  |

Errors: `E_SCHEMA`, `E_UNSUPPORTED`, `E_CHECK_FAILED`, `E_PATH`, `E_RUNTIME`.

### `content.get` (v1.1.0)

Read the game's data (a file, or one field by JSON pointer) with the revision to change it against, its role and unit; or the constants of a script that the adapter names (read only).

side effect **read** · timeout 30000 ms · idempotent

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes |  |
| `--file` | string |  | a data file the game declares (default: content) |
| `--path` | string |  | a JSON pointer into the file, e.g. /player/dash_cooldown_ticks |

Errors: `E_SCHEMA`, `E_UNSUPPORTED`, `E_CHECK_FAILED`, `E_PATH`, `E_RUNTIME`.

```
gstudio content.get --project gamo-studio-reference-sandbox --path /player/dash_cooldown_ticks
```

### `content.history` (v1.0.0)

The audit log of a project's data: every transaction (apply, revert, migrate) with its reason, revisions, files, changes and outcome, newest last.

side effect **read** · timeout 10000 ms · idempotent

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes |  |
| `--limit` | integer [entries] |  |  |

Errors: `E_SCHEMA`, `E_UNSUPPORTED`, `E_CHECK_FAILED`, `E_PATH`, `E_RUNTIME`.

```
gstudio content.history --project gamo-studio-reference-sandbox
```

### `content.list` (v1.0.0)

List the entities of the game's data: every object with an id, its kind (where it sits) and its path.

side effect **read** · timeout 10000 ms · idempotent

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes |  |
| `--kind` | string |  |  |

Errors: `E_SCHEMA`, `E_UNSUPPORTED`, `E_CHECK_FAILED`, `E_PATH`, `E_RUNTIME`.

```
gstudio content.list --project gamo-studio-reference-sandbox
```

### `content.migrate` (v1.1.0)

Bring a data file to its current format with the adapter's own migrations, as one transaction (dry run: the plan).

side effect **authoring** · timeout 30000 ms · revisioned · dry run

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes |  |
| `--file` | string |  | a data file the game declares (default: content) |
| `--expected-revision` | string | yes | the content revision this change applies to (content.get shows it) |
| `--reason` | string |  |  |

Errors: `E_SCHEMA`, `E_UNSUPPORTED`, `E_CHECK_FAILED`, `E_PATH`, `E_RUNTIME`, `E_REVISION`.

### `content.plan` (v1.1.0)

Plan changes without writing: the field diff, the problems, the files and their new hashes, the new revision, how the change reaches a running game.

side effect **read** · timeout 30000 ms · idempotent

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes |  |
| `--changes` | array | yes |  |
| `--expected-revision` | string |  | the content revision this change applies to (content.get shows it) |

Errors: `E_SCHEMA`, `E_UNSUPPORTED`, `E_CHECK_FAILED`, `E_PATH`, `E_RUNTIME`.

### `content.revert` (v1.1.0)

Undo a committed transaction: the files get back their exact bytes, as one new transaction; refused if the data changed since (revert the later ones first).

side effect **authoring** · timeout 30000 ms · revisioned · dry run

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes |  |
| `--transaction` | string | yes |  |
| `--expected-revision` | string | yes | the content revision this change applies to (content.get shows it) |
| `--reason` | string |  |  |

Errors: `E_SCHEMA`, `E_UNSUPPORTED`, `E_CHECK_FAILED`, `E_PATH`, `E_RUNTIME`, `E_REVISION`.

### `content.schema` (v1.1.0)

The game's data files and every field: role, unit, range, reference, asset kind, bounds; the scripts whose numbers can be read; who judges a change; how it reaches a running game.

side effect **read** · timeout 10000 ms · idempotent

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes |  |
| `--file` | string |  | the fields of this data file alone |

Errors: `E_SCHEMA`, `E_UNSUPPORTED`, `E_CHECK_FAILED`, `E_PATH`, `E_RUNTIME`.

```
gstudio content.schema --project gamo-studio-reference-sandbox
```

### `content.validate` (v1.1.0)

Check the game's data, as it is or with proposed changes: types and ranges, unique ids, references, assets, bounds; then by the game's own loader, where the adapter names it.

side effect **read** · timeout 30000 ms · idempotent

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes |  |
| `--changes` | array |  |  |

Errors: `E_SCHEMA`, `E_UNSUPPORTED`, `E_CHECK_FAILED`, `E_PATH`, `E_RUNTIME`.

```
gstudio content.validate --project gamo-studio-reference-sandbox
```

## doctor

### `doctor.run` (v1.0.0)

Compare this machine with the pinned toolchain and check the workspace invariants.

side effect **read** · timeout 120000 ms · idempotent

No input.

Errors: `E_CHECK_FAILED`.

```
gstudio doctor.run
```

## evidence

### `capture.audio.start` (v1.0.0)

Start recording the game's mix (native: the master bus before Studio's silence, wall time); bounded by max_seconds.

side effect **capture** · timeout 10000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--max-seconds` | number [seconds] |  |  |

Errors: `E_SESSION`, `E_UNSUPPORTED`.

### `capture.audio.stop` (v1.0.0)

Stop the recording and keep it as a hashed WAV with its ticks, wall seconds and whether Studio had the game silenced.

side effect **capture** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |

Errors: `E_SESSION`, `E_RUNTIME`.

### `capture.capabilities` (v1.0.0)

What evidence each runtime can give on this machine: pictures, frame sets, video (and with which encoder), audio — and why not where not.

side effect **read** · timeout 20000 ms · idempotent

No input.

```
gstudio capture.capabilities
```

### `capture.contact_sheet` (v1.0.0)

Lay a captured frame set out 1:1 in one lossless PNG grid (no scaling, no drawn labels; the cells are listed with their frames and ticks).

side effect **capture** · timeout 60000 ms

| Input | Type | Required | Description |
|---|---|---|---|
| `--run` | string | yes |  |
| `--dir` | string | yes | a frame set of the run (capture.frames returns it) |
| `--columns` | integer [cells] |  |  |
| `--every` | integer [frames] |  | take every Nth captured frame |

Errors: `E_SESSION`, `E_PATH`, `E_SCHEMA`, `E_CHECK_FAILED`.

### `capture.fault` (v1.1.0)

Test-only (fixture sessions): make the next capture miss or fail to read given frames, answer through its file, or plant nodes past the visuals walk.

side effect **fixture** · timeout 10000 ms · idempotent · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--skip-frames` | array |  |  |
| `--fail-frames` | array |  |  |
| `--answer-file` | boolean |  | the next frame set answers through its file (frames.runner.json), as a set too large for one line does |
| `--plant-nodes` | integer [nodes] |  | plain nodes planted under the scene, to make it larger than the visuals walk |

Errors: `E_SESSION`, `E_UNSUPPORTED`.

### `capture.frames` (v1.2.0)

Capture N consecutive rendered frames inside the engine as hashed PNG artifacts with frame ids, ticks, transforms and a manifest; gaps and failed reads are reported, never filled.

side effect **capture** · timeout 120000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--count` | integer [frames] |  |  |
| `--with-state` | boolean |  | pair each frame with the canonical state hash and the last event of its tick; the events over the set go into the manifest |
| `--scenario` | string |  | a label for what is being captured; written into the manifest |
| `--natural` | boolean |  | keep the session's draw rate (time.set draw_hz): the frames the screen showed, ticks apart at speed; default: every iteration is drawn while capturing (consecutive ticks) |

Errors: `E_SESSION`, `E_RUNTIME`, `E_UNSUPPORTED`.

```
gstudio capture.frames <session> --count 10
```

### `capture.screenshot` (v1.0.0)

Capture the next rendered frame (native window or Web canvas) as a hashed PNG with what it shows: tick, frame, transforms, sizes, DPR, sprites; optional redaction boxes.

side effect **capture** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--scenario` | string |  | a label for what is being captured; written into the manifest |
| `--redact` | array |  | boxes (image pixels) filled with black before the picture is stored; the manifest lists them |

Errors: `E_SESSION`, `E_RUNTIME`, `E_UNSUPPORTED`, `E_SCHEMA`.

```
gstudio capture.screenshot <session>
```

### `capture.ticks` (v1.0.0)

Draw every tick of a range from a stored replay, one rendered frame per tick in step mode — the phases a fast run skipped between its drawn frames.

side effect **control** · timeout 600000 ms · runs in the daemon

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes |  |
| `--name` | string | yes |  |
| `--from-tick` | integer [ticks] | yes |  |
| `--to-tick` | integer [ticks] | yes |  |
| `--viewport` | string |  |  |
| `--include-dirty` | boolean |  |  |
| `--keep-session` | boolean |  |  |

Errors: `E_SESSION`, `E_PATH`, `E_SCHEMA`, `E_RUNTIME`, `E_PERMISSION`.

### `capture.video` (v1.0.0)

Record N consecutive rendered frames and encode them as a bounded video (ffv1/apng lossless, vp9/h264 lossy) with the frame set kept beside it; needs an encoder (capture.capabilities).

side effect **capture** · timeout 300000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--count` | integer [frames] |  |  |
| `--fps` | integer [frames per second] |  | playback rate of the file; the manifest keeps each frame's tick (video time is not game time unless one tick is drawn per frame at the tick rate) |
| `--codec` | "ffv1" \| "apng" \| "vp9" \| "h264" |  |  |
| `--scenario` | string |  | a label for what is being captured; written into the manifest |

Errors: `E_SESSION`, `E_RUNTIME`, `E_UNSUPPORTED`.

## game:bubble-wrap-empire

### `game.bubble-wrap-empire.buy` (v0.1.0)

Buy one level of an upgrade, as its button does.

side effect **input** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--upgrade` | "radius" \| "chain" \| "value" \| "refill" \| "mega" | yes |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.bubble-wrap-empire.new_session` (v0.1.0)

Start the sheet again from nothing, as the confirmed reset does.

side effect **input** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.bubble-wrap-empire.settings` (v0.1.0)

Show or hide the numbers panel, the mirrored layout, the numbers, and turn the sound on or off, by name; with nothing named it only says.

side effect **input** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--panel` | boolean |  |  |
| `--mirror` | boolean |  |  |
| `--numbers` | boolean |  |  |
| `--sound` | boolean |  |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.bubble-wrap-empire.trigger` (v0.1.0)

Pop: a wave from the full bubble nearest a spot of the sheet, as a tap there does.

side effect **input** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--x` | number [bubbles] |  | bubble units, 0 to 6.5 |
| `--y` | number [bubbles] |  | bubble units, 0 to 7.8 |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.bubble-wrap-empire.view` (v0.1.0)

Toggle the numbers panel, the mirrored layout, the numbers or the sound.

side effect **input** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--toggle` | "panel" \| "mirror" \| "numbers" \| "sound" | yes |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

## game:momonium

### `game.momonium.background` (v0.1.0)

The game leaves the screen (it saves and stands), or comes back.

side effect **fixture** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--on` | boolean | yes |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.momonium.close` (v0.1.0)

Close the panel that is open.

side effect **input** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.momonium.demo` (v0.1.0)

Go to a demo island (never saved), or back to one's own.

side effect **fixture** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--on` | boolean |  |  |
| `--kind` | "full" \| "large" |  |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.momonium.do` (v0.1.0)

Send one of the island's 23 commands (tap a building, build, hire, assign, research, buy land …), as the controls do.

side effect **input** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--command` | object | yes |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.momonium.prepare` (v0.1.0)

A prepared situation by the game's own test hooks (dev_*): add_money, add_momo, place_building, level, tier, add_land, add_items, research_done, advance_ms ….

side effect **fixture** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--what` | string | yes |  |
| `--value` | any |  |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.momonium.press` (v0.1.0)

Press a button of the HUD: status, research, mailbox, settings, hire, shop, power ….

side effect **input** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--button` | string | yes |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.momonium.select` (v0.1.0)

Tap a building or a Momo of the island: it is selected, and a building begins its work; or let the selection go.

side effect **input** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--kind` | "building" \| "momo" \| "none" | yes |  |
| `--id` | integer [id] |  |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.momonium.sell_island` (v0.1.0)

Sell the island after its two confirmations: another one begins.

side effect **input** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.momonium.settings` (v0.1.0)

Set what the settings panel holds by name, or press one of its buttons, and say what all of it is; with nothing named it only says.

side effect **input** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--language` | "en" \| "ko" \| "ja" \| "zh_CN" |  |  |
| `--music-volume` | number [of full] |  |  |
| `--ambience-volume` | number [of full] |  |  |
| `--sfx-volume` | number [of full] |  |  |
| `--muted` | boolean |  |  |
| `--mute-unfocused` | boolean |  |  |
| `--ui-scale` | number [ratio] |  |  |
| `--low-power` | boolean |  |  |
| `--camera-buttons` | boolean |  |  |
| `--tips` | boolean |  |  |
| `--effects` | boolean |  |  |
| `--reduce-motion` | boolean |  |  |
| `--perf-overlay` | boolean |  |  |
| `--press` | "replay_tutorial" \| "replay_tips" \| "save_now" \| "reset" |  | a button of the panel; reset only opens its two questions. The demo islands are the command demo |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

## game:momonium-experiments

### `game.momonium-experiments.answer` (v0.1.0)

Answer the card that asks at three minutes.

side effect **input** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--answer` | "yes" \| "no" | yes |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.momonium-experiments.back` (v0.1.0)

Back to the launcher: the run is over.

side effect **input** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.momonium-experiments.background` (v0.1.0)

The page loses its focus, or gets it back: the run stands.

side effect **fixture** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--on` | boolean | yes |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.momonium-experiments.open` (v0.1.0)

Open an experiment, as its tile on the launcher does; `way` is the track's alternative the address can name (?alt=).

side effect **input** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--experiment` | "island" \| "evolution" \| "rock" \| "harvest" \| "tycoon" \| "tree" \| "rock-plus" \| "tycoon-plus" \| "stub" | yes |  |
| `--way` | "" \| "light" \| "hold" \| "grand" |  |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.momonium-experiments.prepare` (v0.1.0)

A prepared situation by the experiment's own test hooks.

side effect **fixture** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--what` | "coins" \| "level" \| "stage" \| "rock" \| "pick" \| "hits" \| "ripen" | yes |  |
| `--value` | number [coins, or the number of a level, a stage, a rock] |  |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.momonium-experiments.press` (v0.1.0)

Press the experiment's one button.

side effect **input** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.momonium-experiments.restart` (v0.1.0)

Start this experiment again from nothing.

side effect **input** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.momonium-experiments.settings` (v0.1.0)

Turn the sound on or off, and say what it is; without a value it only says.

side effect **input** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--sound` | boolean |  |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.momonium-experiments.sound` (v0.1.0)

Sound on or off.

side effect **input** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.momonium-experiments.strike` (v0.1.0)

Tap the rock in the middle (Break & Upgrade).

side effect **input** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

## game:motorio

### `game.motorio.demolish` (v0.1.0)

Press X on the touch pad: take back the machine she faces.

side effect **input** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.motorio.fire` (v0.1.0)

Take a row of the open fire window: fuel, or a craft by its id (shelter, pickaxe, gun, torch, food_bin).

side effect **input** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--row` | string | yes |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.motorio.hold` (v0.1.0)

Hold or release Z on the touch pad: searching, mining and thawing are holds that advance every tick it is down.

side effect **input** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--on` | boolean | yes |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.motorio.interact` (v0.1.0)

Tap Z once on the touch pad: what it does depends on what she faces and holds (search, lift, put down, build, open a window).

side effect **input** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.motorio.load_gun` (v0.1.0)

Load the build gun with a machine from the build list; refused while it is not unlocked.

side effect **input** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--machine` | "miner" \| "belt" \| "generator" \| "splitter" \| "manufacturer" \| "assembler" \| "miner_mk2" | yes |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.motorio.load_save` (v0.1.0)

Write a save file text into a slot of this isolated session and load it with the game loader and its migrations.

side effect **fixture** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--text` | string | yes |  |
| `--slot` | integer [save slot] |  |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.motorio.load_slot` (v0.1.0)

Load a slot of this isolated session through the title list or the settings screen: the run on file is played on.

side effect **input** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--slot` | integer [save slot (0 is the autosave)] | yes |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.motorio.machine` (v0.1.0)

List the rows of the open machine window, or take one by its place: put in, take out, choose a recipe.

side effect **input** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--row` | integer [row (0 is the first; -1 lists)] | yes |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.motorio.meter` (v0.1.0)

Press C: open or close the throughput card of the machine she faces.

side effect **input** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.motorio.new_world` (v0.1.0)

Start a new run in the world of a given seed, with the opening or straight in the snow (the game draws the seed itself in play).

side effect **fixture** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--seed` | integer [world seed] | yes |  |
| `--opening` | boolean |  |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.motorio.rotate` (v0.1.0)

Press R: turn the machine she faces, or the ghost of the one she is about to build.

side effect **input** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.motorio.save_slot` (v0.1.0)

Save the run into a slot of this isolated session through the settings screen, and go back to play.

side effect **input** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--slot` | integer [save slot (0 is the autosave)] | yes |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.motorio.set_day_clock` (v0.1.0)

Set the seconds left of the day, to reach dusk, night and morning without playing the day.

side effect **fixture** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--time-left` | number [game seconds] | yes |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.motorio.settings` (v0.1.0)

Set the size of the UI or of the game view, as the settings sliders do; the game writes its settings file.

side effect **input** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--ui-scale` | number [ratio] |  | the slider's own ends (Defs.UI_SCALE_*); it goes in steps, and the answer says where it is |
| `--game-scale` | number [ratio] |  | the slider's own ends (Defs.GAME_SCALE_*); it goes in steps, and the answer says where it is |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.motorio.situation` (v0.1.0)

Build one of the game debug situations in the present run (its F-keys): unlocks, a starter factory, a crowd, belts, ice, wreckage.

side effect **fixture** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--name` | "unlock_all" \| "starter_factory" \| "crowd" \| "belt_loop" \| "spill" \| "rescue" \| "debris" \| "village" \| "room" | yes |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.motorio.skip_opening` (v0.1.0)

Leave the opening pictures at once, as Escape does; she then wakes in the snow.

side effect **input** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.motorio.title` (v0.1.0)

Take a row of the title menu, as a tap on it does: continue opens the save list, new_game starts a new crash with its opening.

side effect **input** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--choice` | "continue" \| "new_game" \| "settings" | yes |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.motorio.tool` (v0.1.0)

Take a tool in her hand by its number key; refused while she does not have it.

side effect **input** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--tool` | "pickaxe" \| "build_gun" \| "torch" | yes |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.motorio.window` (v0.1.0)

Open or close the build list, the map, the log or the quest list.

side effect **input** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--name` | "build" \| "map" \| "log" \| "quests" | yes |  |
| `--open` | boolean | yes |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

## game:popcorn-glory

### `game.popcorn-glory.act` (v0.1.0)

Send what a tap on the open screen sends: build, sell or pause a machine, pick a flavor, enter a contest.

side effect **input** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--type` | "press" \| "release" \| "shake" \| "recipe" \| "build" \| "buy_line" \| "pause_all" \| "sell_machine" \| "upgrade_machine" \| "pause_machine" \| "pause_floor" \| "select_machine" \| "refill" \| "set_flavor" \| "finish_press" \| "finish_release" \| "news_read" \| "news_focus" \| "contest_enter" \| "contest_cancel" \| "contests_seen" | yes |  |
| `--machine` | string |  |  |
| `--floor` | string |  |  |
| `--slot` | integer [place] |  |  |
| `--flavor` | string |  |  |
| `--id` | string |  |  |
| `--paused` | boolean |  |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.popcorn-glory.back` (v0.1.0)

Back to the chooser.

side effect **input** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.popcorn-glory.buy` (v0.1.0)

Buy what the purchase button offers, or the helper.

side effect **input** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--helper` | boolean |  |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.popcorn-glory.comfort` (v0.1.0)

Step the sound level, or turn calm motion on or off.

side effect **input** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--setting` | "sound" \| "motion" | yes |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.popcorn-glory.kettle` (v0.1.0)

Press the kettle or let it go: the main action of every experiment.

side effect **input** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--down` | boolean |  |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.popcorn-glory.open` (v0.1.0)

Open an experiment, as its tile on the chooser does.

side effect **input** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--experiment` | "factory" \| "stand" \| "click" \| "perfect" \| "explosion" | yes |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.popcorn-glory.prepare` (v0.1.0)

A prepared situation by the app's own test hooks: money, level, news, contest, build, fill_bin.

side effect **fixture** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--what` | "money" \| "level" \| "news" \| "contest" \| "build" \| "fill_bin" | yes |  |
| `--value` | any |  |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.popcorn-glory.restart` (v0.1.0)

Start this experiment again from nothing, as the confirmed restart does (two taps on it within 2.5 s; the command is what they lead to).

side effect **input** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.popcorn-glory.settings` (v0.1.0)

Set the sound level or calm motion by name, and say what both are; with neither it only says.

side effect **input** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--sound` | "loud" \| "soft" \| "calm" \| "off" |  |  |
| `--calm-motion` | boolean |  |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

## game:quadrillion-corn

### `game.quadrillion-corn.buy_upgrade` (v0.2.0)

Buy the next level of an upgrade (Defs.UPGRADES index), as a tap on its Upgrade card does.

side effect **input** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--index` | integer [upgrade index (Defs.UPGRADES)] | yes |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.quadrillion-corn.frontier` (v0.2.0)

One more Frontier crew or fleet level, as a tap on the World tab's card does.

side effect **input** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--kind` | "team" \| "fleet" | yes |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.quadrillion-corn.load_save` (v0.2.0)

Write a save file's text into this isolated session's own user folder, then reload the scene so the game's loader and migrations read it.

side effect **fixture** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--text` | string | yes |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.quadrillion-corn.reset` (v0.2.0)

The game's confirmed reset (Main._reset_game) in this isolated session: its own save files only, never the player's.

side effect **fixture** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.quadrillion-corn.robot` (v0.2.0)

Hire a robot of a role, or buy one of its upgrades, as a tap on a Robots card does.

side effect **input** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--role` | string | yes |  |
| `--upgrade` | string |  |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.quadrillion-corn.settings` (v0.2.0)

The settings panel: the language (en or ko), the sound and the screen shake, as its buttons do; it answers what all three are, and with none named it only says.

side effect **input** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--locale` | "en" \| "ko" |  |  |
| `--sound` | boolean |  |  |
| `--shake` | boolean |  |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.quadrillion-corn.talent` (v0.2.0)

Learn, forget or respec a talent with golden corn, as a tap on the Talents tab does.

side effect **input** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--id` | string | yes |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.quadrillion-corn.tool` (v0.2.0)

A tool card: buy it, equip it, or give its slot back to the hand, as a tap on the card does.

side effect **input** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--id` | string | yes |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

## game:quadrillion-corn-3d

### `game.quadrillion-corn-3d.new_game` (v0.1.0)

Begin again from nothing: the save is put aside (.kept) and a new one begins.

side effect **fixture** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.quadrillion-corn-3d.open_enclosure` (v0.1.0)

The first enclosure is gone, as a farm that has been out of it has it: for a session about something else.

side effect **fixture** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.quadrillion-corn-3d.own_porter` (v0.1.0)

The delivery robot is the player's, without its price: for a session about it. It needs the harvest robot.

side effect **fixture** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.quadrillion-corn-3d.own_robot` (v0.1.0)

The harvest robot is the player's, without its price: for a session about the robot.

side effect **fixture** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.quadrillion-corn-3d.pause` (v0.1.0)

Let the game stand, or go on.

side effect **input** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--on` | boolean | yes |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.quadrillion-corn-3d.qa_tools` (v0.1.0)

QA access: every tool can be held, none is owned or paid by it.

side effect **fixture** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--on` | boolean | yes |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.quadrillion-corn-3d.theme` (v0.1.0)

Another look and sound of the farm, as the player would ask for it: it is put on while the game stands, never while it goes on, and changes no rule, no save and no checkpoint.

side effect **input** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--id` | string | yes |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

## game:snowball-relay

### `game.snowball-relay.buy` (v0.1.0)

Buy one level of an upgrade, as its button does.

side effect **input** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--upgrade` | "mass" \| "power" \| "momentum" \| "attraction" \| "impact" | yes |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.snowball-relay.new_session` (v0.1.0)

Start the road again from nothing, as the confirmed reset does.

side effect **input** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.snowball-relay.push` (v0.1.0)

Push the ball, as a swipe of that strength does (a tap is 0.45, a key 0.7, the longest swipe 1).

side effect **input** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--strength` | number [of a full push] |  |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.snowball-relay.settings` (v0.1.0)

Show or hide the numbers panel, the mirrored layout, the numbers, and turn the sound on or off, by name; with nothing named it only says.

side effect **input** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--panel` | boolean |  |  |
| `--mirror` | boolean |  |  |
| `--numbers` | boolean |  |  |
| `--sound` | boolean |  |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.snowball-relay.view` (v0.1.0)

Toggle the numbers panel, the mirrored layout, the numbers or the sound.

side effect **input** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--toggle` | "panel" \| "mirror" \| "numbers" \| "sound" | yes |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

## game:windup

### `game.windup.comfort` (v0.1.0)

Step the volume, or turn reduced motion on or off.

side effect **input** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--setting` | "volume" \| "motion" | yes |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.windup.energy` (v0.1.0)

Give energy that was not wound, counted as wound by hand.

side effect **fixture** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--add` | number [energy] | yes |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.windup.key` (v0.1.0)

Press the key (one quarter turn, and more while it is held) or let it go, as the mouse on it does.

side effect **input** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--down` | boolean |  |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.windup.poke` (v0.1.0)

Click something that is not the key: a doll or the spirit (it reacts, nothing is earned).

side effect **input** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--what` | string | yes |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.windup.restart` (v0.1.0)

Press the restart button: the first press arms it for three seconds, the second starts a new game.

side effect **input** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.windup.settings` (v0.1.0)

Set the volume or reduced motion by name, and say what both are; with neither it only says.

side effect **input** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--volume` | "full" \| "half" \| "off" |  |  |
| `--reduced-motion` | boolean |  |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `game.windup.variant` (v0.1.0)

A new game in another variant (base, a, b, c), which a player chooses by the address.

side effect **fixture** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--id` | "base" \| "a" \| "b" \| "c" | yes |  |
| `--seed` | integer [seed] |  |  |

Errors: `E_SESSION`, `E_SCHEMA`, `E_UNSUPPORTED`, `E_RUNTIME`.

## games

### `game.doctor` (v1.0.0)

What a game has and what it still lacks: project, export, tests, adapter, SDK, scenarios, gate, addresses and keys, registration.

side effect **read** · timeout 120000 ms · idempotent

| Input | Type | Required | Description |
|---|---|---|---|
| `--game` | string | yes |  |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`, `E_CHECK_FAILED`, `E_REVISION`.

```
gstudio game.doctor --game motorio
```

### `game.init` (v1.0.0)

Make a new game from the template: its folder, its Studio adapter, a scenario, a matrix and a quality gate; nothing is committed, deployed or registered.

side effect **authoring** · timeout 60000 ms · revisioned · dry run

| Input | Type | Required | Description |
|---|---|---|---|
| `--id` | string | yes | the folder, the address and the Studio id: small letters, digits and hyphens |
| `--name` | string | yes | the name a player reads; it also names the folder of the player's saves, so it begins and ends with neither a blank nor a dot (the engine drops them) |
| `--blurb` | string |  | one sentence: what the player does and what happens |
| `--expected-revision` | string | yes | inventory_sha256 of workspace.inventory: the games as they were when this one was thought of |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`, `E_CHECK_FAILED`, `E_REVISION`.

```
gstudio game.init --id paper-boat --name "Paper Boat" --expected-revision <sha256> --allow authoring --dry-run
```

### `game.register` (v1.0.0)

Register an approved game: game.toml (its name and one sentence, which HeyDive shows) and ABOUT.md (what it is there to find out), in its own folder; run it dry first for the revision.

side effect **authoring** · timeout 60000 ms · revisioned · dry run

| Input | Type | Required | Description |
|---|---|---|---|
| `--game` | string | yes | the folder, the address and the Studio id: small letters, digits and hyphens |
| `--name` | string | yes | the name a player reads; it also names the folder of the player's saves, so it begins and ends with neither a blank nor a dot (the engine drops them) |
| `--blurb` | string | yes |  |
| `--question` | string | yes | what this game is there to find out: the first line of its page |
| `--approved` | string | yes | where the owner approved it: the address of an issue or a comment, #<issue>, or Decision #<number>. It is written into the game's page. Studio does not approve games, and does not look whether the place says so |
| `--expected-revision` | string | yes | revision of the dry run; any 64 zeros for the dry run itself |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`, `E_CHECK_FAILED`, `E_REVISION`.

```
gstudio game.register --game paper-boat … --allow authoring --dry-run
```

### `game.remove` (v1.0.0)

Take a throwaway game away again (its folder, its adapter): moved into the Studio home, never deleted; refused for a game that a remote branch has or had, or that was deployed or registered.

side effect **destructive** · timeout 60000 ms · dry run

| Input | Type | Required | Description |
|---|---|---|---|
| `--game` | string | yes | the folder, the address and the Studio id: small letters, digits and hyphens |
| `--confirm` | string | yes | the game's id again |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`, `E_CHECK_FAILED`, `E_REVISION`.

```
gstudio game.remove --game paper-boat --confirm paper-boat --allow destructive --dry-run
```

### `game.scaffold` (v1.0.0)

Begin an adapter for a game that exists already: a manifest that claims nothing yet, a script that only watches, a page of what is still to be answered; the game is not touched.

side effect **authoring** · timeout 60000 ms · revisioned · dry run

| Input | Type | Required | Description |
|---|---|---|---|
| `--game` | string | yes |  |
| `--expected-revision` | string | yes | inventory_sha256 of workspace.inventory |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`, `E_CHECK_FAILED`, `E_REVISION`.

```
gstudio game.scaffold --game gunslinger --expected-revision <sha256> --allow authoring --dry-run
```

## gateway

### `daemon.start` (v1.0.0)

Start the gateway daemon that holds sessions and jobs (Unix socket, owner-only); no-op if running.

side effect **control** · timeout 20000 ms · idempotent

No input.

Errors: `E_RUNTIME`, `E_BUSY`.

```
gstudio daemon.start
```

### `daemon.status` (v1.0.0)

Whether the gateway daemon runs, its pid and socket, and its sessions and jobs.

side effect **read** · timeout 15000 ms · idempotent

No input.

Errors: `E_BUSY`.

```
gstudio daemon.status
```

### `daemon.stop` (v1.0.0)

Stop every session of the gateway daemon and the daemon itself.

side effect **control** · timeout 60000 ms · idempotent

No input.

```
gstudio daemon.stop
```

## input

### `control.seed` (v1.1.0)

Test-only, fixture sessions only: switch a seeded bypass (skip a rule or tick, ignore holds or barriers, set a value) so a must-fail control can fail.

side effect **fixture** · timeout 10000 ms · idempotent · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--rule` | string | yes |  |
| `--on` | boolean |  |  |
| `--tick` | integer [ticks] |  |  |
| `--value` | number [as the rule] |  | time_scale: the Engine.time_scale to plant (test hooks only; T-CLK-TIMESCALE, T-CLK-GUARD) |

Errors: `E_SESSION`, `E_RUNTIME`, `E_UNSUPPORTED`, `E_TICK_PAST`, `E_SCHEMA`, `E_PERMISSION`.

### `env.send` (v1.0.0)

Send an environment input (window focus) at a tick, lasting a number of rendered frames; it drives the game's own hold rule.

side effect **input** · timeout 10000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--kind` | "focus" | yes |  |
| `--value` | boolean | yes |  |
| `--tick` | string (int64) |  |  |
| `--frames` | integer [frames] |  |  |

Errors: `E_SESSION`, `E_RUNTIME`, `E_UNSUPPORTED`, `E_TICK_PAST`, `E_SCHEMA`.

### `input.batch` (v1.2.0)

Schedule many tick-addressed inputs in one round trip (all or none), actions and gestures in the order given: presses, releases, taps and holds.

side effect **input** · timeout 10000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--inputs` | array | yes |  |

Errors: `E_SESSION`, `E_RUNTIME`, `E_UNSUPPORTED`, `E_TICK_PAST`, `E_SCHEMA`.

### `input.gesture` (v1.1.0)

Send a gesture at a tick: a key by name, a mouse click, a touch or a drag at a viewport position — through the game's own input handling (UI buttons included); durations in ticks.

side effect **input** · timeout 10000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--device` | "key" \| "mouse" \| "touch" | yes |  |
| `--key` | string |  | key: a Godot key name (Space, Right, F, Escape) |
| `--x` | number [px] |  |  |
| `--y` | number [px] |  |  |
| `--index` | integer [finger] |  |  |
| `--kind` | "tap" \| "hold" \| "press" \| "release" \| "drag" |  |  |
| `--to` | object |  | drag: where it goes, in a straight line over hold_ticks (12 when none are given), a move event at every tick (Step 30) |
| `--tick` | string (int64) |  |  |
| `--hold-ticks` | integer [ticks] |  |  |
| `--hold-ms` | integer [ms] |  | a wall duration, converted to ticks at the session rate (recorded as ticks) |

Errors: `E_SESSION`, `E_RUNTIME`, `E_UNSUPPORTED`, `E_TICK_PAST`, `E_SCHEMA`.

```
gstudio input.gesture <session> --device key --key Space
```

### `input.send` (v1.0.0)

Send a legal input action (tap, hold for N ticks, press, release) at a tick; it goes through the game's own input map.

side effect **input** · timeout 10000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--action` | string | yes |  |
| `--kind` | "tap" \| "hold" \| "press" \| "release" |  |  |
| `--tick` | string (int64) |  |  |
| `--hold-ticks` | integer [ticks] |  |  |

Errors: `E_SESSION`, `E_RUNTIME`, `E_UNSUPPORTED`, `E_TICK_PAST`, `E_SCHEMA`.

```
gstudio input.send <session> --action move_right --kind hold --hold-ticks 60
```

## jobs

### `job.cancel` (v1.0.0)

Ask a running job to stop; cancellable commands stop and clean up, others run to completion.

side effect **control** · timeout 5000 ms · idempotent · runs in the daemon

| Input | Type | Required | Description |
|---|---|---|---|
| `--job` | string | yes |  |

Errors: `E_SESSION`.

### `job.events` (v1.0.0)

Progress events of a job after a sequence number (poll to follow a job).

side effect **read** · timeout 5000 ms · idempotent · runs in the daemon

| Input | Type | Required | Description |
|---|---|---|---|
| `--job` | string | yes |  |
| `--since` | integer [seq] |  |  |

Errors: `E_SESSION`.

### `job.get` (v1.0.0)

One job: state, command, times, number of progress events.

side effect **read** · timeout 5000 ms · idempotent · runs in the daemon

| Input | Type | Required | Description |
|---|---|---|---|
| `--job` | string | yes |  |

Errors: `E_SESSION`.

### `job.list` (v1.0.0)

Jobs of this gateway with their state and number of progress events.

side effect **read** · timeout 5000 ms · idempotent · runs in the daemon

No input.

Errors: `E_SESSION`.

### `job.submit` (v1.0.0)

Start a command as a background job of the gateway; returns at once with the job id.

side effect **control** · timeout 5000 ms · runs in the daemon

| Input | Type | Required | Description |
|---|---|---|---|
| `--command` | string | yes |  |
| `--input` | object |  |  |

Errors: `E_SESSION`.

```
gstudio job.submit --json '{"command":"session.start","input":{"project":"gamo-studio-reference-sandbox"}}'
```

### `job.wait` (v1.0.0)

Wait up to timeout_ms for a job; returns its final envelope, or its state if still running.

side effect **read** · timeout 600000 ms · runs in the daemon

| Input | Type | Required | Description |
|---|---|---|---|
| `--job` | string | yes |  |
| `--timeout-ms` | integer |  |  |

Errors: `E_SESSION`.

## play

### `balance.compare` (v1.0.0)

Compare two simulations (or two configurations of one) over their common seeds: each measure's mean and change; refused when the seeds differ.

side effect **read** · timeout 10000 ms · idempotent

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes |  |
| `--a` | string | yes |  |
| `--b` | string |  |  |
| `--variant-a` | string |  |  |
| `--variant-b` | string |  |  |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`, `E_SESSION`, `E_RUNTIME`, `E_CANCELLED`.

### `balance.simulate` (v1.0.0)

Run a policy on the base data and on data variants over common seeds; the measures side by side and each configuration's bottleneck.

side effect **control** · timeout 21600000 ms · cancellable · runs in the daemon

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes |  |
| `--policy` | string | yes |  |
| `--seeds` | array | yes |  |
| `--variants` | array |  |  |
| `--max-ticks` | integer [ticks] |  |  |
| `--record` | boolean |  |  |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`, `E_SESSION`, `E_RUNTIME`, `E_CANCELLED`.

### `balance.sweep` (v1.0.0)

Sweep one data value over a list over common seeds: the measures for each value and where the bottleneck moves.

side effect **control** · timeout 21600000 ms · cancellable · runs in the daemon

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes |  |
| `--policy` | string | yes |  |
| `--seeds` | array | yes |  |
| `--file` | string |  | a data file the game declares (content.schema files), default content |
| `--path` | string | yes |  |
| `--values` | array | yes |  |
| `--max-ticks` | integer [ticks] |  |  |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`, `E_SESSION`, `E_RUNTIME`, `E_CANCELLED`.

### `play.inspect` (v1.0.0)

A play as it is now: running (its tick, session, the last decisions and the game state) or finished (its report summary).

side effect **read** · timeout 10000 ms · idempotent · runs in the daemon

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes |  |
| `--run` | string | yes |  |
| `--last` | integer [decisions] |  |  |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`, `E_SESSION`, `E_RUNTIME`, `E_CANCELLED`.

### `play.pause` (v1.0.0)

Pause a running play between decisions (its clock is stepped: no tick runs while it waits).

side effect **control** · timeout 5000 ms · idempotent · runs in the daemon

| Input | Type | Required | Description |
|---|---|---|---|
| `--run` | string | yes |  |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`, `E_SESSION`, `E_RUNTIME`, `E_CANCELLED`.

### `play.policies` (v1.0.0)

A project's play policies (what a bot observes and presses), each with its problems.

side effect **read** · timeout 10000 ms · idempotent

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes |  |
| `--policy` | string |  |  |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`, `E_SESSION`, `E_RUNTIME`, `E_CANCELLED`.

```
gstudio play.policies --project gamo-studio-reference-sandbox
```

### `play.replay` (v1.0.0)

Play a recorded play again from its replay at several speeds (1x, 10x, 20x, max) and say whether each is the same game tick by tick.

side effect **control** · timeout 3600000 ms · cancellable · runs in the daemon

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes |  |
| `--run` | string | yes |  |
| `--speeds` | array |  |  |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`, `E_SESSION`, `E_RUNTIME`, `E_CANCELLED`, `E_CHECK_FAILED`.

### `play.report` (v1.0.0)

A finished play's report (or the list of a project's plays), with its measures, its replay and the gaps it states.

side effect **read** · timeout 10000 ms · idempotent

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes |  |
| `--run` | string |  |  |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`, `E_SESSION`, `E_RUNTIME`, `E_CANCELLED`.

```
gstudio play.report --project gamo-studio-reference-sandbox
```

### `play.resume` (v1.0.0)

Resume a paused play.

side effect **control** · timeout 5000 ms · idempotent · runs in the daemon

| Input | Type | Required | Description |
|---|---|---|---|
| `--run` | string | yes |  |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`, `E_SESSION`, `E_RUNTIME`, `E_CANCELLED`.

### `play.run` (v1.0.0)

Play a game with a policy through legal input only, from a fresh session (or a data variant): a decision every interval at exact ticks, every action in a replay, the run measured.

side effect **control** · timeout 7200000 ms · cancellable · runs in the daemon

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes |  |
| `--policy` | string | yes |  |
| `--seed` | integer [seed] |  |  |
| `--max-ticks` | integer [ticks] |  |  |
| `--runtime` | "native-headless" \| "native-rendered" |  |  |
| `--variant` | object |  |  |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`, `E_SESSION`, `E_RUNTIME`, `E_CANCELLED`.

```
gstudio play.run --project gamo-studio-reference-sandbox --policy collector --seed 1
```

## protocol

### `protocol.echo` (v1.0.0)

Echo int64 counts and a structured value back, with their int64 sum, to test a client's wire handling.

side effect **read** · timeout 5000 ms · idempotent

| Input | Type | Required | Description |
|---|---|---|---|
| `--counts` | array | yes | 64-bit integers as decimal strings |
| `--value` | any |  | any JSON value; numbers must be finite and safe |

Errors: `E_SCHEMA`.

```
gstudio protocol.echo --json '{"counts":["9223372036854775806","1"]}'
```

## qa

### `qa.artifact` (v1.0.0)

One evidence file of a recorded gate run, as its report lists it: hash-checked, confined to the run, inline up to 4 MiB.

side effect **read** · timeout 10000 ms · idempotent

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes |  |
| `--run` | string | yes |  |
| `--path` | string | yes |  |

Errors: `E_SCHEMA`, `E_PATH`, `E_CHECK_FAILED`.

### `qa.baseline.set` (v1.0.0)

Make a gate run's passing checks the project's baseline on this host (status, and performance figures with the host they were measured on).

side effect **capture** · timeout 20000 ms · runs in the daemon

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes |  |
| `--run` | string | yes |  |
| `--checks` | array |  |  |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`, `E_CHECK_FAILED`.

### `qa.compare` (v1.0.0)

Compare a gate run with another run or with the project's baseline: what regressed, what was fixed, and each performance metric against this host's baseline.

side effect **read** · timeout 20000 ms · idempotent

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes |  |
| `--run` | string | yes |  |
| `--against` | string | yes |  |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`, `E_CHECK_FAILED`.

### `qa.defect.create` (v1.0.0)

Record a defect from a failed check of a gate run: the build, run, seed, tick, inputs, replay, frames, expected and actual come from the run.

side effect **capture** · timeout 10000 ms · runs in the daemon

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes |  |
| `--run` | string | yes |  |
| `--check` | string | yes |  |
| `--title` | string | yes |  |
| `--severity` | "blocker" \| "major" \| "minor" \| "trivial" | yes |  |
| `--by` | object | yes |  |
| `--notes` | string |  |  |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`, `E_CHECK_FAILED`.

### `qa.defect.list` (v1.0.0)

A project's defects (one in full with its history, or all with status and severity), optionally only open ones.

side effect **read** · timeout 10000 ms · idempotent

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes |  |
| `--defect` | string |  |  |
| `--open` | boolean |  |  |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`, `E_CHECK_FAILED`.

```
gstudio qa.defect.list --project gamo-studio-reference-sandbox --open
```

### `qa.defect.update` (v1.0.0)

Move a defect on: diagnosed or fixed (with its root cause and fix commit), verified (with a regression check that failed on its build and passes on the fix), reopened or rejected.

side effect **capture** · timeout 10000 ms · runs in the daemon

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes |  |
| `--defect` | string | yes |  |
| `--status` | "diagnosed" \| "fixed" \| "verified" \| "reopened" \| "rejected" | yes |  |
| `--by` | object | yes |  |
| `--root-cause` | string |  |  |
| `--fix-commit` | string |  |  |
| `--regression` | object |  |  |
| `--reason` | string |  |  |
| `--severity` | "blocker" \| "major" \| "minor" \| "trivial" |  |  |

Errors: `E_SCHEMA`, `E_PATH`, `E_PERMISSION`.

### `qa.discover` (v1.0.0)

A game's quality gate as declared: its suites and checks, its requirements and which checks cover each, its quarantine, and every problem found.

side effect **read** · timeout 20000 ms · idempotent

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes |  |
| `--change` | object |  |  |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`, `E_CHECK_FAILED`.

```
gstudio qa.discover --project gamo-studio-reference-sandbox
```

### `qa.quarantine.clear` (v1.0.0)

Take a check out of quarantine: it decides the gate again.

side effect **authoring** · timeout 10000 ms · idempotent · revisioned · dry run · runs in the daemon

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes |  |
| `--check` | string | yes |  |
| `--expected-revision` | string | yes | the quarantine file's revision you read (qa.discover quarantine_revision) |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`, `E_REVISION`.

### `qa.quarantine.set` (v1.0.0)

Quarantine a flaky check by name: it still runs and is reported, but does not decide the gate until its expiry (an owner, a reason, at most 30 days).

side effect **authoring** · timeout 10000 ms · revisioned · dry run · runs in the daemon

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes |  |
| `--check` | string | yes |  |
| `--owner` | string | yes |  |
| `--reason` | string | yes |  |
| `--expires` | string | yes |  |
| `--defect` | string |  |  |
| `--expected-revision` | string | yes | the quarantine file's revision you read (qa.discover quarantine_revision) |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`, `E_REVISION`.

```
gstudio qa.quarantine.set --project gamo-studio-reference-sandbox --json '{"check":"performance/frame-time","owner":"technical-director","reason":"…","expires":"2026-12-30","expected_revision":"…"}' --allow authoring
```

### `qa.report` (v1.0.0)

A recorded gate run's report; with verify, every artifact is hashed again and a missing or changed one is named.

side effect **read** · timeout 30000 ms · idempotent

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes |  |
| `--run` | string |  |  |
| `--verify` | boolean |  |  |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`, `E_CHECK_FAILED`.

```
gstudio qa.report --project gamo-studio-reference-sandbox
```

### `qa.reproduce` (v1.0.0)

Reproduce a recorded check: a scenario failure from its replay package (scenario.reproduce), any other check by running it again; says whether the verdict repeats.

side effect **control** · timeout 7200000 ms · cancellable · runs in the daemon

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes |  |
| `--run` | string | yes |  |
| `--check` | string | yes |  |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`, `E_RUNTIME`, `E_CHECK_FAILED`.

### `qa.run` (v1.0.0)

Run a game's quality gate (all, some suites or checks, or what a change selects): each check passed, failed, blocked, not-run or unsupported, with evidence; no silent retries.

side effect **control** · timeout 21600000 ms · cancellable · runs in the daemon

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes |  |
| `--suites` | array |  |  |
| `--checks` | array |  |  |
| `--change` | object |  |  |
| `--parallel` | integer [checks] |  |  |
| `--rerun-of` | string |  |  |
| `--label` | string |  |  |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`, `E_CHECK_FAILED`, `E_RUNTIME`, `E_TIMEOUT`, `E_NOT_RUN`, `E_CANCELLED`.

```
gstudio qa.run --project gamo-studio-reference-sandbox --suites functional
```

## registry

### `capabilities.get` (v1.0.0)

What this Studio supports, and per discovered game whether it is adopted and what its adapter declares.

side effect **read** · timeout 30000 ms · idempotent

| Input | Type | Required | Description |
|---|---|---|---|
| `--game` | string |  |  |

Errors: `E_UNSUPPORTED`.

```
gstudio capabilities.get
gstudio capabilities.get --game quadrillion-corn
```

### `registry.describe` (v1.0.0)

Full definition of one command: schemas, examples, errors, side effect.

side effect **read** · timeout 5000 ms · idempotent

| Input | Type | Required | Description |
|---|---|---|---|
| `--id` | string | yes |  |

Errors: `E_UNKNOWN_COMMAND`.

```
gstudio registry.describe registry.list
```

### `registry.export` (v1.0.0)

The whole registry as one document: definitions, error and exit codes, side-effect classes, default ceiling, envelope schema, compatibility policy.

side effect **read** · timeout 5000 ms · idempotent

No input.

```
gstudio registry.export
```

### `registry.list` (v1.0.0)

List every command in the registry with its side effect and session need.

side effect **read** · timeout 5000 ms · idempotent

| Input | Type | Required | Description |
|---|---|---|---|
| `--prefix` | string |  |  |
| `--side-effect` | "read" \| "capture" \| "input" \| "control" \| "authoring" \| "fixture" \| "destructive" \| "release" |  |  |
| `--capability` | string |  |  |

```
gstudio registry.list
```

### `studio.version` (v1.0.0)

Studio, registry and protocol versions, and the Node runtime and platform.

side effect **read** · timeout 5000 ms · idempotent

No input.

```
gstudio --version
```

## replay

### `replay.compare` (v1.0.0)

Compare two stored replays of a project (a recording and another recording or a saved play): build, inputs, events and per-tick hashes, and the first divergence.

side effect **read** · timeout 20000 ms · idempotent · runs in the daemon

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes |  |
| `--a` | string | yes |  |
| `--b` | string | yes |  |
| `--tolerance` | object |  | a tolerance profile ({fields: {path: epsilon}}); absent: exact (replay.play uses the adapter's own profile) |

Errors: `E_SESSION`, `E_RUNTIME`, `E_UNSUPPORTED`, `E_SCHEMA`, `E_VERSION`, `E_CHECK_FAILED`, `E_PATH`, `E_TICK_PAST`.

### `replay.list` (v1.0.0)

The replays of a project: type, ticks, inputs, status.

side effect **read** · timeout 10000 ms · idempotent · runs in the daemon

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes |  |

Errors: `E_SESSION`, `E_RUNTIME`, `E_UNSUPPORTED`, `E_SCHEMA`, `E_VERSION`, `E_CHECK_FAILED`, `E_PATH`, `E_TICK_PAST`.

### `replay.play` (v1.1.0)

Play a replay in a new isolated session at a speed (step, 1x, 10x, 20x, max), recording the play, and compare it tick by tick with a recorded replay (itself by default): equal, or the first divergence.

side effect **control** · timeout 600000 ms · cancellable · runs in the daemon

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes |  |
| `--name` | string | yes |  |
| `--against` | string |  |  |
| `--mode` | "step" \| "engine-fixed-step" |  |  |
| `--speed` | string |  |  |
| `--runtime` | "native-headless" \| "native-rendered" |  |  |
| `--viewport` | string |  |  |
| `--include-dirty` | boolean |  |  |
| `--until-tick` | integer [ticks] |  | stop here instead of the replay end (the session stays for seek) |
| `--keep-session` | boolean |  | keep the played session for seek (stopped by default: review L4; kept when until_tick is given) |

Errors: `E_SESSION`, `E_RUNTIME`, `E_UNSUPPORTED`, `E_SCHEMA`, `E_VERSION`, `E_CHECK_FAILED`, `E_PATH`, `E_TICK_PAST`, `E_PERMISSION`, `E_CANCELLED`.

### `replay.record.start` (v1.1.0)

Start recording a replay of a session: from tick 0 (a fresh start) or from a QA checkpoint taken now; every applied input and the per-tick canonical hashes are recorded.

side effect **capture** · timeout 20000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--name` | string | yes |  |
| `--every` | integer [ticks] |  | record the hash every N ticks (1: the first divergence is exact to the tick) |
| `--overwrite` | boolean |  | replace an existing replay of that name (refused otherwise, before anything is written) |

Errors: `E_SESSION`, `E_RUNTIME`, `E_UNSUPPORTED`, `E_SCHEMA`, `E_VERSION`, `E_CHECK_FAILED`, `E_PATH`, `E_TICK_PAST`, `E_REVISION`.

```
gstudio replay.record.start <session> --name level1-route
```

### `replay.record.stop` (v1.0.0)

Stop recording and write the replay (header with build provenance, inputs, per-tick hashes, events) atomically with a checksum; normal or fixture type.

side effect **capture** · timeout 30000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--overwrite` | boolean |  |  |

Errors: `E_SESSION`, `E_RUNTIME`, `E_UNSUPPORTED`, `E_SCHEMA`, `E_VERSION`, `E_CHECK_FAILED`, `E_PATH`, `E_TICK_PAST`, `E_REVISION`.

### `replay.seek` (v1.1.0)

Move a playing replay session to a tick: forward by running it; back by restoring the replay start (a fresh copy for tick 0) and replaying to the tick, never by running physics backwards.

side effect **control** · timeout 600000 ms · cancellable · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--tick` | integer [ticks] | yes |  |

Errors: `E_SESSION`, `E_RUNTIME`, `E_UNSUPPORTED`, `E_SCHEMA`, `E_VERSION`, `E_CHECK_FAILED`, `E_PATH`, `E_TICK_PAST`.

## runs

### `run.clean` (v1.0.0)

Delete runs by age, by count kept, or oldest-first down to a size budget.

side effect **destructive** · timeout 120000 ms · idempotent · dry run

| Input | Type | Required | Description |
|---|---|---|---|
| `--older-than-days` | number |  |  |
| `--keep-last` | integer [runs] |  |  |
| `--max-mb` | number |  |  |
| `--dry-run` | boolean |  |  |

```
gstudio run.clean --keep-last 20 --dry-run --allow destructive
```

### `run.create` (v1.0.0)

Create an isolated run directory with private data homes and a manifest.

side effect **control** · timeout 10000 ms

| Input | Type | Required | Description |
|---|---|---|---|
| `--kind` | string |  |  |

### `run.list` (v1.0.0)

List runs in the Studio home with their size and creation time.

side effect **read** · timeout 30000 ms · idempotent

No input.

## scenarios

### `scenario.inspect` (v1.0.0)

A scenario in full, with what its runs will be labelled (provenance) and its inputs and checks counted.

side effect **read** · timeout 10000 ms · idempotent

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes |  |
| `--id` | string | yes |  |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`.

### `scenario.list` (v1.0.0)

The scenarios of a project (its adapter's library, then the Studio home's): id, title, kind, tags, whether each is valid.

side effect **read** · timeout 10000 ms · idempotent

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes |  |
| `--tag` | string |  |  |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`.

```
gstudio scenario.list --project gamo-studio-reference-sandbox
```

### `scenario.load` (v1.0.0)

Put a scenario's start into a session — fixtures applied, preconditions checked, inputs scheduled — without running it: a session to step, inspect or play by hand.

side effect **control** · timeout 300000 ms · runs in the daemon

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes |  |
| `--id` | string | yes |  |
| `--include-dirty` | boolean |  |  |
| `--runtime` | "native-headless" \| "native-rendered" |  |  |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`, `E_SESSION`, `E_CHECK_FAILED`, `E_PERMISSION`, `E_RUNTIME`.

### `scenario.report` (v1.1.0)

Read the reports of a project's scenario runs: one by its run id, a scenario's newest first, or the newest of each scenario.

side effect **read** · timeout 10000 ms · idempotent

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes |  |
| `--run` | string |  |  |
| `--scenario` | string |  |  |
| `--limit` | integer [reports] |  |  |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`.

### `scenario.reproduce` (v1.0.0)

Play a failed run's package back (its replay from its start) and check the scenario again on the played session: the failure reproduced, or what differs now.

side effect **control** · timeout 900000 ms · runs in the daemon

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes |  |
| `--run` | string | yes |  |
| `--include-dirty` | boolean |  |  |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`, `E_SESSION`, `E_CHECK_FAILED`, `E_PERMISSION`, `E_RUNTIME`.

### `scenario.run` (v1.1.0)

Run a scenario (repeat it to show it repeats): its end, every check, what the run was (natural to fixture-assisted) and whether it counts as earned; a failure leaves a replay package.

side effect **control** · timeout 3900000 ms · cancellable · runs in the daemon

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes |  |
| `--id` | string | yes |  |
| `--repeat` | integer [runs] |  |  |
| `--include-dirty` | boolean |  |  |
| `--runtime` | "native-headless" \| "native-rendered" |  |  |
| `--mode` | "step" \| "engine-fixed-step" |  |  |
| `--speed` | string |  |  |
| `--keep-session` | boolean |  |  |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`, `E_SESSION`, `E_CHECK_FAILED`, `E_PERMISSION`, `E_RUNTIME`, `E_TICK_PAST`, `E_CANCELLED`.

```
gstudio scenario.run --project gamo-studio-reference-sandbox --id completion
gstudio scenario.run --project gamo-studio-reference-sandbox --id full-inventory --allow fixture
```

### `scenario.validate` (v1.0.0)

Check a scenario (of the library, or one given whole) against the scenario format and its meaning: inputs inside its end, something checked.

side effect **read** · timeout 10000 ms · idempotent

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes |  |
| `--id` | string |  |  |
| `--scenario` | object |  |  |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`.

## sessions

### `capture.frame` (v1.3.0)

Capture the next drawn frame inside the engine into the session run as a hashed PNG artifact.

side effect **capture** · timeout 20000 ms · runs in the daemon

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--observer` | boolean |  | a look by someone who is not the session's owner (Step 23): the frame is never the owner's evidence of its tick — first_capture_of_tick is false and the session's record of captured ticks is unchanged; it is kept under artifacts/observer/ |

Errors: `E_SESSION`, `E_UNSUPPORTED`, `E_RUNTIME`.

### `session.get` (v1.0.0)

One session: state, run, revision, process id, exit status if it ended.

side effect **read** · timeout 5000 ms · idempotent · runs in the daemon

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |

Errors: `E_SESSION`, `E_RUNTIME`.

### `session.list` (v1.0.0)

Every session this gateway owns, with state, run, revision and process id.

side effect **read** · timeout 5000 ms · idempotent · runs in the daemon

No input.

Errors: `E_SESSION`, `E_RUNTIME`.

### `session.ping` (v1.0.0)

Round trips to the runner: latency percentiles in milliseconds.

side effect **read** · timeout 60000 ms · idempotent · runs in the daemon

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--count` | integer [pings] |  |  |

Errors: `E_SESSION`, `E_RUNTIME`.

### `session.probe` (v1.0.0)

Runtime facts from inside the game process: frames, scene, display server, renderer, user folder.

side effect **read** · timeout 10000 ms · idempotent · runs in the daemon

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |

Errors: `E_SESSION`, `E_RUNTIME`.

### `session.restart` (v1.0.0)

Stop a session (also a crashed one) and start a new one of the same project and runtime from a fresh session copy.

side effect **control** · timeout 300000 ms · cancellable · runs in the daemon

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |

Errors: `E_SESSION`, `E_RUNTIME`, `E_CANCELLED`, `E_UNSUPPORTED`, `E_PERMISSION`, `E_VERSION`, `E_CHECK_FAILED`.

### `session.start` (v1.0.0)

Start a runtime session of a project from a session copy of a commit, with private homes and the SDK runner.

side effect **control** · timeout 300000 ms · cancellable · runs in the daemon

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes | project id from workspace.inventory |
| `--runtime` | "native-headless" \| "native-rendered" \| "web" |  | web = a Web QA build in Studio's pinned Chromium (Step 07b) |
| `--commit` | string |  |  |
| `--include-dirty` | boolean |  |  |
| `--viewport` | string |  |  |
| `--device` | "desktop" \| "touch" |  | the device the session is: touch gives the game a touchscreen (Web: a phone emulated by Chromium; native: the engine reports one, but it is no phone). Default desktop |
| `--device-scale` | number [device pixels per page pixel] |  | Web touch sessions only: the phone's pixel ratio (default 1; a phone has 2 to 3, and drawing costs as much more) |
| `--fixture-env` | object |  | game knobs that make this a fixture session (needs --allow fixture) |
| `--fixed-fps` | boolean |  | realtime only: launch with --fixed-fps (the "realtime-fixed" reference driver of T-LOOP-EQUIV v2) |
| `--mode` | "realtime" \| "engine-fixed-step" \| "step" |  | clock mode (CLOCK_CONTRACT §1): realtime = the game's own driver; engine-fixed-step and step need an adapter and launch with --fixed-fps |
| `--content-variant` | array |  | a data variant (Step 22): JSON-pointer changes applied to the session copy before it is hashed and imported; the session, its identity and its replays are the variant's, never the shipped game's. Checked by content.validate first (the game's schema, its declared files) |

Errors: `E_SESSION`, `E_UNSUPPORTED`, `E_RUNTIME`, `E_PERMISSION`, `E_CANCELLED`, `E_VERSION`.

```
gstudio session.start --project gamo-studio-reference-sandbox
gstudio session.start --project gamo-studio-reference-sandbox --runtime native-rendered --mode step
```

### `session.stop` (v1.0.0)

Stop a session (runner quits; the process group is killed if it does not) and check every real user folder.

side effect **control** · timeout 30000 ms · idempotent · runs in the daemon

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |

Errors: `E_SESSION`, `E_RUNTIME`, `E_CHECK_FAILED`.

## snapshot

### `snapshot.diff` (v1.0.0)

What differs between two checkpoints of a project: the game state leaves, the queued inputs and held actions, the header (tick, hash, build).

side effect **read** · timeout 10000 ms · idempotent · runs in the daemon

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes | project id |
| `--a` | string | yes | checkpoint name (lowercase, digits, . _ -) |
| `--b` | string | yes | checkpoint name (lowercase, digits, . _ -) |
| `--namespace` | string |  | namespace: qa (checkpoints) or fixture (Step 18) |
| `--limit` | integer [changes] |  |  |

Errors: `E_SESSION`, `E_RUNTIME`, `E_UNSUPPORTED`, `E_SCHEMA`, `E_VERSION`, `E_CHECK_FAILED`, `E_PATH`.

### `snapshot.list` (v1.0.0)

The QA checkpoints of a project: name, tick, state hash, status (ok, recovered from its backup, unusable with the reason).

side effect **read** · timeout 10000 ms · idempotent · runs in the daemon

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes | project id |
| `--namespace` | string |  | namespace: qa (checkpoints) or fixture (Step 18) |

Errors: `E_SESSION`, `E_RUNTIME`, `E_UNSUPPORTED`, `E_SCHEMA`, `E_VERSION`, `E_CHECK_FAILED`, `E_PATH`.

### `snapshot.load` (v1.2.0)

Apply a checkpoint to this (paused) session in place, or nothing: on a failure or a state that is not the checkpoint's, the state before is restored.

side effect **control** · timeout 60000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--name` | string | yes | checkpoint name (lowercase, digits, . _ -) |
| `--namespace` | string |  | namespace: qa (checkpoints) or fixture (Step 18) |
| `--allow-build-mismatch` | boolean |  | apply a checkpoint of another build (marked exact: false; no hash check) |

Errors: `E_SESSION`, `E_RUNTIME`, `E_UNSUPPORTED`, `E_SCHEMA`, `E_VERSION`, `E_CHECK_FAILED`, `E_PATH`, `E_PERMISSION`.

```
gstudio snapshot.load <session> --name before-boss
```

### `snapshot.prove` (v1.0.0)

Put a checkpoint back once in a session of its own, which is then stopped: whether it can be, and if not, what is not back.

side effect **control** · timeout 300000 ms · cancellable · idempotent · runs in the daemon

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes | project id |
| `--name` | string | yes | checkpoint name (lowercase, digits, . _ -) |
| `--namespace` | string |  | namespace: qa (checkpoints) or fixture (Step 18) |
| `--include-dirty` | boolean |  |  |

Errors: `E_SESSION`, `E_RUNTIME`, `E_UNSUPPORTED`, `E_SCHEMA`, `E_VERSION`, `E_CHECK_FAILED`, `E_PATH`, `E_PERMISSION`, `E_CANCELLED`.

### `snapshot.restore` (v1.2.0)

Start a new isolated session of the checkpoint's project and continue from the checkpoint (its own run, data home and clock, paused at the checkpoint tick).

side effect **control** · timeout 300000 ms · cancellable · runs in the daemon

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes | project id |
| `--name` | string | yes | checkpoint name (lowercase, digits, . _ -) |
| `--namespace` | string |  | namespace: qa (checkpoints) or fixture (Step 18) |
| `--runtime` | "native-headless" \| "native-rendered" |  |  |
| `--mode` | "step" \| "engine-fixed-step" |  |  |
| `--include-dirty` | boolean |  |  |
| `--viewport` | string |  |  |
| `--allow-build-mismatch` | boolean |  |  |
| `--fixture-env` | object |  | restore into a fixture session (with --allow fixture): what a scenario with fixtures and a checkpoint start needs |

Errors: `E_SESSION`, `E_RUNTIME`, `E_UNSUPPORTED`, `E_SCHEMA`, `E_VERSION`, `E_CHECK_FAILED`, `E_PATH`, `E_PERMISSION`, `E_CANCELLED`.

### `snapshot.save` (v1.0.0)

Take a QA checkpoint of a session at the next tick boundary (game state, RNG, entities, queued inputs, held actions, build) and write it atomically with a checksum.

side effect **capture** · timeout 20000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--name` | string | yes | checkpoint name (lowercase, digits, . _ -) |
| `--namespace` | string |  | namespace: qa (checkpoints) or fixture (Step 18) |
| `--overwrite` | boolean |  | replace an existing checkpoint of that name (the old one is kept as its backup) |

Errors: `E_SESSION`, `E_RUNTIME`, `E_UNSUPPORTED`, `E_SCHEMA`, `E_VERSION`, `E_CHECK_FAILED`, `E_PATH`, `E_REVISION`.

```
gstudio snapshot.save <session> --name before-boss
```

## state

### `entity.inspect` (v1.1.0)

One entity's state by its stable id; found: false when it does not exist (a collected coin, a bullet gone) — never an empty object taken for zero.

side effect **read** · timeout 10000 ms · idempotent · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--id` | string | yes |  |
| `--generation` | integer [attaches] |  | the generation the id was listed in: another one answers found: false, scene_changed: true (a level change reuses names) |

Errors: `E_SESSION`, `E_RUNTIME`, `E_UNSUPPORTED`.

### `entity.list` (v1.1.0)

One page of the game's entities with stable ids (kind, offset, limit ≤ 1000) and the total; the adapter builds the page, nothing walks every entity.

side effect **read** · timeout 10000 ms · idempotent · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--kind` | string |  |  |
| `--offset` | integer [items] |  |  |
| `--limit` | integer [items] |  |  |
| `--after-id` | string |  | a cursor: the page after this id in id order (stable over a live set; an offset skips entities that left) |

Errors: `E_SESSION`, `E_RUNTIME`, `E_UNSUPPORTED`.

### `events.since` (v1.2.0)

Game events after a sequence number, each stamped with the game tick it happened at; paged (limit, next_seq), filtered by kind, with the bounded buffer's window and lost events stated.

side effect **read** · timeout 10000 ms · idempotent · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--seq` | integer [seq] |  |  |
| `--limit` | integer [items] |  |  |
| `--kinds` | array |  | only these event kinds |

Errors: `E_SESSION`, `E_RUNTIME`, `E_UNSUPPORTED`.

### `events.subscribe` (v1.2.0)

Wait for game events after a cursor (a long poll answered by the runtime when an event arrives or at wait_ms); the cursor belongs to its session.

side effect **read** · timeout 30000 ms · idempotent · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--cursor` | string |  | from the previous answer (session:seq, @timeline after a checkpoint was applied); omitted: from now |
| `--kinds` | array |  | only these event kinds |
| `--limit` | integer [items] |  |  |
| `--wait-ms` | integer [ms] |  |  |

Errors: `E_SESSION`, `E_RUNTIME`, `E_UNSUPPORTED`, `E_SCHEMA`.

### `events.tail` (v1.1.0)

The most recent game events (at most limit), optionally of some kinds.

side effect **read** · timeout 10000 ms · idempotent · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--limit` | integer [items] |  |  |
| `--kinds` | array |  | only these event kinds |

Errors: `E_SESSION`, `E_RUNTIME`, `E_UNSUPPORTED`.

### `runtime.inspect` (v1.0.0)

The runtime counters (requests, reads, deferred reads, bytes, events, subscriptions, trace, observation work, memory) and the session view: wall and diagnostic data, never game state.

side effect **read** · timeout 5000 ms · idempotent · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |

Errors: `E_SESSION`, `E_RUNTIME`, `E_UNSUPPORTED`.

### `state.diff` (v1.0.0)

What changed between a kept state read (state.keep) and another kept read or the state now: changed leaves with before and after.

side effect **read** · timeout 10000 ms · idempotent · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--from` | string | yes | the kept artifact path (artifacts/state/…) |
| `--to` | string |  | another kept artifact; default: read the same selector now |
| `--limit` | integer [items] |  |  |

Errors: `E_SESSION`, `E_RUNTIME`, `E_UNSUPPORTED`, `E_PATH`, `E_SCHEMA`, `E_CHECK_FAILED`.

### `state.get` (v1.2.0)

Read the game state through the adapter's typed projection: all (canonical), a declared path, or several paths of one tick; undeclared paths are refused, absent ones say present: false.

side effect **read** · timeout 10000 ms · idempotent · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--select` | string |  | all, or a dotted path declared by the adapter projection (at most 8 levels) |
| `--selects` | array |  | several paths answered from one tick (canonical and presentation together) |
| `--detail` | "full" \| "summary" |  | summary: nested objects and arrays reduced to their size |
| `--max-bytes` | integer [bytes] |  | the runner returns at most this many bytes of state: over it, the one-level summary cut to the keys that fit (truncated, keys_total, keys_returned) |

Errors: `E_SESSION`, `E_RUNTIME`, `E_UNSUPPORTED`.

```
gstudio state.get <session> --select player
```

### `state.hash` (v1.0.0)

Canonical SHA-256 of the game state projection at the current tick, with the game's own clock.

side effect **read** · timeout 10000 ms · idempotent · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |

Errors: `E_SESSION`, `E_RUNTIME`, `E_UNSUPPORTED`.

### `state.keep` (v1.0.0)

Read the state (all or a declared path, in full) and keep it as a write-once state artifact of the run with its checksum, for state.diff.

side effect **capture** · timeout 10000 ms · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--select` | string |  | all, or a dotted path declared by the adapter projection (at most 8 levels) |

Errors: `E_SESSION`, `E_RUNTIME`, `E_UNSUPPORTED`, `E_SCHEMA`.

```
gstudio state.keep <session> --select player
```

### `state.schema` (v1.0.0)

The adapter's typed, versioned projection: every readable path with its type, unit and class (canonical, presentation, wall, diagnostic), the entity kinds and the event kinds.

side effect **read** · timeout 5000 ms · idempotent · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |

Errors: `E_SESSION`, `E_RUNTIME`, `E_UNSUPPORTED`.

### `trace.get` (v1.1.0)

A page of the observations recorded since trace.start (a ring of 20,000 rows): rows after `since`, next, truncated, and the rows the ring dropped.

side effect **read** · timeout 30000 ms · idempotent · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--since` | integer [rows] |  | the row seq to continue after (next of the previous page) |
| `--limit` | integer [rows] |  |  |

Errors: `E_SESSION`, `E_RUNTIME`, `E_UNSUPPORTED`.

### `trace.start` (v1.0.0)

Record an observation (tick, game clock, state hash, hold and mismatch counters) after every Nth tick, in the runtime.

side effect **control** · timeout 10000 ms · idempotent · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--every` | integer [ticks] |  |  |

Errors: `E_SESSION`, `E_RUNTIME`, `E_UNSUPPORTED`.

## team

### `team.build.update` (v1.0.0)

Put a new commit under review in a run (after a fix): every independent role must review the new commit again before the gate can pass.

side effect **control** · timeout 10000 ms · runs in the daemon

| Input | Type | Required | Description |
|---|---|---|---|
| `--run` | string | yes |  |
| `--commit` | string | yes |  |
| `--by` | object | yes |  |
| `--notes` | string |  |  |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`, `E_CHECK_FAILED`, `E_REVISION`.

### `team.defect.update` (v1.0.0)

Move a defect: the author marks it fixed (with the commit); only an independent reviewer verifies the fix, re-tested on the commit under review.

side effect **control** · timeout 10000 ms · runs in the daemon

| Input | Type | Required | Description |
|---|---|---|---|
| `--run` | string | yes |  |
| `--defect` | string | yes |  |
| `--status` | "fixed" \| "verified" \| "rejected" \| "reopened" | yes |  |
| `--by` | object | yes |  |
| `--commit` | string |  |  |
| `--evidence` | string | yes |  |
| `--assignment` | string |  | verified: the assignment of a packet for the commit under review |
| `--decision` | string |  | rejected by escalation: the decision (team.escalate) |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`, `E_CHECK_FAILED`, `E_REVISION`, `E_PERMISSION`.

### `team.escalate` (v1.0.0)

Record an escalation decision on a run (the role's escalates_to, never the author): grant a role one more attempt, reject or uphold a disputed defect.

side effect **control** · timeout 10000 ms · runs in the daemon

| Input | Type | Required | Description |
|---|---|---|---|
| `--run` | string | yes |  |
| `--role` | string | yes |  |
| `--by` | object | yes |  |
| `--as-role` | string | yes |  |
| `--decision` | "extra_attempt" \| "reject_defect" \| "uphold_defect" | yes |  |
| `--defect` | string |  |  |
| `--reason` | string | yes |  |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`, `E_CHECK_FAILED`, `E_REVISION`, `E_PERMISSION`.

### `team.gate` (v1.0.0)

A run's gate and its full record: pass only when every selected independent role reviewed the commit under review and no blocking defect is open; unmet when a review is missing, never passed.

side effect **read** · timeout 10000 ms · idempotent

| Input | Type | Required | Description |
|---|---|---|---|
| `--run` | string | yes |  |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`, `E_CHECK_FAILED`, `E_REVISION`.

```
gstudio team.gate --run <run>
```

### `team.packet` (v1.0.0)

A role's handoff packet for a run: only what the role sees (an independent role never gets the author's notes), with an assignment token its review must quote.

side effect **control** · timeout 10000 ms · runs in the daemon

| Input | Type | Required | Description |
|---|---|---|---|
| `--run` | string | yes |  |
| `--role` | string | yes |  |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`, `E_CHECK_FAILED`, `E_REVISION`.

### `team.review.record` (v1.0.0)

Record a role's review of a run: refused for an independent role reviewed by the author, without its assignment, over budget, or with a defect that has no reproduction.

side effect **control** · timeout 10000 ms · runs in the daemon

| Input | Type | Required | Description |
|---|---|---|---|
| `--run` | string | yes |  |
| `--role` | string | yes |  |
| `--assignment` | string |  |  |
| `--reviewer` | object | yes |  |
| `--commit` | string | yes |  |
| `--verdict` | "pass" \| "fail" \| "blocked" | yes |  |
| `--findings` | array |  |  |
| `--commands-run` | array | yes |  |
| `--notes` | string |  |  |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`, `E_CHECK_FAILED`, `E_REVISION`, `E_PERMISSION`.

### `team.roles` (v1.0.0)

The role contracts of the AI development team (agents/roles): one in full, or all with their kind, independence and problems.

side effect **read** · timeout 10000 ms · idempotent

| Input | Type | Required | Description |
|---|---|---|---|
| `--role` | string |  |  |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`, `E_CHECK_FAILED`, `E_REVISION`.

```
gstudio team.roles
```

### `team.run.start` (v1.0.0)

Open a team run for a change: the task, the commit under review, the author, and the roles it needs (selected by paths, kinds and risk).

side effect **control** · timeout 20000 ms · runs in the daemon

| Input | Type | Required | Description |
|---|---|---|---|
| `--task` | object | yes |  |
| `--change` | object | yes |  |
| `--supersedes` | string |  |  |
| `--author` | object | yes |  |
| `--author-notes` | string |  | the author's own reasoning: handed only to roles that see author_notes, never to an independent role |
| `--artifacts` | array |  |  |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`, `E_CHECK_FAILED`, `E_REVISION`.

### `team.runs` (v1.0.0)

The team runs in the Studio home: each with its commit, gate, the build it passed on and whether a later run superseded it; of a commit, the state of that build in each run.

side effect **read** · timeout 10000 ms · idempotent

| Input | Type | Required | Description |
|---|---|---|---|
| `--commit` | string |  |  |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`, `E_CHECK_FAILED`, `E_REVISION`.

```
gstudio team.runs
```

### `team.select` (v1.0.0)

Which roles a change needs, and why: by its paths, kinds and risk; a trivial change needs no independent role.

side effect **read** · timeout 10000 ms · idempotent

| Input | Type | Required | Description |
|---|---|---|---|
| `--paths` | array |  |  |
| `--kinds` | array |  |  |
| `--risk` | "low" \| "medium" \| "high" |  |  |
| `--trivial` | boolean |  |  |
| `--commit` | string |  | with a commit, its own diff is read too: trivial is checked and the risk its files imply applies |
| `--base` | string |  |  |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`, `E_CHECK_FAILED`, `E_REVISION`.

## time

### `session.verdict` (v1.0.0)

Is this session's clock evidence trustworthy? PASS, FAIL or NOT-MEASURED (stale or missing adapter conformance, realtime driver), with reasons.

side effect **read** · timeout 10000 ms · idempotent · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |

Errors: `E_SESSION`, `E_RUNTIME`.

```
gstudio session.verdict <session>
```

### `time.advance` (v1.1.0)

Advance the session by N ticks, or until a state field meets a condition (checked after every tick), with a tick bound; at the session speed, or as fast as possible when paused or in step mode.

side effect **control** · timeout 600000 ms · cancellable · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--ticks` | integer [ticks] |  |  |
| `--until` | object |  |  |
| `--max-ticks` | integer [ticks] |  |  |

Errors: `E_SESSION`, `E_RUNTIME`, `E_UNSUPPORTED`, `E_SCHEMA`, `E_CANCELLED`, `E_CLOCK_GUARD`, `E_CLOCK_OVERRUN`.

```
gstudio time.advance <session> --ticks 600
```

### `time.domains` (v1.0.0)

The time domains (game, presentation, wall) and which one each consumer uses; with a project, the adapter's declarations and the time lint.

side effect **read** · timeout 30000 ms · idempotent

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string |  | project id from workspace.inventory |

Errors: `E_SCHEMA`, `E_UNSUPPORTED`.

```
gstudio time.domains
```

### `time.lint` (v1.0.0)

Time-domain lint (a project with an adapter) or audit (any project, or all with --all): wall clock reads, Engine.time_scale, timers, tweens, animation, audio, frame awaits.

side effect **read** · timeout 30000 ms · idempotent

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string |  | project id from workspace.inventory |
| `--all` | boolean |  | audit every game in the workspace |
| `--findings` | boolean |  | include every finding, not only problems |

Errors: `E_SCHEMA`, `E_UNSUPPORTED`, `E_CHECK_FAILED`.

```
gstudio time.lint --project gamo-studio-reference-sandbox
gstudio time.lint --all
```

### `time.pause` (v1.0.0)

Pause game time at the next tick boundary (a Studio pause: holds no game state, keeps the speed); answers with the tick it stopped after.

side effect **control** · timeout 10000 ms · idempotent · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |

Errors: `E_SESSION`, `E_RUNTIME`, `E_UNSUPPORTED`.

```
gstudio time.pause <session>
```

### `time.resume` (v1.0.0)

Resume game time at the session speed; re-bases the anchor so the paused interval is never caught up.

side effect **control** · timeout 10000 ms · idempotent · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |

Errors: `E_SESSION`, `E_RUNTIME`, `E_UNSUPPORTED`, `E_CLOCK_OVERRUN`.

```
gstudio time.resume <session>
```

### `time.set` (v1.1.0)

Set the clock mode (realtime, engine-fixed-step, step) and the speed (a rational: 1, 20, 1/4, 0.5 — or max); re-bases the anchor.

side effect **control** · timeout 10000 ms · idempotent · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--mode` | "realtime" \| "engine-fixed-step" \| "step" |  |  |
| `--speed` | string |  | N, N/D or a decimal, reduced; numerator and denominator ≤ 10000; 1/1000x … 1000x; or max. 0 is a pause: use time.pause |
| `--overrun` | "degrade" \| "fail" |  | degrade: keep running at the achievable rate (reported); fail: stop with E_CLOCK_OVERRUN past debt_bound_ticks (CLOCK §4) |
| `--debt-bound-ticks` | integer [ticks] |  | the debt bound for both policies: fail stops past it, degrade drops the wall-pacing backlog past it; 0 = the default, 100 ms of ticks at the requested speed (at least 2) |
| `--draw-hz` | integer [hz] |  | rendered sessions: draw at most this many frames per wall second (0 = every iteration); captures always draw |
| `--audio` | "auto" \| "mute" \| "play" |  | playback policy: auto plays only at real time and mutes the master bus in step mode, in time.step, at max and at every speed other than 1x (no pitch-shifted audio, no voice storm, no chopped sound; the game's own mute is kept); triggers stay in the event trace |

Errors: `E_SESSION`, `E_RUNTIME`, `E_UNSUPPORTED`, `E_SCHEMA`.

```
gstudio time.set <session> --mode engine-fixed-step --speed 20
```

### `time.state` (v1.1.0)

The session clock: mode, requested and effective speed, tick, the game's own clock, pause and holds, debt, simulated and wall elapsed, guards.

side effect **read** · timeout 10000 ms · idempotent · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |

Errors: `E_SESSION`, `E_RUNTIME`, `E_UNSUPPORTED`.

### `time.step` (v1.0.0)

Run exactly N ticks (default 1) from a paused clock or in step mode, as fast as the engine can, then stay paused.

side effect **control** · timeout 600000 ms · cancellable · runs in the daemon · session required

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |
| `--ticks` | integer [ticks] |  |  |

Errors: `E_SESSION`, `E_RUNTIME`, `E_UNSUPPORTED`, `E_SCHEMA`, `E_CANCELLED`, `E_CLOCK_GUARD`, `E_CLOCK_OVERRUN`.

```
gstudio time.step <session> --ticks 1
```

## timescale

### `timescale.inspect` (v1.0.0)

A suite in full, checked against its route (the program ticks and probes inside the route's fixed length), with what each cell will measure.

side effect **read** · timeout 10000 ms · idempotent

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes |  |
| `--suite` | string | yes |  |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`.

### `timescale.list` (v1.0.0)

The time-equivalence suites of a project (its adapter's, then the Studio home's): id, title, cells, faults, release claims, whether each is valid.

side effect **read** · timeout 10000 ms · idempotent

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes |  |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`.

```
gstudio timescale.list --project gamo-studio-reference-sandbox
```

### `timescale.report` (v1.0.0)

A past time-equivalence report: one by its run id, or a suite's newest.

side effect **read** · timeout 10000 ms · idempotent

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes |  |
| `--run` | string |  |  |
| `--suite` | string |  |  |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`.

### `timescale.run` (v1.0.0)

Run a time-equivalence suite: record its route, play it in every cell, compare tick by tick and by whole state, run its faults, decide its release claims, write a measured report.

side effect **control** · timeout 3600000 ms · cancellable · runs in the daemon

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes |  |
| `--suite` | string | yes |  |
| `--cells` | array |  | only these cells (default: all) |
| `--faults` | boolean |  | run the suite's faults |
| `--include-dirty` | boolean |  |  |

Errors: `E_SCHEMA`, `E_PATH`, `E_UNSUPPORTED`, `E_PERMISSION`, `E_SESSION`, `E_RUNTIME`, `E_CHECK_FAILED`, `E_CANCELLED`.

```
gstudio timescale.run --project gamo-studio-reference-sandbox --suite reference-matrix --allow fixture
```

## workspace

### `workspace.inventory` (v1.0.0)

Every Godot project in the checkout, classified as game, nested, studio or unexpected.

side effect **read** · timeout 60000 ms · idempotent

| Input | Type | Required | Description |
|---|---|---|---|
| `--invariants` | boolean |  |  |

```
gstudio workspace.inventory --invariants
```

### `workspace.snapshot` (v1.0.0)

Write the inventory (with invariants) and the doctor report into a run as hashed artifacts.

side effect **capture** · timeout 180000 ms

| Input | Type | Required | Description |
|---|---|---|---|
| `--run` | string |  | an existing run in the Studio home; omitted: a new run of kind "snapshot" |

Errors: `E_SESSION`, `E_PATH`.

```
gstudio workspace.snapshot
```
