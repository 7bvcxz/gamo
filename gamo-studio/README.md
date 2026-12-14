# GAMO Studio

An AI-native development, authoring, simulation, testing and QA platform for the games in this
repository. Everything Studio owns lives in this folder.

**Status: Step 00 (audit and baseline). No runtime, CLI or SDK exists yet.** What is here today is
the evidence the design will be derived from, and the measurement tools that produced it.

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
```
