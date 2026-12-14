# Step 04 — independent review and resolution

A fresh agent context (same model family; launched by the designer's session; it did not write the
code) reviewed commit `52ea2dc8` from its own clean checkout: bootstrap, unit 62/62, integration
5/5, the CLI by hand, 14 probes, 18 code mutations and 4 coverage mutations. Archive:
`~/Workspace/gamo-studio-artifacts/step04/review/` (verified copy). Verdict: **"met after listed
non-blocking corrections"** — BLOCKER 0, HIGH 4, MEDIUM 8, LOW 12. All are resolved below; the
fixes landed after the Step 05 and 06 commits (they touch the same files), each with a test in
`tests/unit/review04.test.mjs` unless noted.

## Resolution

| Finding | Fix |
|---|---|
| H1 one valid-looking manifest takes Studio down | a game's commands are registered into a scratch registry first; any failure registers none and is reported as `manifest_error`; the manifest's input is closed AFTER its own keys; the manifest contract now pins command ids, semver `adapter_version`, required `summary`/`examples`, closed command items (12 bad manifests tested; the registry keeps answering) |
| H2 coverage could not catch a front-end action | the import-graph test also sees `export … from` and dynamic `import()`; a front-end scan refuses dynamic import, re-export, `require`, built-ins beyond `node:fs`/`node:path`/`node:crypto`, and any file write except the documented command log and `--output`; `--version` is now the registry command `studio.version`; every recognised argv form ends in an envelope of a registered command |
| H3 numbers changed silently | CLI flags use strict grammars (decimal, safe, finite, no underflow; blank is never a number); `parseWire` refuses any integer-valued unsafe number whatever its spelling and underflow to 0; `invoke` wire-checks the input first (client errors are `E_SCHEMA`, not `E_INTERNAL`) |
| H4 fixture/authoring game commands below their class | the manifest contract ties `level` to `side_effect` (fixture → fixture, authoring → authoring, read → read, action/gesture → input or control) |
| M1 lint loopholes | input must be `type: object`; every input object closed, a typed map, or `x-open: "<reason>"`; every input property typed; `$ref`/`$defs`/`patternProperties` forbidden; numeric enums and consts need units |
| M2 cancel and timeout | after a cancel the registry waits up to 5 s for the handler and reports `handler_stopped` as observed; a pre-aborted signal is honoured; a run past the timeout (synchronous work) is kept and reported as a warning; warnings survive into failures |
| M3 renderer never filled | every envelope carries `env.renderer`: `none` without a runtime, `<display server>/<driver>` for session commands (integration-tested on a real session) |
| M4 nested calls escaped the ceiling | handlers get a read-only registry view and an `invoke` bound to the caller's ceiling, depth ≤ 4 |
| M5 CLI outcomes without an envelope | aliases via `Object.hasOwn`; a missing value, a non-object `--json`, a value given twice are `E_SCHEMA` envelopes |
| M6 weak descriptors | the envelope contract requires `id` = `sha256:<hex>`, a run id, a media type and a relative path without `..`; `invoke` checks the id matches the hash and the run matches the envelope; artifacts are written `O_EXCL` and made read-only |
| M7 idempotency undefined | every non-read command states `idempotent` (registration rule); retry rule in the ADR-0004 addendum |
| M8 error lists not enforced | a handler code that is neither declared nor registry-level becomes `E_INTERNAL` with the original in `details`; every Studio command example fails only with declared or registry-level codes (test) |
| L1 unpinned rules | separate tests for each authoring rule, the exact exit-code table, write-once, game ≠ folder, error-code list = envelope enum |
| L2 relaxed strict mode | the contracts compile with `strictRequired: true` in a test |
| L3 envelopes that could still throw | cyclic results and unserialisable details give a valid envelope |
| L4 invalid fallback envelope | a bad `request_id` is replaced (with a warning); the fallback is valid by construction |
| L5 run id / write-once code | `run.create` names its run in the envelope; write-once is `E_PATH` |
| L6 documents | ARCHITECTURE §3.1 and §5 and ADR-0004 corrected (front ends import gateway, registry, core; the side-effect class is the permission tier, no `permission` field); `artifacts` kinds declared |
| L7 version-check order | the client version is checked before the command lookup; `compatible()` names which version is malformed |
| L8 replay-header quantum shape | the replay header copies the manifest's `{unit, value: {num, den}}` (test compares them) |
| L9 privileged grants | `session.json` records the caller's ceiling and fixture knobs; the CLI command log records every `--allow` |
| L10 orphan adapters; `requires` never satisfiable | `capabilities.get` lists `orphan_adapters`; the registry checks `requires` against Studio's own capabilities when the caller names none |
| L11 positional overrides a flag | a value given twice is refused |
| L12 thin export | `registry.export` adds exit codes, side-effect classes, default ceiling, compatibility policy and the envelope schema |

