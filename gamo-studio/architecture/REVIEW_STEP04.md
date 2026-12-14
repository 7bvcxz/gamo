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

## Delta re-check of the fixes (same reviewer; unedited, SHA-256 `f601a67eafde2735ab620a9a0c9cd7772cc52fdf3c9892f2b41b7b35a2e270ac`)

Verdict: **"met after listed non-blocking corrections"** — 17 resolved, 6 partly, 1 resolved-but-wrong,
none unresolved; no BLOCKER or HIGH left. Archive: `~/Workspace/gamo-studio-artifacts/step04/delta/`.
Corrections (unit 103 and integration 34 pass after them):

| Item | Correction |
|---|---|
| D1 (H2 partly): the front-end scan matched text | all CLI file access moved into `src/cli/io.mjs` (five named functions: read a batch file, append the command log, append the grant log, write a hash-verified `--output`, read a local artifact); no other CLI file may import a built-in or name the file system; io.mjs may call only `readFileSync`, `appendFileSync`, `mkdirSync`, `writeFileSync` (test) |
| D2 (M2 wrong): a finished result was thrown away on cancel | after a cancel the registry waits for the handler: a finished result is kept (warning "cancel arrived after …"), a cooperative stop is `E_CANCELLED` with `handler_stopped: true`, a handler still running after 5 s is `E_CANCELLED` with `handler_stopped: false` |
| CLI-built envelopes without `env.renderer` | `renderer: "none"` |
| empty `anyOf`/`oneOf` branches, `prefixItems`, blank `x-open` | `anyOf`/`oneOf` only at the top of an input with required-only branches; `prefixItems`, `unevaluated*`, `dependentSchemas` forbidden; `x-open` needs an 8+ character reason |
| a second `--json` or `--json` after a flag overrode silently | a key given twice is `E_SCHEMA` in every order |
| `--no-log` dropped privileged grants | every privileged `--allow` is appended to `logs/grants.ndjson` regardless; if it cannot be written the command does not run |
| `read` commands could call `control` commands; negative depth | nested calls are capped by the caller's command class (read → read; capture → read, capture) and the caller's ceiling; depth is clamped to ≥ 0 |
| the level rule is exact, not a minimum | ADR-0004 Addendum 2 now says "fixes the side effect" (exact), as implemented |
| stale documents | ADR-0004 addenda updated; DECISIONS wording corrected; TESTS.md rows for `review04`; the test header no longer cites evidence that does not exist; Progress.md entries |

# Delta re-check: GAMO Studio Step 04 review findings at e2f7c464

Reviewer: the same reviewer as `step04/REVIEW.md` (the review of `52ea2dc8`), date 2026-12-14
(UTC). I judged only my own 24 findings and any defects their fixes introduced. The Step 05 and
Step 06 code in the same files is out of scope.

## Verdict

**Met after listed non-blocking corrections.**

Status of the original 24 findings (BLOCKER 0 · HIGH 4 · MEDIUM 8 · LOW 12):

| Status | Count | Findings |
|---|---|---|
| RESOLVED | 17 | H1, H3, H4, M4, M5, M6, M7, M8, L1, L2, L3, L4, L5, L7, L8, L10, L12 |
| PARTLY | 6 | H2, M1, M3, L6, L9, L11 |
| RESOLVED-BUT-WRONG | 1 | M2 |
| NOT RESOLVED | 0 | — |

Defects that remain or were introduced: **MEDIUM 2 · LOW 7**. No blocker, no high.

The two corrections that matter:

- **D1 (H2 residual, MEDIUM) — the front-end scan is text matching.** It catches the four forms I
  used in the review. It does not catch `fs.promises.rm`, a destructured `rmSync` import,
  `fs['rmSync']`, a write that reuses the allowed text `fs.writeFileSync(file, buf)`, or a
  read-only CLI branch.
  - I added `await fs.promises.rm(<home>/runs, …)` as a `wipe-home` branch in the CLI. It deleted
    the runs folder (exit 0, no envelope on stdout).
  - The relevant unit suites still passed: 46 pass, 0 fail.
  - ADR-0004 addendum 1, line 80, still says a GUI-only action "cannot exist".
- **D2 (M2, MEDIUM) — finished work is reported as cancelled.** The fix now waits up to 5 s for
  the handler. But a handler that ignores the cancel and *finishes its work* is reported as
  `E_CANCELLED` with `handler_stopped: true`, and its result is discarded.
  - In probe p6 (a), the file the handler wrote existed when the "cancelled" answer arrived.
  - A client that retries a non-idempotent command after `E_CANCELLED` repeats work that already
    happened.
  - `review04.test.mjs`'s M2 test asserts exactly this outcome, so the test now protects it.

