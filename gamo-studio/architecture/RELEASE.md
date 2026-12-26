# GAMO Studio — Build, CI and release gates (normative, Step 26; corrected after the independent review and re-review)

Studio **builds, verifies and gates** a release, and **checks what was deployed**. It **never deploys**. A deploy is
the root rules' own (`AGENTS.md`), run by a person or a session the owner authorized for it:
1. bump the patch version and commit it;
2. build, verify, QA, rehearse and `release.verify` **that commit** (§2);
3. `./deploy-web.sh <game>`;
4. `release.check-deployed`: what `deploy-web.sh` wrote is the verified build, and that build is one `release.verify` let
   through (§2.4);
5. commit the game and `docs/` paths and push `main`;
6. check the public URL.

Nothing in Studio writes `docs/`, registers anything with HeyDive, or spends money.

## 1. Builds

`build.export {project, commit?, include_dirty?, preset?}` makes a build in the Studio home (`runs/build-…/`), never in
the game folder:
- a session copy of the commit, **clean by default** (uncommitted changes in the worktree are ignored). The copy is made
  with `git archive`, which is not a clone: it applies `export-ignore` and `export-subst` attributes, holds no submodule
  content, and the copy drops links. Each such difference is recorded (`inputs.copy.differs_from_clone`: links,
  submodules, attributes, with `inputs.copy.skipped` naming every link) and **refuses the build**: the export answers
  `ok: false` and `build.verify`'s `source` check fails. No game has any of them today. A changed submodule with
  `include_dirty` is left out of the patch and named, never a crash;
- `include_dirty: true` copies the uncommitted changes (a patch and untracked files). The build is **dirty** exactly when
  the copy holds such a change; `inputs.dirty_detail` names the patch's hash and the untracked files. A dirty build is
  never releasable (§2);
- imported and exported with Studio's pinned engine and templates.

The build's **manifest** (`artifacts/build.json`, read-only, format 3) is recorded once in `builds/<project>/builds.jsonl`
(a chained journal, §2.5) with its SHA-256. It holds:
- **inputs:** the commit, `dirty` and its detail, the source tree sha256, the engine binary sha256, the templates'
  sha256, the preset, the game version, the phone orientation the game declares, and what the copy differs from a clean
  clone;
- **outputs:** every exported file with its sha256 and size;
- **the pack:** whether it could be read (an unreadable pack is recorded as such and fails; never "0 files, clean"), its
  files, sha256, the sha256 of its entries, and anything forbidden in it;
- **the bridges** (§1.2).

A manifest that is not the recorded one, or a build with more than one manifest line in the journal, is refused
(`E_CHECK_FAILED`). A manifest older than format 3 is refused by `build.verify`, `release.verify`, `release.rehearse`
and `release.check-deployed`; build it again. Format 1 recorded every build clean whatever it held (review F1); format 2
judged bridges with the scanner that failed open (re-review N1). A build of another project than the one named is
`E_SCHEMA`.

### 1.1 `build.verify {project, build, browser?}`

Checks, then seals the record (`artifacts/verify-<ms>.json`, read-only, bound to the manifest's hash) and journals it:
- **hashes:** the outputs against the manifest;
- **pack:** read, and nothing of Studio. Pack paths have no `res://` prefix (Godot 4.7); the forbidden ones are
  `gamo-studio` anywhere, Studio's SDK `studio/`, an `adapter.gd`, and a `tests/` or `test/` folder;
- **bridges:** every opener gated and the game's own release rules met (§1.2);
- **version:** `application/config/version` is `MAJOR.MINOR[.PATCH]`;
- **source:** the session copy holds what a clean clone holds (no link, submodule or export attribute, §1);
- **browser:** Chromium over local HTTP with no special headers (what GitHub Pages serves), on a desktop viewport and on
  mobile emulation (a Pixel 7, held the way the game declares: **landscape** when `display/window/handheld/orientation`
  is 0, 2 or 4, else portrait — Quadrillion Corn declares landscape and shows a still "rotate your phone" card in
  portrait). A viewport passes only when:
  - the **engine started**: Godot printed its banner (`Godot Engine v…`) to the console, **and** the page fetched a
    `.wasm` and a `.pck` from the served folder and instantiated a WebAssembly module. A page that prints the banner and
    paints a canvas with no engine is not a game (re-review B4);
  - the canvas was **drawn** (more than four colours);
  - the **game kept running**, by evidence from the game: five pictures of the canvas over a fixed **settle window of
    8 s after the first draw**, and the canvas **changed in the window's second half**; or, when the screen is still (a
    title waiting for a key: `nowhere` moves only while an arrow key is held), it changed within 4 s of a standard
    **poke** — a tap (mobile) or click (desktop) on the canvas, ArrowRight and ArrowLeft held half a second each, Space
    and Enter. The record says which (`running_by`: `canvas` or `input`). Godot 4.7's Web main loop keeps asking for
    animation frames after `get_tree().quit()` and under a paused tree, so the frame count is recorded
    (`frames_after_draw`) and **proves nothing**: a game paused at the end of `_ready` and one that quit are caught by
    their still canvas (re-review N2);
  - **no console error and no page error** from the load to the end of the window (and the poke);
  - the page **kept answering**: every call into it (a screenshot, an evaluation, a key) has a time limit (15 s); a main
    thread that hangs fails the viewport ("the page stopped responding") instead of stalling the check.

  An engine that started and then asked for no frame for 20 s before drawing is not waited for (it stopped). The first
  picture and the last are kept as screenshots. Every failing reason is recorded (`reasons`), the first is `why`.