## Review report (unedited; SHA-256 `1793730e6087869377204ba4eb9b8db59ae3746020459237580b1b6ebbe100f6`)

# Independent review: GAMO Studio Step 04 (#200), commit 52ea2dc8

Reviewer: fresh agent context. I did not write this code. Review date: 2026-12-14 (UTC).
Reviewed: the committed tree of `52ea2dc8` in a clean, detached worktree at
`/home/merti/Workspace/gamo-studio-review/step04/gamo`, created for this review and removed at
the end. I did not use the designer's worktree; its uncommitted Step 05 files were ignored. The
Step 04 diff is `3f3cecc2..52ea2dc8 -- gamo-studio`: 17 files, +566/−55.

## Verdict

**Met after listed non-blocking corrections.**

The three acceptance items hold on their primary paths, and I re-ran each myself:
- commands and game support are discovered from the registry;
- schema-invalid, unsupported, unauthorized and version-mismatched calls fail with stable codes;
- int64 strings round-trip at both limits, in-process and through the real CLI.

Every frozen exit-row item has its contract or test. The renderer is the one exception: it is a
schema field that nothing fills (M3).

Four HIGH findings must still be corrected. Each contradicts a rule that the Step 04 addendum or
TESTS.md states as already true, and in each case no test fails:

- **H1.** One adapter manifest that passes the manifest contract but breaks any registry rule
  crashes every `gstudio` command. That includes `registry.list` and `doctor`: exit 1, no
  envelope. The addendum says such a manifest "registers nothing and is reported".
- **H2.** The coverage checks pass when an action lives outside the registry. I showed three ways,
  each with the suites green. The addendum says "a GUI-only action cannot exist".
- **H3.** Numbers given as CLI `--key value` flags, and some `--json` spellings, are rounded or
  changed silently. TESTS.md defines T-REG-INT64's failure as "a value … is silently rounded".
  Separately, `--max-mb ''` on the destructive `run.clean` selects every run.
- **H4.** A game command's class comes only from the manifest's `side_effect`. A `level: fixture`
  or `level: authoring` command declared `side_effect: input` passes the default ceiling and skips
  the revision rules. ADAPTER_CONTRACT §3 says fixture commands are "separately permitted";
  THREAT_MODEL T-18 says they run "only under a fixture ceiling".

All four are latent: no real game is adopted yet, and there is no Editor or MCP. All four are
small fixes. For each, I expect the new test to be shown failing on `52ea2dc8` before the fix.

Counts: **BLOCKER 0 · HIGH 4 · MEDIUM 8 · LOW 12**.

## What I ran

Everything below lives under `/home/merti/Workspace/gamo-studio-review/step04`, with
`GAMO_STUDIO_HOME=…/step04/home`.

- **Load.** I recorded it before each heavy run (`logs/load_*.txt`, `uptime; free -m`). The load
  average stayed between 1.2 and 3.3. MemAvailable was about 15–16 GB. Swap was full the whole
  time (8186–8191 of 8191 MB), which is the host's state. I ran one heavy job at a time.
- **Checkout.** `git worktree add --detach …/step04/gamo 52ea2dc8`, then
  `gamo-studio/bootstrap.sh`. Exit 0; doctor passed (`logs/bootstrap.log`).
- **Unit suite.** `npm test`: **62/62 pass**, 4.8 s (`logs/unit.log`).
- **Integration suite.** `npm run test:integration`: **5/5 pass**, 16.9 s
  (`logs/integration.log`). It calls `gstudio doctor` through the changed CLI.
- **CLI by hand:**
  - `registry.list`, `capabilities.get` (11 discovered projects, none adopted), `registry.export`
    (11 definitions), `doctor`, `run.list`, `run.create`;
  - `workspace.snapshot`, twice into the same run: the second is refused as write-once, exit 5;
  - `probes/p3_cli.sh`: 29 argument edge cases.
