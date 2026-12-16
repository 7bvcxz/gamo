# GAMO Studio — Build, CI and release gates (normative, Step 26)

Studio **builds, verifies and gates** a release. It **never deploys**. A deploy is the root rules' own (`AGENTS.md`):
- bump the patch version;
- `./deploy-web.sh <game>`;
- commit the game and `docs/` paths and push `main`;
- check the public URL.

A person, or a session the owner authorized for it, does that after `release.verify` says the gates passed. Nothing in
Studio writes `docs/`, registers anything with HeyDive, or spends money.

## 1. Builds

`build.export {project, commit?, include_dirty?, preset?}` makes a build in the Studio home (`runs/build-…/`), never in
the game folder:
- a session copy of the commit, **clean by default** (what a clean clone builds; `include_dirty` is the exception, and
  marks the build dirty);
- imported and exported with Studio's pinned engine and templates.

The build's **manifest** (`artifacts/build.json`, read-only, recorded in `builds/<project>/builds.jsonl`) holds:
- **inputs:** the commit, dirty or not, the source tree sha256, the engine binary sha256, the templates' sha256, the
  preset and the game version;
- **outputs:** every exported file with its sha256 and size;
- **the pack:** files, sha256, anything of Studio in it;
- the game's **fixture hooks**: scripts that read a Studio or fixture environment variable, inert where no environment
  is set (a browser).

A manifest that is not the recorded one is refused (`E_CHECK_FAILED`).

`build.verify {project, build}` checks:
- the outputs against the manifest;
- the pack: nothing of Studio (`gamo-studio`, `studio/runner`, `adapter.gd`), no `res://tests/`;
- the fixture hooks and their gate;
- the version;
- the build in **Chromium over local HTTP with no special headers** (what GitHub Pages serves), on a desktop viewport
  and on **mobile emulation** (Pixel 7): the canvas must be drawn (more than four colours) and there must be no console
  error and no page error. Screenshots are kept.

Each verification is sealed and logged.

`build.compare {a, b}`: the same inputs should give the same outputs, and every differing file is named.
`build.matrix`: every game's engine version, Web preset and its thread support, the local engine and templates, a
Studio adapter, public or not, deployed or not.

## 2. Release

- **`release.plan`**: the version policy and what a release would take: the gates, the rollback and the deploy steps.
  The policy is the root rules': patch `+0.0.1`; `minor`/`major` only with `owner_asked`, else `E_SCHEMA`.
- **`release.verify {project, build, qa_run}`**: these gates, each `ok` or not:
  - **build-verified:** the build's last verification passed;
  - **pack-clean:** nothing of Studio in the pack;
  - **qa-gate:** the named QA run passed every check it selected;
  - **same-commit:** that QA run judged the build's commit, clean (`release_eligible`), and the build is not dirty.

  **Any failing gate is `E_CHECK_FAILED`** (exit 1): the release is blocked. A project that is not public passes its
  gates and is still not released (`ready: false`, `blocked_by: ["public"]`).
- **`release.rehearse {project, build, current?}`**, in an isolated copy:
  1. save what is deployed now (`docs/<game>/`, or for the reference a build that stands for it), hashed: the
     **rollback artifact**;
  2. put the candidate in its place;
  3. roll back from the artifact;
  4. prove the result byte-identical.

  `docs/` is never written.

**Public** means a top-level folder of the repository with a `project.godot`: the definition `deploy-web.sh` and the
site's `kept-dirs.mjs` use. Studio's reference and nested experiments are never public, and never in the game
catalogue. Studio has no `project.godot` at its top.

## 3. CI

`gamo-studio/tools/ci/ci.sh` runs the same steps locally and in `.github/workflows/gamo-studio.yml`:
- the unit tests;
- with `--release`, the release gates on the reference: build from the clean commit, verify, QA, `release.verify`.

The workflow runs on pull requests that touch `gamo-studio/` and by hand; it does not run on every push to `main`, and
it builds no game and deploys nothing. The games keep their own workflows.

## 4. Reproducibility, and its limits

Measured on this host (Linux, Godot 4.7.stable.official.5b4e0cb0f, the pinned web templates):
- Two builds of the same clean commit are byte-identical, every output (`build.compare`).
- An independent build with the plain engine and no Studio service, exporting the game folder in place as
  `deploy-web.sh` does, holds the same files in its pack, byte for byte and in the same order. Its pack hash differs:
  the folder still has its export-excluded `tests/` when it is imported. Without the export-excluded files, as Studio's
  session copy has it, the plain build is byte-identical to Studio's.
- **Not claimed:**
  - Identity across engine builds or template builds (the manifest records both, so a difference is attributable).
  - Identity across operating systems or file systems.
  - Identity for scenes without fixed ids: Godot 4.7 writes random node ids into hand-written `.tscn` files without
    `unique_id` on each fresh export (the momonium lesson, AGENTS.md 2026-10-25).
- The browser check uses Studio's pinned Chromium with SwiftShader. A real phone and real GPUs are not claimed.

## 5. The acceptance

`tools/acceptance/release-e2e.mjs` runs from a clean clone (a detached worktree of HEAD, its own home). Result:
23/23 (`~/Workspace/gamo-studio-artifacts/step26/e2e-3/`). It checks:
- inspect and the matrix;
- two builds reproducible;
- verified on desktop and mobile;
- a passed, release-eligible QA gate, and `release.verify` with every gate passed and not released because the
  reference is not public; without a QA run it blocks;
- the version plan, with a minor bump refused without the owner;
- a seeded failing commit (level 1 priced 4, local to the clone): its gate fails, and its release is blocked naming
  `qa-gate`. A passing gate of another commit does not stand for it;
- the rollback rehearsal restoring byte for byte;
- the independent builds as in §4;
- `deploy-web.sh`, `kept-dirs.mjs` and `to-docs.mjs` unchanged since before Steps 20–26; the site's discovery holding
  every top-level game and nothing of Studio; no Studio game in the catalogue or among the deployed folders.