`browser: false` skips Chromium. Such a verification is recorded `full: false` and **never counts toward a release**.

### 1.2 Bridges: QA, fixture and dev openers (`src/features/build/bridges.mjs`)

A game ships ways for something outside it to drive or inspect it. Studio scans the scripts that ship (the export
source: export-excluded files, nested projects and `.gdignore` folders left out; for `build.inspect`, the game folder
through its Web preset's filter, with its custom shell and head include, `$GODOT_URL` and `$GODOT_HEAD_INCLUDE` filled as
the export fills them) and the exported page, and reports each
**opener** with its **state**. The scan **fails closed** (re-review N1): an opener it cannot prove gated is `ungated` or
`unknown`, and that blocks the release. It is never reported gated.

| Opener | Found as | State |
|---|---|---|
| address read (`address:<file>:<line>`) | a script reads the page's **outside inputs**: its address (`location` search/href/hash/URL, `URLSearchParams`, the navigation entry, the runner's `RUNNER_PARAMS`, `get_interface("location")`, a JavaScriptObject's `.location`), its referrer, its window name, or a window `message` listener | **unknown** unless the read itself is gated (below): what the game reads from its address cannot be enumerated from the text — a flag outside the flag words (`?godmode`), a name held in a variable or built at run time — so the read is an opener by itself |
| address flag (`url:<flag>`) | a flag literal (`dev`, `qa`, `e2e`, `fixture`, `test`, `cheat`, `debug`, plurals, optionally `?`, `&`, `--`, `=value`) read by a parser or lookup (`"qa=fixture"`, `.get("dev")`, `route["dev"]`, `_flag_value("debug")`, a `match` arm) | **ungated**, `live` or gated by its guards (below). With no address read in the scripts **or the page**, a command-line option off the Web (gated) |
| page global (`page:<NAME>`) | `window.<NAME>` with a flag word, read by a script (`MOMONIUM_E2E`, `POPCORN_E2E`) | gated: only script on the page sets it. **Ungated** when the page reads its address and names a bridge's global, or sets any global the game reads (`window.X =`, `window["X"] =`, `globalThis.X =`, `Object.assign(window, {X})`, `defineProperty`, `Reflect.set`, a top-level `X =`); **live** when the shipped page sets a bridge's global for every player |
| page address read (`page-address:<line>`) | the page's own script reads its outside inputs | **unknown**: what it passes to the game (globals, engine arguments, storage) cannot be followed |
| page computed write, page script source | a page that reads its address writes the global object by a computed name; a `<script src>` other than the engine | **unknown** |
| environment | `OS.get_environment/has_environment("…")` | gated: a browser sets none |
| input action | a `debug_/dev_/cheat_/qa_/test_/fixture_` action in `project.godot`, read by a script | **ungated** (any player presses it) unless guarded |