- **Probes** (`probes/p*.mjs|sh`, outputs in `probes/*.out`):
  - lint loopholes (p1);
  - wire safety on every input path (p2, p10, p14);
  - CLI outcomes (p3, p12);
  - manifest handling in-process (p4) and through the real CLI (p5);
  - cancellation, timeout and nested ceilings (p6);
  - 18 mutations against the unit suite (p7);
  - coverage and import-graph mutations (p8);
  - strict compile with `strictRequired: true` (p9);
  - level versus side effect (p13).

  Every mutation was reverted. `git status` of the checkout was clean after each probe.

## Acceptance clauses and exit-row items

| Clause / exit-row item | Status | Evidence | Would a test fail if it broke? |
|---|---|---|---|
| Versioned registry; IDs, summaries, examples, schemas | MET | `definition.schema.json`; `REGISTRY_VERSION` 0.1.0; per-command semver; examples validated at registration | Yes (registry.test "refuses malformed…") |
| Capability requirements (`requires`) | PARTLY | Enforced in `invoke` (`E_UNSUPPORTED`), but nothing supplies `ctx.capabilities`: the CLI never passes it, and `requires` names are not checked against any declared capability (L10) | In-process only |
| Side-effect classes: read, input, authoring, fixture, destructive, release (+ capture, control) | MET for Studio commands; **NOT MET for game commands** | Default ceiling read/capture/input/control; `run.clean` → E_PERMISSION, exit 4. Game `level` is not tied to `side_effect` (H4) | Studio: yes (M11, E_PERMISSION cases). Game level: no |
| Permissions | PARTLY | The ceiling holds at the top-level call. A handler's nested `ctx.registry.invoke` picks its own ceiling (M4). `--allow` grants are not recorded (L9) | Top level: yes |
| Timeout / cancellation | PARTLY | The fields exist and the basic tests pass. A cancellable handler that ignores the signal is reported `E_CANCELLED` while it keeps working. A pre-aborted signal is ignored. A synchronous handler overruns its timeout and returns ok (M2) | Partly (M06/M07 mutations caught) |
| Idempotency / revision rules | PARTLY | Revision: lint requires `revisioned`, `expected_revision` and `E_REVISION` for authoring. Two of the three rules are untested (mutation M01 survives). Idempotency: optional and undeclared on every non-read command; no retry rule (M7) | Revision: partly. Idempotency: no |
| Stable error codes | MET (list); PARTLY (per command) | `ERROR_CODES` equals the envelope enum and every code has an exit code. Per-command `errors` lists are not enforced, and `capabilities.get` returns `E_UNSUPPORTED` without declaring it (M8) | List: yes. Per command: no |
| Validation, schema export, help, capabilities | MET (export thin) | `registry.describe`, `--help`, `registry.export`, `capabilities.get` work. Export has no envelope schema, exit codes, classes or compatibility policy (L12) | Yes (discovery test) |
| Reject unknown keys where appropriate | PARTLY | Top level and nested objects that list properties without `additionalProperties` are refused. Nested `additionalProperties: true`, property-less nested objects, `$ref`, `patternProperties`, and inputs without `type: object` all register; one accepts `42` as input (M1) | Partly (lint cases) |
| 64-bit counts as safe wire representations | MET for int64 strings; **PARTLY overall** | int64 at ±limits round-trips in-process and through the CLI; `-0`, overflow, leading zeros and JSON numbers are refused. `--key value` integers and `9007199254740993.0`/`1e16` in `--json` are silently rounded (H3) | int64: yes. Rounding paths: no |
| Explicit units | PARTLY | Lint enforces units on declared numbers. `$ref`, `patternProperties` and numeric `enum` escape it (M1). Open outputs (`doctor.checks`, `run.list.runs`) make the rule vacuous there | Yes for the plain case (M13) |
| Finite values | PARTLY | `parseWire` refuses `1e400`; outputs are wire-checked. In-process input is not checked: client-sent Infinity or unsafe values come back as `E_INTERNAL` "Studio defect", exit 10, not `E_SCHEMA` (H3) | Output side: yes (M10) |
| Artifact descriptors (hash, type, size, path, run) | PARTLY | `describeArtifact` produces good descriptors, and the envelope names the run. The envelope schema accepts `id` in any format, an optional unpatterned `run`, and a `path` of `../../../etc/passwd`. Files are 0664; `wx` is untested (mutation M05 survives) (M6) | Partly (M17, M18 caught) |
| Status/error envelope; compatibility policy | MET | Envelope schema; `compatible()` matrix; `E_VERSION` → exit 2 through the CLI | Yes (M12) |
| Coverage: every public action maps to a command; no GUI-only actions | **PARTLY** | Feature modules must export only `register` and be wired. Front ends are not covered: an inline CLI action, a dynamic `import()` and `export … from` all pass (H2) | No, for front-end actions |
| Acceptance: discover commands and game support from the registry | MET (with H1) | `capabilities.get`; the fixture manifest gives `game.demo.*`; real games are listed and not adopted | Yes (game-support test) |
| Acceptance: schema-invalid, unsupported and unauthorized fail clearly | MET (with M5) | E_SCHEMA/2, E_UNSUPPORTED/3, E_PERMISSION/4. Exceptions: `--allow bogus` gives no envelope; `--allow` with no value gives a stack trace; `gstudio constructor` gives E_INTERNAL/10 with an invalid envelope (M5) | Main cases yes; edge cases no |
| Acceptance: round-trip large ints, structured output and version-mismatch tests | MET | registry04 tests, re-run and mutation-checked (M11, M12, M14) | Yes |
| Exit row: strict schema compile | MET (L2) | Contracts and all definitions compile in strict mode. Only `run.clean`'s `anyOf`-required idiom needs `strictRequired: false` (p9) | Partly: the test uses the relaxed Ajv |
| Exit row: T-REG-INT64 incl. range and "-0" | MET | parseInt64, the envelope `tick`, protocol.echo and the CLI; mutation M14 caught | Yes |
| Exit row: T-ARCH-IMPORTS | MET for static imports (H2 for the loophole) | Control mutation (static `cli → workspace`) is caught; `import()` and `export … from` are not | Static only |
| Exit row: envelope carries run id and environment (load, memory, renderer) | PARTLY | `run` (when a handler names it; `run.create` does not, L5), `env.load` and `env.mem_available_mb` are present. `env.renderer` is an optional schema field that nothing fills and no test requires (M3) | Load/memory: yes. Renderer: schema presence only |
| Exit row: manifest has `hold_reasons`, `user_dirs`, `frame_loop_inventory`, rational quantum | MET | `studio-manifest.schema.json` `required` and `quantum.value {num, den}`; frozen-fields test | Yes (frozen-fields test) |
| Exit row: replay header requires engine, rational quantum, `launch`, `display` | MET (L8) | `replay-header.schema.json` `required`; quantum `{num, den, unit}` | Names only (L8) |