## What I ran

All of this lives in `/home/merti/Workspace/gamo-studio-review/step04-delta/`, with
`GAMO_STUDIO_HOME=…/step04-delta/home`.

- **Checkout and suites:**
  - a clean detached worktree of `e2f7c464`;
  - `bootstrap.sh`: exit 0, doctor pass;
  - `npm test`: **96/96 pass**, run twice (before the probes, and after all mutations were
    restored).
  - I did not re-run the integration suite. Its changes belong to Steps 05 and 06, which are under
    a separate review, and it starts real Godot sessions on a busy host.
- **Load.** Recorded in `logs/load_*.txt`. The load average moved between 4.2 and 14.0, from other
  sessions on the host. MemAvailable was 7.6–13.7 GB. Swap was full (8191/8191) the whole time.
  The host-wide lease file was empty at the start. My mutation runs did not use `gstudio`'s heavy
  slot, because they are unit suites. I ran one job at a time.
- **My report is in the repo unedited.** `architecture/REVIEW_STEP04.md` from line 42 is
  byte-identical to `step04/REVIEW.md` (SHA-256 `1793730e…`, `probes/embedded_review.md`).
- **Probes:**
  - p1–p14 re-run with paths retargeted. p6 and p13 were adapted to the new rules: `ctx.invoke`,
    and manifests now need examples, `dry_run` and `idempotent`.
  - New probes: p2b (the in-process half of p2), p15 (residual lint loopholes), p16 (real command
    inputs that are open by design).
- **Mutations.** M01–M18 re-targeted at the fixed code, plus M19–M33 against the fixes themselves,
  and 9 coverage mutations (p8). Every backup was kept outside the checkout, and `git status` was
  clean after every step.

## Findings: status with evidence

| Finding | Status | Evidence (probe / mutation) |
|---|---|---|
| **H1** a bad manifest takes Studio down | **RESOLVED** | p4: all 13 contract-valid-but-bad manifests leave the registry up and give `manifest_error`. p5: real CLI with `adapters/motorio` and a unit-less integer gives `registry.list`/`capabilities.get`/`doctor` exit 0 with `adopted=false`. Pinned by M09, M16, M32 |
| **H2** coverage cannot catch a front-end action | **PARTLY** | p8 (1)–(4) are now caught. (5)–(9) survive, and (5) is a working destructive CLI-only action. See D1 |
| **H3** numbers change silently | **RESOLVED** | p10: every flag case is now left as a string and refused (`E_SCHEMA`), including `''`, `0x10`, `1e-400`, `-0` and unsafe integers. p2: `9007199254740993.0`, `9.007…e15`, `1e16` and `1e-400` are refused. p2b: in-process Infinity, NaN, 2^60 and BigInt give `E_SCHEMA`. p12_p14: the CLI `--json` cases give exit 2. Pinned by M10b, M14, M25 |
| **H4** fixture/authoring below their class | **RESOLVED** | p13: fixture→input and authoring→input are refused by the contract; fixture→fixture gives `E_PERMISSION` at the default ceiling. Pinned by M19b (rule deleted → 1 test fails). See D8 for an over-restriction |
| **M1** lint loopholes | **PARTLY** | p1: every case I reported is now refused. p15: an `anyOf`/`oneOf` with an empty branch, a `prefixItems` tuple, and a blank `x-open` reason still admit untyped, open or unit-less input. See D4 |
| **M2** cancel and timeout semantics | **RESOLVED-BUT-WRONG** | p6 confirms: a pre-aborted signal is honoured; a synchronous overrun is reported as a warning; a refused cancel keeps its warning; past the 5 s grace the answer says `handler_stopped: false`. But completed work is reported as cancelled. See D2 |
| **M3** renderer never filled | **PARTLY** | Registry envelopes carry `env.renderer: "none"` (pinned by M08). Envelopes the CLI makes itself do not, and the schema does not require the field. See D3 |
| **M4** nested calls escape the ceiling | **RESOLVED** | p6: f1 (the old path) gives `E_INTERNAL`; f2 gives inner `E_PERMISSION`, nothing destroyed; f4 depth stops at 4. Pinned by M20, M21. Residuals in D7 |
| **M5** CLI outcomes without an envelope | **RESOLVED** | p3: all 29 cases are envelopes, except the help and usage text (`help`, no arguments, `--help`), which is not an outcome. p12: prototype names give `E_UNKNOWN_COMMAND`, exit 2. M26 (alias lookup through the prototype) survives because the registry already answers a non-string id safely; this is harmless defence in depth |
| **M6** weak artifact descriptors | **RESOLVED** | p2b: `x.art` (bad id, `../` path, bad run) gives `E_INTERNAL` with a valid envelope. Snapshot artifacts are 0444 and written once. Pinned by M05, M24, M31 |
| **M7** idempotency undefined | **RESOLVED** | Registration rule (pinned by M30); retry rule in addendum 2; every command that is not `read` states it |
| **M8** error lists not enforced | **RESOLVED** | `capabilities.get` declares `E_UNSUPPORTED`; undeclared codes become `E_INTERNAL` (pinned by M23) |
| **L1** unpinned rules | **RESOLVED** | M01–M05 and M16, which survived at `52ea2dc8`, are now each caught |
| **L2** relaxed strict compile | **RESOLVED** | The review04 test compiles the contracts with `strictRequired: true`. p9: every contract and every definition except `run.clean`'s `anyOf` idiom compiles fully strict |
| **L3** cyclic results and unserialisable details | **RESOLVED** | p2b: valid, serialisable envelopes; shared (non-cyclic) references still pass |
| **L4** invalid fallback envelope | **RESOLVED** | p6 (e): a 200-character request id is replaced with a warning; the envelope is valid |
| **L5** run id; write-once code | **RESOLVED** | `run.create` names its run in the envelope; write-once failures are `E_PATH` (review04 test) |
| **L6** documents | **PARTLY** | §3.1, §5, the ADR decision list and the artifact kinds are fixed. Not fixed: Progress.md (D9); ADR addendum 1's cancellation paragraph is now stale (D9) |
| **L7** version check order | **RESOLVED** | p3: `nope.nope --registry-version 9.0.0` gives `E_VERSION` (pinned by M33) |
| **L8** replay-header quantum shape | **RESOLVED** | The header copies the manifest's shape and a test compares them. The DECISIONS wording about it is wrong (D9) |
| **L9** privileged grants not recorded | **PARTLY** | The CLI command log records `--allow`, and `session.json` records the ceiling. But `--no-log` (documented in `help`) removes the only record of a `run.clean --allow destructive` (D6) |
| **L10** orphan adapters; `requires` | **RESOLVED** | p4: `ghost` is reported in `orphan_adapters`. M15 is caught |
| **L11** a value given twice | **PARTLY** | A repeated flag, or a flag plus a positional, is refused. `--json` after a flag, or a second `--json`, still overrides silently (p12_p14, D5) |
| **L12** thin export | **RESOLVED** | `registry.export` now holds the exit codes, classes, default ceiling, policy and envelope schema |

