# GAMO Studio — Build, CI and release gates (normative, Step 26; corrected after the independent review)

Studio **builds, verifies and gates** a release, and **checks what was deployed**. It **never deploys**. A deploy is
the root rules' own (`AGENTS.md`), run by a person or a session the owner authorized for it:
1. bump the patch version and commit it;
2. build, verify, QA, rehearse and `release.verify` **that commit** (§2);
3. `./deploy-web.sh <game>`;
4. `release.check-deployed`: what `deploy-web.sh` wrote is the verified build (§2.4);
5. commit the game and `docs/` paths and push `main`;
6. check the public URL.

Nothing in Studio writes `docs/`, registers anything with HeyDive, or spends money.

## 1. Builds

`build.export {project, commit?, include_dirty?, preset?}` makes a build in the Studio home (`runs/build-…/`), never in
the game folder:
- a session copy of the commit, **clean by default** (what a clean clone builds; uncommitted changes in the worktree are
  ignored);
- `include_dirty: true` copies the uncommitted changes (a patch and untracked files). The build is **dirty** exactly when
  the copy holds such a change; `inputs.dirty_detail` names the patch's hash and the untracked files. A dirty build is
  never releasable (§2);
- imported and exported with Studio's pinned engine and templates.

The build's **manifest** (`artifacts/build.json`, read-only, format 2) is recorded once in `builds/<project>/builds.jsonl`
with its SHA-256. It holds:
- **inputs:** the commit, `dirty` and its detail, the source tree sha256, the engine binary sha256, the templates'
  sha256, the preset and the game version;
- **outputs:** every exported file with its sha256 and size;
- **the pack:** whether it could be read (an unreadable pack is recorded as such and fails; never "0 files, clean"), its
  files, sha256, the sha256 of its entries, and anything forbidden in it;
- **the bridges** (§1.2).

A manifest that is not the recorded one, or a build with more than one manifest line in the journal, is refused
(`E_CHECK_FAILED`). A format-1 manifest (made before the review: it recorded every build clean whatever it held) is
refused by `build.verify`, `release.verify` and `release.rehearse`; build it again. A build of another project than the
one named is `E_SCHEMA`.

### 1.1 `build.verify {project, build, browser?}`