## Findings

### HIGH

**H1 — One schema-valid adapter manifest makes the whole Studio unavailable.**
- **Where:** `src/gateway/compose.mjs:56-69` (registration loop), with
  `contracts/studio-manifest.schema.json:161` (`commands.items` is open: no `id` pattern, no
  `additionalProperties: false`, and `adapter_version` is not semver).
- **The rule it breaks:** the ADR-0004 addendum (line 74) says "An invalid manifest registers
  nothing and is reported as `manifest_error`". `loadManifests` catches only manifest-contract
  failures. Every manifest that passes the contract goes to `reg.register`, which throws
  `TypeError` on any registry rule, and the throw escapes `buildRegistry`.
- **Shown in-process (p4):** 9 of 13 contract-valid manifests make `buildRegistry` throw:
  - a unit-less integer;
  - `adapter_version: "1.0"`;
  - a command id with a space;
  - a duplicate id;
  - `input.additionalProperties: true` (the spread at line 59 lets the manifest override the
    closing `false`, and the lint then throws);
  - a required input with no examples;
  - a summary longer than 200 characters;
  - `timeout_ms: 0`;
  - a unit-less output number.
- **Shown through the real CLI (p5):** I wrote `gamo-studio/adapters/motorio/studio.json` into my
  checkout with one unit-less integer. `gstudio registry.list`, `capabilities.get --game motorio`
  and `doctor` all printed a `TypeError` stack, exited 1 and wrote 0 bytes to stdout.
- **Test gap:** the only bad-manifest fixture (`adapters-bad/demo`) fails the contract itself, so
  the crash path is never exercised.
- **Fix:**
  - Register each game's commands into a scratch `Registry` first, or wrap each manifest in
    try/catch. On any error, register none of that game's commands and report the error as
    `manifest_error`.
  - Tighten the contract: command `id` `^[a-z][a-z0-9_]*$`, semver `adapter_version`, declared
    `summary`/`examples`/`timeout_ms`, and `additionalProperties: false` on command items.
  - Put `additionalProperties: false` after the spread.
  - Add one fixture per rule. Each must give `manifest_error` while `registry.list` still answers.

