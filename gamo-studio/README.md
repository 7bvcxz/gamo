# GAMO Studio

An AI-native development, authoring, simulation, testing and QA platform for the games in this
repository. Everything Studio owns lives in this folder.

**Status: Steps 03–06.** Audit and baselines (Step 00), the frozen architecture and ADRs
(Steps 01–02), the workspace (Step 03: pinned toolchain, `doctor`, discovery with the repository's
deploy invariants, isolated runs and session copies with build identity), the typed command
registry (Step 04), and the gateway (Step 05): runtime sessions of a project started from a
session copy with the SDK runner, jobs with progress, wait and cancel, verified artifacts, and a
daemon for sessions that outlive one command; and the complete CLI (Step 06: generated help and
`architecture/COMMANDS.md`, batches, replayable command logs, dry runs, Ctrl-C cancellation). No clock control, adapters or Web sessions yet
(Steps 07–09).

Platform: Linux is the only tested platform (process-group kill, `/proc` lease liveness and
`statfs` are Linux-specific; `doctor` warns elsewhere). Paths inside Studio use `node:path`;
project ids and inventory paths are repository-relative with `/`.

## Quick start

```bash
gamo-studio/bootstrap.sh            # npm ci from the lockfile, then `gstudio doctor` (exit code = verdict)
gamo-studio/bootstrap.sh --install-browsers   # if doctor reports the Playwright browsers missing
gamo-studio/bin/gstudio --version
gamo-studio/bin/gstudio help                                # every command; `gstudio help <command>` for one
gamo-studio/bin/gstudio inventory --invariants
gamo-studio/bin/gstudio run.create --kind qa ; gamo-studio/bin/gstudio run.list
gamo-studio/bin/gstudio run.clean --keep-last 20 --allow destructive
gamo-studio/bin/gstudio daemon.start                       # sessions and jobs live in the daemon
gamo-studio/bin/gstudio session.start --project gamo-studio-reference-sandbox --runtime native-rendered --stream
gamo-studio/bin/gstudio session.ping <session> --count 100
gamo-studio/bin/gstudio capture.frame <session>            # PNG artifact, hash-verified
gamo-studio/bin/gstudio artifact.get --run <session> --path <artifacts/frames/…png>
gamo-studio/bin/gstudio session.stop <session> ; gamo-studio/bin/gstudio daemon.stop
gamo-studio/bin/gstudio batch steps.ndjson --fail-policy continue   # or replay $GAMO_STUDIO_HOME/logs/commands.ndjson
npm --prefix gamo-studio test                 # unit tests
npm --prefix gamo-studio run test:integration # real Godot + browser, on this machine
```

On this host set `GAMO_STUDIO_HOME` to a folder on `~/Workspace` (the large disk); runs, private
data homes and artifacts go there.

## Rules of this folder

1. **No `project.godot` at `gamo-studio/project.godot`, ever.** `deploy-web.sh` and the site build
   treat a top-level folder holding that file as a game. While that file does not exist, Godot
   projects anywhere below this folder are invisible to both. Studio-owned projects (reference
   game, fixtures) still go at depth 3, `gamo-studio/<group>/<name>/project.godot`, as a margin:
   the site build's keep list also looks one level below a game, so depth 2 would start to
   matter the day rule 1 were broken.
2. Studio writes nothing into `docs/`, `web/public/` or any game folder unless a step issue says
   so and the game's own checks still pass.
3. Every run that starts a game uses a private `XDG_DATA_HOME`/`XDG_CONFIG_HOME`, so no real
   `user://` save or settings file is touched, and checks the real folders afterwards (Corn's is
   `~/.local/share/quadrillion-corn/`, the others `~/.local/share/godot/app_userdata/<name>/`).
4. Bulk artifacts (logs, frames, video) stay outside the repository; documents cite their path
   and SHA-256. Only small, reviewable evidence is committed.
5. Root `AGENTS.md` applies. The step issues (#196–#228) and `architecture/ROADMAP.md` define
   order and gates.

## Layout

```
gamo-studio/
  README.md            this file
  Progress.md          what each step did, how it was verified, what is next
  TESTS.md             every Studio check: what it protects, how to run it
  architecture/
    SUMMARY_KO.md      Korean executive summary
    ROADMAP.md         33 steps, dependencies, gates, measurable goals
    AUDIT.md           repository audit (synthesis) -> audit/*.md per game
    BASELINES.md       per-game commit, build, runtime and test baseline
    CAPABILITY_MATRIX.md
    LESSONS.md         what the repository's defect history requires of Studio
    RISKS.md           risk register
    audit/             per-game evidence appendices (file:line)
    baseline-data/     measured outputs of the tools below
    REVIEW_STEP00.md   the review of Step 00 by a separate agent context, and how each finding was resolved
  tools/audit/         baseline.sh, export_baseline.sh, census.sh, web_smoke.mjs, two selftests
  bin/gstudio          CLI entry: every invocation is a registry command (doctor, inventory, run.*, registry.*)
  bootstrap.sh         one-command setup
  package.json, package-lock.json, toolchain.json   pinned Node deps and the machine pins doctor checks
  src/core/            paths (allowlist), canonical JSON + sha256, run ids, process control
  src/workspace/       discovery, invariants, doctor, studio home and runs, session copies
  src/runtime/         Godot invocations, loopback web server, browser launch
  reference/sandbox/   reference project (depth 3; grows into the Step 07 vertical slice)
  src/registry/, src/features/, src/gateway/, src/cli/   typed registry, its commands, gateway and daemon (Steps 04–05)
  src/protocol/, src/runtime/native.mjs, sdk/godot/studio/runner.gd   the runner link (Step 05)
  bin/gstudio-daemon   the gateway daemon (started by `gstudio daemon.start`)
  tests/unit/, tests/integration/, tests/helpers/
  tools/acceptance/    clean_checkout.sh (Step 03 acceptance from a clean checkout), realdirs.mjs
```