**Guards.** A read is gated only where it cannot run without the guard: the guard is a conjunct of a condition that
encloses the read — an `if`, `elif` or `while` header, the read's own `and` chain before it, the true arm of a ternary —
or the negation of a preceding `if`/`elif` condition for an `elif`/`else` branch or the false arm of a ternary, or the
negation of an **early return**'s condition above the read in its function (`if C: return` leaves the read under `not
C`; `not (A or B)` gives `not A` and `not B`; `not (A and B)` gives nothing). Never through `or`; a `match` subject and a
`for` give nothing. A guard is a bool constant (with its polarity: `not CONST` is on when the constant is false) or a
debug-build check (`OS.is_debug_build()`, `has_feature("debug"/"editor"/"template_debug")`; `has_feature("web")` is
not one, and `not OS.is_debug_build()` runs the read in a release build). A constant is **resolved where its qualifier
points**: a `preload`/`load` alias, a `class_name`, an autoload; a bare name in the script and its parents. A qualifier
the scan cannot resolve is accepted only when every definition of the name agrees; otherwise the constant gates
nothing. Per read: `off` (a false constant) or `gated` (a debug-build check) when it cannot run in a release build, `live`
when constants that hold gate it, `ungated` when nothing provable does; a flag or action is the worst of its reads.

The game's own **release rules** are read from the doc comment of a bool constant: "must be false (or true) in any
release". Corn's `DEV_BRIDGE` ("Must be false in any release candidate") is checked against its value in the build.

A candidate **fails** when an opener is `live`, `ungated` or `unknown`, or a release rule is broken — unless Studio's
declaration table (`DECLARED` in `bridges.mjs`) covers it. A declaration is a reviewed claim about one game's code: it
**names the read sites it covers** (the exact code lines), says what the game's own source says (`says`, a text in a
file or the page), and **pins** every line that touches what it covers (each line of the shipped scripts, or the page,
that mentions one of its identifiers must be exactly one of the reviewed lines). A new or changed line, a site not named
or a `says` no longer found makes it **stale**, and a stale declaration is not applied (`stale_declarations`). Roles:
`view` (inspects, changes nothing), `enumerated` (an address read whose every consequence is an opener judged on its
own), `feature` (a parameter of the public game). Four exist:
- Quadrillion Corn: its address read in `_read_url_flags` (`enumerated`: only the fixture switch behind `DEV_BRIDGE`
  and `_flag_value("debug")` read it), and `?debug=` (`view`: `scripts/Debug.gd` says "READ-ONLY: it observes Sim, the
  views and the HUD and writes none of them");
- Momonium: its address read of `?demo=` (`feature`: "The address can open a labelled demo at once", an island that is
  never saved), and its shell's `?t0=` (`feature`: the loading splash's clock).

**The games today** (`build.inspect` and their deployed pages, 2026-12-16,
`~/Workspace/gamo-studio-artifacts/step26fix2/probes/scan-games.out`):

| Game | Found | Verdict |
|---|---|---|
| Quadrillion Corn | `?qa=fixture` behind `DEV_BRIDGE` (true): **live**; `DEV_BRIDGE` breaks its own rule; its address read and `?debug=` declared; `window.__qc_dev` page script; `QC_*` environment | **fails** until `DEV_BRIDGE` is false, as Corn's rule says; then passes |
| Popcorn Glory | four address reads (`app/web.gd`): **unknown**; `?dev=1` with no guard: **ungated**; `window.POPCORN_E2E` page script | **fails** |
| Windup | its address read (`src/web/web.gd`): **unknown**; `?dev=1` with no guard: **ungated**; `window.WINDUP_E2E` page script | **fails** |
| Momonium | `?demo=` and the shell's `?t0=` declared; `window.MOMONIUM_E2E` (and `_ISLAND`, `_TIPS`, `_TUTORIAL`) page scripts; `MOMO_CAL*` environment | passes |
| Motorio | `debug_speed`, `debug_unlock`, `debug_scenario` input actions read with no guard: **ungated** | **fails** |
| momonium-experiments (Fun Lab) | four address reads: **unknown**; `?dev=1` with no guard: ungated | fails (never public) |
| nowhere, the reference, the others | none | pass |

Studio does not change the games: making a bridge gated (a release constant, a debug-build check, the address read
inside a development-only branch) is each game's own work, and a declaration is Studio's review of a game's code.

**Limits.** The analysis is textual, not GDScript execution, and what it cannot decide blocks: a gate through a variable
(`if fixture_mode:`) is not followed (the read is `ungated`), an address read is an opener by itself, a page that reads
its address is an opener by itself. What it **does not find** (and so cannot block): raw keycodes calling debug functions
(Motorio's F1, F9 and backquote: `Input.is_key_pressed`, not an action); a read of the address written so that no string
literal or property of the shipped scripts names it (the word built from pieces at run time — an evasion, not an
oversight); same-origin channels (storage, `BroadcastChannel`, the game's own files), which are the site's own pages and
not reachable by a link. The re-review's sixteen open bridges (its probe p5) each block (`T-B26-FAILCLOSED`).

### 1.3 `build.compare`, `build.matrix`

`build.compare {a, b}`: the same inputs should give the same outputs, and every differing file is named.
`build.matrix`: every game **and nested project**: engine version, Web preset and its thread support, the local engine
and templates, a Studio adapter, public or not, **how it is deployed** (`deploy-web.sh`, or a nested project's own
`tools/deploy.sh` to `docs/<game>-<folder>/`) and whether it is now.

## 2. Release

### 2.1 `release.plan {project, bump?, owner_request?}`

The version policy and what a release would take: the gates, the rollback, the deploy steps (in the order above) and
whether the project declares a QA gate. The policy is the root rules': the patch goes up by `0.0.1` with each push, and not every push is deployed, so the version of a patch
release is any later patch of the deployed one: `next` is the source's own version where that is one already, else the deployed one `+0.0.1`; `minor`/`major` only with
`owner_request` — where the owner asked (an issue or comment URL, a Decision id), recorded in the plan — else
`E_SCHEMA` (`owner_asked: true` alone is not a record). Versions are `MAJOR.MINOR[.PATCH]`; a suffix (`0.1.12-rc`) or no
version is not guessed at: `releasable: false` with the reason.

### 2.2 `release.verify {project, build, qa_run, bump?, owner_request?}`

These gates, each `ok` or not; **any failing gate is `E_CHECK_FAILED`** (exit 1) with every gate in the details. The
verdict — passed, or the failing gates — is journalled (`release_verify`), and `release.check-deployed` reads it (§2.4):
- **outputs:** the build's files hashed again, as built;
- **build-verified:** the journal's last verification of the build, **opened**: the sealed record exists, hashes to what
  the journal says, is of this build and manifest, passed, and **ran the browser** and passed on desktop and mobile
  (engine started, running). A forged journal line naming no record, a deleted or changed record, and `browser: false`
  do not pass;
- **pack-clean:** the pack read, nothing forbidden in it;
- **bridges:** every opener gated, every release rule met (§1.2);
- **qa-gate:** the named QA run ran every required check of the gate, and they passed. A run of some checks passes what it ran and is refused here, with
  what it left out (`left_out`); requirements that no check covers are named beside a passed gate (T-B26-LEFT-OUT; final audit H4);
- **same-commit:** that QA run judged the build's commit, `release_eligible` (the game, Studio and the adapter's folder with the gate in it are committed, and
  the adapter was seen live on this game: T-QA-STANDS-ON; H3, H5), and the build is not dirty;
- **same-source:** the build's source tree is the clean tree of the QA run's commit (recomputed from git in a temporary
  copy under the home's `tmp/`, removed, never from the worktree), **and** every file of the build's pack that Godot
  ships verbatim (data, text: not scripts, scenes, resources, import metadata or remaps, which the export rewrites) is
  byte for byte that tree's file (`pack_files_as_in_that_tree`). The second half ties the recorded tree hash to the pack:
  a dirty build whose manifest is rewritten clean still carries its changed data (re-review R3);
- **version:** for a public game, the build's version is the deployed one (read from the pack `docs/<game>/version.json`
  names) bumped by `bump` (patch by default, any later patch of it; minor and major, by one, with `owner_request`). A source that stands above what the bump gives (a minor above, for a patch; two
  minors above, for a minor) is `releasable: false` in the plan: nobody is told to lower a version. Not public: a valid version;
- **rollback:** the journal's last rehearsal of the build, opened and hash-checked, passed; for a public game it saved
  `docs/<game>/` as it is now (a rehearsal older than the last deploy does not count).

A project that is not public passes its gates and is still not released (`ready: false`, `blocked_by: ["public"]`).
**All eight adopted games declare a QA gate** (Motorio since Step 29, the others since Step 36). For a game that has none (Gunslinger, Looproom, Nowhere) `qa.discover` answers `E_UNSUPPORTED`, `release.plan` says so, and
`release.verify` blocks it at `qa-gate`.

### 2.3 `release.rehearse {project, build, current?}` — a rollback artifact and its restore

In an isolated copy: save what is deployed now (`docs/<game>/`, or for the reference a build that stands for it) as the
**rollback artifact** (hashed, links kept and recorded, never followed), put the candidate in its place (checked as built
against its manifest), restore from the artifact and prove the result identical to the sealed record. The rehearsal is
sealed (`artifacts/rehearse.json`) and journalled; `release.verify` reads it. `docs/` is never written.

It is **not** a rehearsal of `deploy-web.sh`: the script's hashed names, the previous build it keeps, `version.json` and
the shared, content-addressed `docs/engine/` are not modelled. What the script wrote is checked afterwards (§2.4).

### 2.4 What ships is not what was verified: `release.check-deployed {project, build, browser?}`

`deploy-web.sh` re-exports the game folder **in place** (its export-excluded files present at import, its own import
cache, the export preset as it is in the worktree) and renames the outputs by content hash: the deployed pack is a
**different artifact** from the verified build (§4: same files, different pack hash), and the page around it comes from
the preset, which is not in the pack. So the release is verified twice: the build before, and what was deployed after.
`release.check-deployed`, after the script ran and before the push:
- **release-verified:** the journal's last `release.verify` of this build, of this manifest, passed (re-review N5). A
  deploy of a build `release.verify` blocked, or never judged, is refused however faithful it is;
- **pack-files:** the deployed pack (the one `version.json` names) holds the verified build's files, byte for byte and in
  the same order; every differing, missing or extra file is named;
- **version:** the deployed pack's `application/config/version` is the build's;
- **page, runner, loader** (re-review N3): Studio rebuilds what `deploy-web.sh` writes from the verified build — the game
  page (the build's `index.html` with the script's five substitutions: the engine's path and `executable`, `mainPack`,
  the pack's and the wasm's names; the pack's size is the deployed pack's), the runner (`runner-v2.html`: the script's
  runner edits over that page), the loader (`index.html`) and `version.json` (the repository's `web-index-loader.html`
  and `web-version.json` with the three placeholders) — by running **`deploy-web.sh`'s own `sed` commands**, read from
  the repository's script, with bash on copies in the home's `tmp/`. Each is compared with what is deployed, byte for
  byte, and the first differing line is named. A script whose edits cannot be found exactly once fails the checks;
- **files, engine:** what else the export wrote (the icons) is the build's, and `docs/engine/engine-<hash>.*` (shared,
  content-addressed) are the build's engine files;
- **bridges:** every top-level page of `docs/<game>/` is scanned (§1.2) against the globals the verified build's scripts
  read (the manifest's `bridges.globals_read`): the game page as the build's page was (Studio's page declarations
  apply), and every other page — not made by this deploy (`launch.html`, `variants.html`, a harness) — fails when it
  names a bridge's global (a page of the same site can set it on the game in a frame). The runner and the loader are the
  root rules' own pages, compared above, not scanned (the runner reads `?pack=`, `?size=` and passes `--main-pack`). The
  previous build `deploy-web.sh` keeps for cached runners (`game-<old>.html`, `.pck`) is listed and its page scanned
  like any other page, but not compared: it is not this release;
- **browser:** the deployed `game-<hash>.html` opened from `docs/` over local HTTP (the shared `../engine/` resolved as
  on Pages), desktop and mobile in the game's orientation, as in §1.1.

Any difference is `E_CHECK_FAILED`: the deploy is not the verified build, and is not pushed. The public URL stays the
root rules' own check.

### 2.5 Trust model: checksums, not authentication

The journal (`builds/<project>/builds.jsonl`) and the sealed records it names (`build.json`, `verify-<ms>.json`,
`rehearse.json`) are trusted the way the QA journal is (`src/features/qa/commands.mjs`): **they are checksums, not
authentication**. Each record's SHA-256 is in the journal line that names it, and since the re-review each journal line
carries its sequence number and the SHA-256 of the line before it (`src/features/build/journal.mjs`): a line appended
again (an older passing verification replayed after a newer one), edited, removed or moved breaks the chain, and the
whole journal is refused (`E_CHECK_FAILED`, "broken at line N"); a broken journal is not extended. Lines written before
the chain are ignored when they come first and refused after it.

What this does **not** stop: whoever can write the Studio home can write a record and a correctly chained line for it,
or rewrite the last line and its record together (the re-review's R2, R3). `same-source`'s comparison of the pack's
verbatim files with the QA commit's tree (§2.2) catches a dirty build rewritten clean when its change is in data or text;
a change only in scripts or imported resources, with the manifest and its line rewritten, is not caught. Git (the
release commit, its diff, `docs/` as pushed), the audit log and the person who owns the home are the defence.

## 3. CI

`gamo-studio/tools/ci/ci.sh` runs the same steps locally and in `.github/workflows/gamo-studio.yml`:
- the unit tests;
- with `--release`, the release gates on the reference: build from the clean commit, verify (with Chromium), QA, a
  rollback rehearsal, `release.verify`.

Every Godot `ci.sh` starts (the unit tests' and Studio's) gets XDG data, config and cache folders inside the CI home,
with the export templates linked in read-only; a home `ci.sh` made itself is removed at the end (made writable first).
The workflow runs on pull requests that touch `gamo-studio/` and by hand, with `permissions: contents: read`; it does not
run on every push to `main`, and it builds no game and deploys nothing. The games keep their own workflows. **It has not
run on GitHub yet** (0 runs on 2026-12-26; an external action left to the owner). The evidence is a local run of `ci.sh`, and the last one on record is of Step 26 (`step26fix2/ci-release.log`).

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
  settle window is a wall-clock measure; what it asks of a game is that its canvas changes in the window's second half
  or after the poke, which a game slowed by load still does. What it cannot tell apart: a game frozen behind a shader
  that animates by itself (the canvas changes while the tree is paused) passes; a game whose first screen is still and
  answers neither a tap, the arrow keys, Space nor Enter fails, and must animate something or answer one of them.
  Measured on this host (2026-12-16, load 27–31): the reference, Windup, Corn (landscape), Momonium and Motorio change by
  themselves; `nowhere` is still until an arrow key is held and passes by input; Corn's portrait "rotate" card is still
  and is why its phone is held landscape (`~/Workspace/gamo-studio-artifacts/step26fix2/probes/measure-canvas.out`,
  `check-pages.out`).

## 5. The acceptance

`tools/acceptance/release-e2e.mjs` runs from a clean clone (a detached worktree of HEAD, its own home; every Godot it
starts outside Studio in scratch HOME/XDG folders; the scratch removed at the end, made writable first). It checks:
- inspect (a nested project deployed by its own script) and the matrix;
- two builds reproducible; verified on desktop and mobile with the engine started (its WebAssembly instantiated), the
  canvas still changing in the second half of the settle window, and no error;
- a passed, release-eligible QA gate, a rollback rehearsal, and `release.verify` with every gate passed and not released
  because the reference is not public; without a QA run it blocks at `qa-gate` alone;
- a verification with `browser: false` blocked at `build-verified` alone (F3);
- with the seeded defect uncommitted: the default build is the clean commit; `include_dirty` makes a build recorded
  dirty, which verifies in the browser and is blocked at `same-commit` and `same-source` alone (F1);
- the version plan: a minor bump refused without the owner's recorded request, `owner_asked` alone too;
- a seeded failing commit: its gate fails, its release is blocked naming `qa-gate`; a passing gate of another commit
  does not stand for it;
- the rollback rehearsal restoring byte for byte, the candidate as built;
- seeded commits whose game quits in `_ready`, pauses its tree once `_ready` is done, hangs its main thread four seconds
  after it starts, and errs three seconds after it starts: each fails the browser check on both viewports for its own
  reason — it stopped (still canvas, the engine's loop still asking for frames), it stopped responding (the check
  returns), the late error (F4, N2);
- Quadrillion Corn: its `?qa=fixture` bridge found behind `DEV_BRIDGE` and judged by Defs.gd's own rule, built from the
  clean commit and verified in the browser (every other check passing), `release.verify` naming `bridges`; a seeded
  commit flipping `DEV_BRIDGE` flips the verdict (F2); every game's bridges saved (`bridges.json`);
- `deploy-web.sh windup` in the scratch clone, then `release.check-deployed`: the pack, version, page, runner, loader,
  engine and every page are the verified build's and it runs in Chromium, and it is refused only at `release-verified`,
  because `release.verify` blocked Windup (N5); the re-review's p9 — an uncommitted export preset adding a script that
  sets `WINDUP_E2E` from the address — failing the page, the runner and the bridges with the pack unchanged (N3); a
  deploy of a changed game folder failing it and naming the file (F8);
- the independent builds as in §4, and the person's own Godot user folders of those projects untouched (F13);
- `deploy-web.sh`, `kept-dirs.mjs` and `to-docs.mjs` unchanged since before Steps 20–26; the site's discovery holding
  every top-level game and nothing of Studio; no Studio game in the catalogue or among the deployed folders; the
  repository's own `docs/` unwritten.

Result: `~/Workspace/gamo-studio-artifacts/step26fix2/` (the re-review's corrections, 2026-12-16), and again whole on `2cafa97f`, 42/42 (`tip4/release-e2e.log`, 2026-12-24).