**H2 — The coverage checks cannot fail for a front-end action outside the registry.**
- **Where:** `tests/unit/imports.test.mjs:24` (the regex sees only static `import … from '.…'`),
  and the registry04 T-REG-COV test, which inspects only `src/features/*`.
- **The rule it breaks:** the issue asks for coverage checks "that every public Studio action maps
  to a command; no GUI-only actions". ARCHITECTURE §5 says "a test fails if any Studio action in
  any front end is not a registry command". The addendum (line 80) says a GUI-only action
  "cannot exist".
- **Shown (p8):** each of these mutations of `src/cli/main.mjs` left the relevant suites green:
  1. An inline `wipe-home` branch that `fs.rmSync`s `$GAMO_STUDIO_HOME/runs`. imports, registry04
     and registry: 21 pass, 0 fail. `node:fs` is a bare specifier and is never checked.
  2. `await import('../features/workspace/commands.mjs')`: 14 pass, 0 fail.
  3. `export { cleanRuns } from '../workspace/home.mjs'`, a forbidden layer: imports 1 pass.

  The control, a static `import … from '../workspace/home.mjs'`, is caught.
- **Already outside the registry:** `gstudio --version` (JSON that is not an envelope) and
  `help` are CLI actions with no command.
- **Fix:**
  - Scan front ends for `import(`, `export … from`, `require(` and node built-ins. Allow
    `node:process` only, or a short documented list.
  - Assert that `main()` has a single dispatch path into `registry.invoke`. For example, run the
    CLI on every argv form the parser recognises and require an envelope from a registered id.
  - Make `version` a registry command, or document it as a non-action.
  - Remove "cannot exist" from the addendum until a test backs it.

**H3 — CLI flags, and some `--json` spellings, change numbers silently. Client-caused bad values
are blamed on Studio.**
- **Flags.** `src/cli/main.mjs:16-24` (`coerce`) turns flag text into numbers with `Number()` and
  never applies the wire rules. Shown (p10):
  - `run.clean --keep-last 9007199254740993` → `keep_last: 9007199254740992`, exit 0;
  - `--keep-last 99999999999999999999` → `1e20`, accepted as an integer;
  - `--max-mb ''` and `--max-mb ' '` → `0`;
  - `--older-than-days ''` → `0`;
  - `--max-mb 0x10` → `16`;
  - `--max-mb 1e-400` → `0`;
  - `--keep-last -0` → negative zero.

  The empty-string case is dangerous: `run.clean --max-mb '' --dry-run --allow destructive` in a
  home with 3 runs reported **3 of 3 to remove**, exit 0. A mistake like an empty `$BUDGET` would
  delete every run.
- **`--json`.** `src/core/wirejson.mjs:17` refuses an unsafe integer only when its source text is
  `^-?\d+$`. Shown (p2, p14):
  - `9007199254740993.0`, `9.007199254740993e15`, `1e16` and `12345678901234567890.5` are all
    accepted and rounded;
  - `run.clean --json '{"max_mb":9007199254740993.0,"dry_run":true}'` exits 0 with the value
    rounded before the handler sees it;
  - `protocol.echo --json '{"counts":[],"value":1e16}'` gives `E_INTERNAL`, exit 10. The client's
    input is reported as a Studio defect.
- **In-process.** `invoke` never wire-checks its input. Infinity, `2**60` and BigInt in an open
  field reach the handler, and come back as `E_INTERNAL` (p2).
- **The rules this breaks:**
  - TESTS.md T-REG-INT64: "Fails when: a value changes on the wire or is silently rounded";
  - the addendum: "refuses an integer literal beyond ±(2^53−1) (instead of rounding it)";
  - the issue's "finite values".
- **Fix:**
  - Coerce flags with strict decimal grammars: integers `^-?(0|[1-9]\d*)$` and safe; numbers as a
    JSON number literal and finite; empty or whitespace refused.
  - In `parseWire`, refuse any `Number.isInteger(v) && !Number.isSafeInteger(v)`, whatever the
    spelling.
  - In `invoke`, run `assertWireSafe(input)` before validation and map failures to `E_SCHEMA`.
  - Add tests for the flag path, the `.0` and exponent spellings, and the in-process path.