Checks, then seals the record (`artifacts/verify-<ms>.json`, read-only, bound to the manifest's hash) and journals it:
- **hashes:** the outputs against the manifest;
- **pack:** read, and nothing of Studio. Pack paths have no `res://` prefix (Godot 4.7); the forbidden ones are
  `gamo-studio` anywhere, Studio's SDK `studio/`, an `adapter.gd`, and a `tests/` or `test/` folder;
- **bridges:** every opener gated and the game's own release rules met (§1.2);
- **version:** `application/config/version` is `MAJOR.MINOR[.PATCH]`;
- **browser:** Chromium over local HTTP with no special headers (what GitHub Pages serves), on a desktop viewport and on
  mobile emulation (Pixel 7). A viewport passes only when:
  - the **engine started**: Godot printed its banner (`Godot Engine v…`) to the console;
  - the canvas was **drawn** (more than four colours);
  - the **game kept running**: its main loop asked for at least 20 animation frames in a fixed **settle window of
    8 s after the first draw** (a game that quits or freezes stops asking);
  - **no console error and no page error** from the load to the end of the settle window.

  An engine that started and then asked for no frame for 20 s before drawing is not waited for (it stopped). Both
  screenshots (first draw, end of the window) are kept.

`browser: false` skips Chromium. Such a verification is recorded `full: false` and **never counts toward a release**.

### 1.2 Bridges: QA, fixture and dev openers (`src/features/build/bridges.mjs`)

A game ships ways for something outside it to drive or inspect it. Studio scans the scripts that ship (the export
source: export-excluded files, nested projects and `.gdignore` folders left out; for `build.inspect`, the game folder
through its Web preset's filter) and the exported page, and reports each **opener** with its **gate**:

| Opener | Found as | Gate |
|---|---|---|
| address flag | a script reads the page's address (`location.search/href/hash`, `URLSearchParams`, the navigation entry, `RUNNER_PARAMS`) and a flag literal (`dev`, `qa`, `e2e`, `fixture`, `test`, `cheat`, `debug`, optionally `?`, `--`, `=value`) is read by a parser or lookup (`"qa=fixture"`, `.get("dev")`, `route["dev"]`, `_flag_value("debug")`, a `match` arm) | **ungated**, unless every read is behind a bool constant (`off` when false, **`live`** when true) or a debug-build check (`OS.is_debug_build()`, `has_feature("debug"/"editor")`: off in `--export-release`). Without any address read the flag is a command-line option (gated) |
| page script | `window.<NAME>` with a flag word in the name (`MOMONIUM_E2E`, `POPCORN_E2E`) | gated: only script on the page sets it before the engine reads it; **ungated** when the page's shell or a script sets it from the address |
| environment | `OS.get_environment/has_environment("…")` | gated: a browser sets none |
| input action | a `debug_/dev_/cheat_/qa_/test_/fixture_` action in `project.godot`, read by a script | **ungated** (any player presses it) unless guarded as above |

The game's own **release rules** are read from the doc comment of a bool constant: "must be false (or true) in any
release". Corn's `DEV_BRIDGE` ("Must be false in any release candidate") is checked against its value in the build.

A candidate **fails** when an opener is `live` or `ungated`, or a release rule is broken — unless Studio's declaration
table (`DECLARED` in `bridges.mjs`) names that opener a read-only **view** and the game's own source still says what the
declaration relies on (else the declaration is stale and not applied). One declaration exists: Corn's `?debug=`, whose
debug window `scripts/Debug.gd` declares "READ-ONLY: it observes Sim, the views and the HUD and writes none of them".

**The games today** (`build.inspect`, 2026-12-16, `~/Workspace/gamo-studio-artifacts/step26fix/e2e-*/bridges.json`):

| Game | Found | Verdict |
|---|---|---|
| Quadrillion Corn | `?qa=fixture` behind `DEV_BRIDGE` (true): **live**; `DEV_BRIDGE` breaks its own rule; `?debug=` a declared view; `window.__qc_dev` page script; `QC_*` environment | **fails** until `DEV_BRIDGE` is false, as Corn's rule says |
| Popcorn Glory | `?dev=1` parsed in `app/route.gd`, read in `app/bridge.gd` (`dev_allowed`) with no guard: **ungated**; `window.POPCORN_E2E` page script | **fails** |
| Windup | `?dev=1` in `src/core/run_config.gd` with no guard: **ungated**; `window.WINDUP_E2E` page script | **fails** |
| Momonium | `window.MOMONIUM_E2E` (and `_ISLAND`, `_TIPS`, `_TUTORIAL`) page scripts; `MOMO_CAL*` environment | passes |
| Motorio | `debug_speed`, `debug_unlock`, `debug_scenario` input actions read with no guard: **ungated** | **fails** |
| momonium-experiments (Fun Lab) | `?dev=1` with no guard: ungated | fails (never public) |
| nowhere, the reference, the others | none | pass |

Studio does not change the games: making a bridge gated (a release constant, a debug-build check) is each game's own
work. **Limits:** the analysis is textual, not GDScript execution. A guard is found on the line, in the enclosing
`if/elif/while/match` headers and in early returns of the same function; a constant's polarity is assumed positive (the
bridge is on when it is true). Raw keycodes calling debug functions (Motorio's F9 and backquote) are not detected. A
bridge the scan does not recognise is not reported; one it cannot prove guarded fails (fail closed).

### 1.3 `build.compare`, `build.matrix`

`build.compare {a, b}`: the same inputs should give the same outputs, and every differing file is named.
`build.matrix`: every game **and nested project**: engine version, Web preset and its thread support, the local engine
and templates, a Studio adapter, public or not, **how it is deployed** (`deploy-web.sh`, or a nested project's own
`tools/deploy.sh` to `docs/<game>-<folder>/`) and whether it is now.

## 2. Release

### 2.1 `release.plan {project, bump?, owner_request?}`

The version policy and what a release would take: the gates, the rollback, the deploy steps (in the order above) and
whether the project declares a QA gate. The policy is the root rules': patch `+0.0.1`; `minor`/`major` only with
`owner_request` — where the owner asked (an issue or comment URL, a Decision id), recorded in the plan — else
`E_SCHEMA` (`owner_asked: true` alone is not a record). Versions are `MAJOR.MINOR[.PATCH]`; a suffix (`0.1.12-rc`) or no
version is not guessed at: `releasable: false` with the reason.

### 2.2 `release.verify {project, build, qa_run, bump?, owner_request?}`

These gates, each `ok` or not; **any failing gate is `E_CHECK_FAILED`** (exit 1) with every gate in the details:
- **outputs:** the build's files hashed again, as built;
- **build-verified:** the journal's last verification of the build, **opened**: the sealed record exists, hashes to what
  the journal says, is of this build and manifest, passed, and **ran the browser** and passed on desktop and mobile
  (engine started, running). A forged journal line naming no record, a deleted or changed record, and `browser: false`
  do not pass;
- **pack-clean:** the pack read, nothing forbidden in it;
- **bridges:** every opener gated, every release rule met (§1.2);
- **qa-gate:** the named QA run passed every check it selected;
- **same-commit:** that QA run judged the build's commit, `release_eligible` (clean), and the build is not dirty;
- **same-source:** the build's source tree is the clean tree of the QA run's commit (recomputed from git in a temporary
  copy under the home's `tmp/`, removed);
- **version:** for a public game, the build's version is the deployed one (read from the pack `docs/<game>/version.json`
  names) bumped by `bump` (patch by default; minor and major with `owner_request`). Not public: a valid version;
- **rollback:** the journal's last rehearsal of the build, opened and hash-checked, passed; for a public game it saved
  `docs/<game>/` as it is now (a rehearsal older than the last deploy does not count).

A project that is not public passes its gates and is still not released (`ready: false`, `blocked_by: ["public"]`).
**No public game declares a QA gate today** (`qa.discover` answers `E_UNSUPPORTED`; `release.plan` says so), so
`release.verify` blocks every real game at `qa-gate` until it has one.

### 2.3 `release.rehearse {project, build, current?}` — a rollback artifact and its restore

In an isolated copy: save what is deployed now (`docs/<game>/`, or for the reference a build that stands for it) as the
**rollback artifact** (hashed, links kept and recorded, never followed), put the candidate in its place (checked as built
against its manifest), restore from the artifact and prove the result identical to the sealed record. The rehearsal is
sealed (`artifacts/rehearse.json`) and journalled; `release.verify` reads it. `docs/` is never written.

It is **not** a rehearsal of `deploy-web.sh`: the script's hashed names, the previous build it keeps, `version.json` and
the shared, content-addressed `docs/engine/` are not modelled. What the script wrote is checked afterwards (§2.4).

### 2.4 What ships is not what was verified: `release.check-deployed {project, build, browser?}`

`deploy-web.sh` re-exports the game folder **in place** (its export-excluded files present at import, its own import
cache) and renames the outputs by content hash: the deployed pack is a **different artifact** from the verified build
(§4: same files, different pack hash). So the release is verified twice: the build before, and what was deployed after.
`release.check-deployed`, after the script ran and before the push:
- **pack-files:** the deployed pack (the one `version.json` names) holds the verified build's files, byte for byte and in
  the same order; every differing, missing or extra file is named;
- **version:** the deployed pack's `application/config/version` is the build's;
- **browser:** the deployed `game-<hash>.html` opened from `docs/` over local HTTP (the shared `../engine/` resolved as
  on Pages), desktop and mobile, as in §1.1.

Any difference is `E_CHECK_FAILED`: the deploy is not the verified build, and is not pushed. The runner page
(`runner-v2.html`) and the public URL stay the root rules' own checks.

## 3. CI

`gamo-studio/tools/ci/ci.sh` runs the same steps locally and in `.github/workflows/gamo-studio.yml`:
- the unit tests;
- with `--release`, the release gates on the reference: build from the clean commit, verify (with Chromium), QA, a
  rollback rehearsal, `release.verify`.

Every Godot `ci.sh` starts (the unit tests' and Studio's) gets XDG data, config and cache folders inside the CI home,
with the export templates linked in read-only; a home `ci.sh` made itself is removed at the end (made writable first).
The workflow runs on pull requests that touch `gamo-studio/` and by hand, with `permissions: contents: read`; it does not
run on every push to `main`, and it builds no game and deploys nothing. The games keep their own workflows. **It has not
run on GitHub yet** (an external action left to the owner); the local run is the evidence.

## 4. Reproducibility, and its limits

Measured on this host (Linux, Godot 4.7.stable.official.5b4e0cb0f, the pinned web templates):
- Two builds of the same clean commit are byte-identical, every output (`build.compare`).
- An independent build with the plain engine and no Studio service, exporting the game folder in place as
  `deploy-web.sh` does, holds the same files in its pack, byte for byte and in the same order. Its pack hash differs:
  the folder still has its export-excluded `tests/` when it is imported. Without the export-excluded files, as Studio's
  session copy has it, the plain build is byte-identical to Studio's.
- `deploy-web.sh` itself, run in a scratch clone on Windup, wrote a pack with the verified build's 57 files byte for byte
  (`release.check-deployed`, the acceptance). Its pack hash differs from Studio's build (the export-excluded files at
  import) and equals the one deployed publicly now (`game-845a35d66b25.pck`, 2026-12-16).
- **Not claimed:**
  - Identity across engine builds or template builds (the manifest records both, so a difference is attributable).
  - Identity across operating systems or file systems.
  - Identity for scenes without fixed ids: Godot 4.7 writes random node ids into hand-written `.tscn` files without
    `unique_id` on each fresh export (the momonium lesson, AGENTS.md 2026-10-25).
  - Identity of a deploy from a game folder whose `.godot/imported/` is stale (AGENTS.md 2026-10-25): that is exactly
    what `release.check-deployed` catches.
- The browser check uses Studio's pinned Chromium with SwiftShader. A real phone and real GPUs are not claimed. The
  settle window and the frame count are wall-clock measures: on a host under heavy load a slow game could ask for fewer
  than 20 frames in 8 s; the record names the count.

## 5. The acceptance

`tools/acceptance/release-e2e.mjs` runs from a clean clone (a detached worktree of HEAD, its own home; every Godot it
starts outside Studio in scratch HOME/XDG folders; the scratch removed at the end, made writable first). It checks:
- inspect (a nested project deployed by its own script) and the matrix;
- two builds reproducible; verified on desktop and mobile with the engine started, frames running and no error through
  the settle window;
- a passed, release-eligible QA gate, a rollback rehearsal, and `release.verify` with every gate passed and not released
  because the reference is not public; without a QA run it blocks at `qa-gate` alone;
- a verification with `browser: false` blocked at `build-verified` alone (F3);
- with the seeded defect uncommitted: the default build is the clean commit; `include_dirty` makes a build recorded
  dirty, which verifies in the browser and is blocked at `same-commit` and `same-source` alone (F1);
- the version plan: a minor bump refused without the owner's recorded request, `owner_asked` alone too;
- a seeded failing commit: its gate fails, its release is blocked naming `qa-gate`; a passing gate of another commit
  does not stand for it;
- the rollback rehearsal restoring byte for byte, the candidate as built;
- seeded commits whose game quits in `_ready`, and errs three seconds after it starts, failing the browser check (F4);
- Quadrillion Corn: its `?qa=fixture` bridge found behind `DEV_BRIDGE` and judged by Defs.gd's own rule, built from the
  clean commit and verified in the browser (every other check passing), `release.verify` naming `bridges`; a seeded
  commit flipping `DEV_BRIDGE` flips the verdict (F2); every game's bridges saved (`bridges.json`);
- `deploy-web.sh windup` in the scratch clone, then `release.check-deployed` passing; a deploy of a changed game folder
  failing it and naming the file (F8);
- the independent builds as in §4, and the person's own Godot user folders of those projects untouched (F13);
- `deploy-web.sh`, `kept-dirs.mjs` and `to-docs.mjs` unchanged since before Steps 20–26; the site's discovery holding
  every top-level game and nothing of Studio; no Studio game in the catalogue or among the deployed folders; the
  repository's own `docs/` unwritten.

Result: 38/38 (`~/Workspace/gamo-studio-artifacts/step26fix/e2e-2/`, 2026-12-16). Godot 4.7's Web build keeps its
main loop running after `get_tree().quit()`: the quit-in-`_ready` game fails on what follows its aborted `_ready`, and
the frame requirement is proven by the unit tests (`T-B26-BROWSER-*`).