## Defects that remain or were introduced

### MEDIUM

**D1 — The H2 front-end scan can be passed by trivial spellings, and the ADR still says it
cannot.**
- **Where:** `tests/unit/review04.test.mjs` (H2 test). It looks for a regex `fs\.(rm|…|write|…)…\(`
  and checks matches against an allowed-text list. It also checks a fixed list of argv forms.
- **Shown (p8, run against `imports`, `review04`, `registry04`, `registry` and `cli06`):** these
  five versions of a CLI-only action each passed 46 tests with 0 failures:
  - (5) `fs.promises.rm`;
  - (6) a destructured `import { rmSync } from 'node:fs'`;
  - (7) `fs['rmSync']`;
  - (8) `const file = …; fs.writeFileSync(file, buf)`;
  - (9) a read-only branch that lists the runs itself.

  With (5) applied, `gstudio wipe-home` deleted `$GAMO_STUDIO_HOME/runs`, exited 0 and printed
  nothing.
- **The claim:** ADR-0004 addendum 1, line 80: "a GUI-only action cannot exist".
- **Fix:** make the check structural rather than textual. Options:
  - ban `node:fs` in `src/cli` and move the command log, `--output` and batch-file reading behind
    gateway functions;
  - or parse `main()` and require that every branch ends in `reg.invoke`, `callDaemon` or a
    help/usage envelope;
  - or run the CLI under a fake `fs` that records writes.

  Change the addendum to say what the test actually proves.

**D2 — A command that finished its work is reported as cancelled.**
- **Where:** `src/registry/registry.mjs`, the `catch` around the race. After an `E_CANCELLED`
  abort, the code waits for `handlerP` and then always returns `fail('E_CANCELLED', …,
  {handler_stopped: settled})`, even when `handlerP` *resolved* with a result.
- **Shown (p6 a):** a cancellable handler that ignores the signal and writes a file after 200 ms.
  The answer, `E_CANCELLED {"handler_stopped":true}`, arrived after the file had been written.
- **Test gap:** review04's M2 test (`x.stubborn`) asserts this outcome.
- **Fix:** when the handler resolves after a cancel, return its result with the warning "cancel
  arrived after the work completed", or `E_CANCELLED` with `details.completed: true` and the
  result. Report `E_CANCELLED` with `handler_stopped: true` only when the handler actually stopped
  (rejected with the abort).