**H4 — Fixture and authoring game commands can be registered below their class.**
- **Where:** `src/gateway/compose.mjs:60-66` registers `side_effect: c.side_effect` and applies
  the revision rules only when `side_effect === 'authoring'`. The manifest contract does not tie
  `level` to `side_effect`.
- **Shown (p13, p4):**
  - `{level: 'fixture', side_effect: 'input'}` registers as `input`, and a default-ceiling invoke
    returns `E_SESSION`. It passed the ceiling; it is only stopped because sessions don't exist
    yet.
  - `{level: 'authoring', side_effect: 'input'}` registers with `revisioned: false` and no
    `expected_revision`.
- **The rule it breaks:** ADAPTER_CONTRACT §3 ("`fixture` (state injection, separately
  permitted)") and THREAT_MODEL T-18 ("fixture commands only under a `fixture` ceiling"). It
  becomes exploitable as soon as Step 05/07 sessions exist.
- **Fix:** require the minimum class per level (fixture → fixture, authoring → authoring,
  read → read, action/gesture → input or above), in the contract or in `loadManifests`. Treat a
  mismatch as a `manifest_error`. Add a fixture for each direction.

### MEDIUM

**M1 — Lint loopholes for closed inputs and units.**
- **Where:** `src/registry/registry.mjs:54-73`.
- **Registers without complaint (p1):**
  - nested `additionalProperties: true`; the unknown keys `smuggled` and `deeper` were accepted
    on invoke;
  - nested objects with no `properties`;
  - `$ref`/`$defs`, both open objects and unit-less numbers;
  - `patternProperties` numbers;
  - numeric `enum`;
  - inputs with no `type` or a non-object `type`; `invoke('x.y', 42)` returns ok.
- **The rule it breaks:** the addendum says "the input is a closed object at every level that
  lists properties" and "every number … carries a unit". The top-level rule (line 66) applies
  only when `type === 'object'` is written.
- **Fix:** require `input.type === 'object'`. Treat any `additionalProperties !== false` as open
  unless the definition carries an explicit annotation (e.g. `x-open: "<reason>"`). Forbid `$ref`
  and `patternProperties` in definitions, or resolve them. Check numeric `enum`/`const`.

**M2 — Cancellation and timeout don't do what the addendum says.**
- **Where:** `registry.mjs:139-150`.
- **Shown (p6):**
  - A `cancellable: true` handler that ignores the signal got `E_CANCELLED` 22 ms after the
    cancel. Its file was written about 180 ms later, which contradicts "a command is never
    reported cancelled while its work goes on". `details.handler_stopped: 'signalled'` only
    hints at this.
  - A signal already aborted before `invoke` is ignored. There is no cancel, and no "cancel
    refused" warning.
  - A synchronous handler running 400 ms with `timeout_ms: 100` returns `ok: true`, wall
    400 ms. "A timeout always ends the wait" does not hold, because a timer cannot pre-empt
    synchronous work.
  - A refused cancel followed by a failure loses the warning.
- **Fix:**
  - After abort, wait a bounded grace for the handler to settle. Report
    `handler_stopped: true | false` from what was observed.
  - Check `ctx.signal.aborted` on entry.
  - After a handler returns, compare its wall time to `timeout_ms` and report the overrun, or
    state the limitation in the ADR.
  - Carry warnings into failure envelopes.

**M3 — Exit-row "renderer" is only a schema field.**
- **Where:** `envelope.schema.json:129` declares an optional `env.renderer`. `envSnapshot()`
  never sets it.
- **Test gap:** the frozen-fields test asserts only that the property exists. Mutation M08 is
  caught by that one test and by nothing else.
- **The deferral is not recorded where the criterion lives:** the addendum's "Not yet" (line 81)
  moves it to Step 05, but ROADMAP §2 row 04 and DECISIONS are unchanged.
- **Fix:** either record the deferral in ROADMAP/DECISIONS with owner approval, or fill it now
  (for example `renderer: "none"` for commands without a runtime). Add a test that a
  runtime-bound command must fill it, so Step 05 cannot omit it.

**M4 — Nested invocations escape the caller's ceiling; no call-depth guard.**
- **Where:** handlers get `ctx.registry` (`registry.mjs:144`), the raw registry, whose `invoke`
  takes any ceiling.
- **Shown (p6 f):** a caller with ceiling `['read']` invoked a `read` command whose handler ran a
  `destructive` command with `ceiling: SIDE_EFFECTS`. Result: outer ok, inner ok,
  `destroyed = true`.
- **The rule it breaks:** ARCHITECTURE §3.1 says features call each other "by command … through
  the dispatcher in its context". ROADMAP §2 (lines 107-108) lists a "call-depth guard spec" for
  Step 04, and none exists.
- **Fix:** give handlers a dispatcher bound to `min(caller ceiling, …)` with a depth counter, and
  write the spec in ADR-0004.

**M5 — CLI outcomes that are not one envelope on stdout.**
- **Where:** `src/cli/main.mjs:28,36-38,73`.
- **Shown (p3, p12):**
  - `--allow bogus`: stderr only, exit 2.
  - `--allow` with no value: `TypeError` stack, exit 1.
  - `--registry-version` with no value: the check is silently skipped, exit 0.
  - `--json 5` and `--json null`: silently `{}`, exit 0.
  - `gstudio constructor`, `toString`, `hasOwnProperty`, `__proto__`: `ALIASES[first]` resolves
    through the prototype. The result is `E_INTERNAL`, exit 10, with an envelope that has no
    `command` (invalid).
- **The rule it breaks:** TESTS.md says "every CLI outcome … is one JSON envelope on stdout".
- **Fix:** use `Object.hasOwn(ALIASES, first)`; give every flag that takes a value a usage
  envelope (`E_SCHEMA`) when the value is missing or invalid; require that `--json` is an object.

**M6 — The artifact descriptor contract is weak.**
- **Where:** in `envelope.schema.json` `$defs/artifact`:
  - `id` has no pattern;
  - `run` is optional and unpatterned;
  - `media_type` is optional;
  - `path` has no pattern.
- **Shown (p2):** a handler returned `{id: 'whatever', path: '../../../etc/passwd',
  run: 'not-a-run'}` and the envelope accepted it.
- **Artifact files:** they are written 0664, nothing verifies them on read (no reader exists
  yet), and the `wx` flag is untested (mutation M05 survives, because `existsSync` does the work).
- **The rule it breaks:** the issue asks for descriptors with "hash, type, size, path, run".
- **Fix:**
  - `id` pattern `^sha256:[0-9a-f]{64}$`; require `run` (RUN_ID pattern) and `media_type`; give
    `path` a relative, no-`..` pattern.
  - In `invoke`, check `id === 'sha256:' + sha256` and `run === envelope.run`.
  - Consider making artifacts read-only.

**M7 — Idempotency is undefined.**
- `idempotent` is optional. No command that changes anything declares it: `run.create`,
  `run.clean` and `workspace.snapshot` all omit it.
- No rule says what a client may retry. Timeouts leave the handler running (M2), so a retry
  after `E_TIMEOUT` is the common case.
- **Fix:** require `idempotent` on every command that is not `read`, and define retry and dedupe
  (for example by `request_id`) in the addendum.

**M8 — Per-command error lists are declared but not enforced, and one is already wrong.**
- `capabilities.get` returns `E_UNSUPPORTED` (`compose.mjs:41`; the registry04 test relies on
  it) but declares no `errors`.
- A handler can throw any code its definition does not list. p1 showed `E_RUNTIME` with
  `errors: []`.
- **Fix:** in `invoke`, refuse undeclared handler codes. Use `E_INTERNAL` with the original code
  in `details`, after a union with the registry-level codes. Fix `capabilities.get`.

### LOW