### LOW

- **D3 — Not every envelope names its renderer.**
  - Envelopes the CLI builds itself (`cliEnvelope`) have no `env.renderer`. Examples: `--allow`
    with no value, `--allow bogus`, `help nope.nope`, and every `--json` parse error (p12_p14).
  - Addendum 2 says it is "always present", but `envelope.schema.json` does not require it.
  - Fix: add it in `cliEnvelope`, and make it required in the schema.
- **D4 — Residual M1 loopholes (p15).**
  - These all register, and invoke accepts `{smuggled: …, amount: 3.5}`:
    - `anyOf`/`oneOf` with an empty `{}` branch;
    - a typed map whose value is `anyOf: [{}]`;
    - `prefixItems: [{}]` with `items: false`;
    - `prefixItems: [{type: number}]` with no unit;
    - `x-open: " "` (a blank reason).
  - No Studio command uses these (p16); adapter manifests could.
  - Fix: require every `anyOf`/`oneOf` branch to be typed; walk `prefixItems` or forbid it;
    require a non-blank `x-open`.
- **D5 — L11 residual.** `registry.describe --id run.list --json '{"id":"registry.list"}'`
  describes `registry.list`, and a second `--json` overrides the first without a word. Fix: apply
  the duplicate-key check when merging `--json`.
- **D6 — L9 residual.** `--no-log` turns off the only record of a destructive grant for commands
  without a session, such as `run.clean`. Fix: always log privileged grants, or refuse `--no-log`
  together with `--allow` of a privileged class.
- **D7 — M4 residuals.**
  - The nested ceiling is the *caller's*, not capped by the outer command's own class. A `read`
    command ran a `control` command under the default ceiling, and its envelope still says read
    (p6 f3).
  - A caller-supplied `ctx.depth: -50` allows 54 levels (p6 f4; in-process only, since the
    daemon and CLI do not pass a depth).
  - Fix: cap nested calls at `min(caller, own class)` or document the rule; clamp `ctx.depth` to
    0 or more.
- **D8 — H4 is stricter than its own documentation.**
  - The contract maps each level to an *exact* set. As a result, no game command can be
    `capture`, `destructive` or `release` (p13: read→capture, action→destructive,
    action→release and fixture→release are all refused).
  - Addendum 2 and the schema description say "minimum side effect".
  - Fix: make it a real minimum (any class at or above the level's class), or change the wording
    and add a level for those classes.
- **D9 — Documents.**
  - ADR-0004 addendum 1 (lines 61–65) still says timeouts report `handler_stopped: 'signalled'`
    and that "a command is never reported cancelled while its work goes on". The code and
    addendum 2 say otherwise, and D2 contradicts the second statement.
  - `gamo-studio/Progress.md` still ends at Step 02 ("Next: Step 03"). The root `Progress.md`
    lists only Step 00 for Studio.
  - The TESTS.md Step 04 table has no row for `review04.test.mjs`; Step 03 has a "review fixes"
    row.
  - The `review04.test.mjs` header cites "fix_mutations evidence", but
    `~/Workspace/gamo-studio-artifacts/step04/` holds only `review/`. My p7 run is the only
    revert evidence I found.
  - DECISIONS says the contract changes "only refuse values that were already wrong". The
    replay-header quantum reshape rejects headers that used to be valid; none exist yet.

## Mutation results at e2f7c464 (p7, p8)

From `probes/p7_mutate.out` and `p8_coverage.out`:

- **Caught (at least 1 test fails):**
  - the original review mutations: M01–M18 (5 of these survived at `52ea2dc8`);
  - mutations of the fixes: M19b, M20–M25, M27–M33;
  - coverage mutations p8 (1)–(4).
- **Survives:**
  - M26, harmlessly (the registry already guards the same case);
  - p8 (5)–(9), which is D1.
- **Harness artefacts:** M19's 29 failures came from my mutation adding an unknown keyword, which
  breaks strict compilation. M19b removes the rule cleanly: 1 test fails, the right one. M21's
  failure is the whole review04 file failing, from unbounded recursion.

## Files

- `probes/`: every probe script with its `.out`; `embedded_review.md` (the copy extracted from
  the repo); `bak/` was emptied after the restores.
- `logs/`: bootstrap, both unit runs, the mutation run, the load snapshots.
- `home/`: the Studio home used by the CLI runs.
- `SHA256SUMS`: hashes of `DELTA.md`, `probes/*` and `logs/*`.

The worktree `step04-delta/gamo` was removed with `git worktree remove --force` at the end.