- **L1 — Addendum rules that no test pins (p7 mutations that survive):**
  - the authoring rules for `expected_revision` and `E_REVISION` (M01; the test regex matches
    only "revisioned");
  - the exit codes for `E_CANCELLED`, `E_REVISION`, `E_PATH`, `E_TICK_PAST` and
    `E_CLOCK_OVERRUN` (M02–M04; only the key's presence is checked);
  - `wx` (M05);
  - the manifest `game` ≠ folder check (M16);
  - the `ERROR_CODES` and envelope-enum equality (equal today; nothing ties them).
- **L2 — "Strict schema compile" uses `strictRequired: false`.**
  - The contracts now pass fully strict mode (p9); only `run.clean`'s `anyOf`/`required` idiom
    needs the relaxation.
  - The contracts test compiles with the relaxed Ajv, so a contract that regains the C-26
    `strictRequired` defect would pass.
  - Fix: compile the contracts with `strictRequired: true` in the test.
- **L3 — Values that can still break the "always an envelope" promise.**
  - A cyclic handler result makes `invoke` throw `RangeError` (p2). It "never throws".
  - Error `details` are not wire-checked: a BigInt makes `JSON.stringify` of the envelope throw
    in the CLI, and Infinity becomes `null`.
- **L4 — The invalid-envelope fallback (`registry.mjs:118`) is itself invalid.** It is not
  validated. With a 200-character request id, the handler ran and the returned `E_INTERNAL`
  envelope was invalid (p6 e).
- **L5 — Run ids and error codes:**
  - `run.create`'s envelope does not name the run it created; it is only in `result.id`.
  - `workspace.snapshot` reports "artifact exists (write-once)" as `E_SESSION`, exit 5.
- **L6 — Documents that disagree with the code:**
  - ARCHITECTURE §3.1 says front ends "import gateway only"; the test and the addendum allow
    `core` and `registry`.
  - ARCHITECTURE §5 and ADR-0004 list a `permission` field that the definition schema forbids.
  - `workspace.snapshot` does not declare the artifact kinds it produces (`artifacts`).
  - `gamo-studio/Progress.md` still says "Next: Step 03" (root AGENTS.md asks for it to be
    updated after each feature).
- **L7 — Version-check order:**
  - The version check runs after the command lookup, so a client with a mismatched version gets
    `E_UNKNOWN_COMMAND` instead of `E_VERSION` (p3).
  - `compatible()` names the client version when the registry version is malformed.
- **L8 — The replay header's quantum has a different shape from the manifest's.** It is
  `{num, den, unit}`, while the manifest has `{unit, value: {num, den}}`, although it is described
  as "copied". The frozen-fields test checks only the `required` names, so a float quantum would
  pass.
- **L9 — Privileged grants are not recorded.** `--allow destructive` and the other privileged
  grants are written nowhere. ARCHITECTURE §8 says they "are recorded in the run manifest"; this
  may belong to Step 05, but `run.clean` exists now.
- **L10 — Missing reports:**
  - An `adapters/<id>` folder whose id is not a discovered project is ignored silently.
  - Nothing produces `ctx.capabilities`, so a command with `requires` would always be
    `E_UNSUPPORTED` from the CLI.
- **L11 — A positional silently overrides a flag:** `registry.describe --id run.clean
  registry.list` describes `registry.list`.
- **L12 — `registry.export` is thin.** It holds definitions, error codes and the version. It does
  not hold the envelope schema, the exit codes, the side-effect classes, the default ceiling or
  the compatibility policy that a client needs.

## Mutation summary (p7, p8)

| Mutation | Suite result |
|---|---|
| M01 authoring `expected_revision`/`E_REVISION` rules removed | **survives** |
| M02–M04 exit codes for E_CANCELLED / E_PATH, E_TICK_PAST / E_CLOCK_OVERRUN changed | **survive** |
| M05 `wx` removed | **survives** (redundant with `existsSync`) |
| M06 timeout always reports `signalled`; M07 cancel aborts non-cancellable commands | caught (1 test each) |
| M08 `env.renderer` removed from schema | caught by 1 test (the frozen-fields presence check). The first run also showed a contracts-test failure; that came from my harness's backup file inside `contracts/`. Re-run with the backup elsewhere: 61 pass, 1 fail (see the note at the end of `p7_mutate.out`) |
| M10 no output wire check; M11 input never validated; M12 no E_VERSION check | caught |
| M13 no unit lint; M14 no unsafe-integer refusal; M15 E_UNSUPPORTED → E_SCHEMA | caught |
| M16 manifest `game` ≠ folder accepted | **survives** |
| M17 run not attached to envelope; M18 artifact id without `sha256:` | caught |
| p8 (1) inline CLI action via `node:fs`; (2) dynamic `import()` of a feature; (3) `export … from` a forbidden layer | **survive** (control static import: caught) |

(M09 made the code stricter, so its survival is expected. It is listed in `probes/p7_mutate.out`
for completeness.)

## Files kept

- `probes/`: every probe script with its output. The `tmp-*` folders were removed.
- `logs/`: bootstrap, unit and integration logs, and the load snapshots.
- `home/`: the Studio home used by the CLI runs, including the
  `snapshot-20261214T154052765Z-932949` run.
- `SHA256SUMS`: hashes of `REVIEW.md`, `probes/*` and `logs/*`.

The review worktree `step04/gamo` was removed with `git worktree remove --force` at the end.
