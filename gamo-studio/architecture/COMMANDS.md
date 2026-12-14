# GAMO Studio — command reference

Generated from the registry (version 0.1.0) by `npm --prefix gamo-studio run docs`. Do not edit by hand: a test fails when this file differs from the registry.

Every command: `gstudio <id> [--key value …] [--json OBJ] [--allow CLASS,…] [--dry-run] [--ndjson]`; help: `gstudio help <id>`. Result: one JSON envelope on stdout; exit codes per ADR-0011.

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

## cli

### `batch.run` (v1.0.0)

Run a list of commands in order with a fail policy and a time budget; a command log replays as a batch.

side effect **control** · timeout 3600000 ms · cancellable · dry run · runs in the daemon

| Input | Type | Required | Description |
|---|---|---|---|
| `--steps` | array | yes |  |
| `--fail-policy` | "stop" \| "continue" |  | stop (default): the first failed step ends the batch; continue: run every step |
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

## doctor

### `doctor.run` (v1.0.0)

Compare this machine with the pinned toolchain and check the workspace invariants.

side effect **read** · timeout 120000 ms · idempotent

No input.

Errors: `E_CHECK_FAILED`.

```
gstudio doctor.run
```

## gateway

### `daemon.start` (v1.0.0)

Start the gateway daemon that holds sessions and jobs (Unix socket, owner-only); no-op if running.

side effect **control** · timeout 20000 ms · idempotent

No input.

Errors: `E_RUNTIME`.

```
gstudio daemon.start
```

### `daemon.status` (v1.0.0)

Whether the gateway daemon runs, its pid and socket, and its sessions and jobs.

side effect **read** · timeout 15000 ms · idempotent

No input.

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

## sessions

### `capture.frame` (v1.0.0)

Capture the next drawn frame inside the engine into the session run as a hashed PNG artifact.

side effect **capture** · timeout 20000 ms · runs in the daemon

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |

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

Errors: `E_SESSION`, `E_RUNTIME`, `E_CANCELLED`, `E_UNSUPPORTED`, `E_PERMISSION`.

### `session.start` (v1.0.0)

Start a runtime session of a project from a session copy of a commit, with private homes and the SDK runner.

side effect **control** · timeout 300000 ms · cancellable · runs in the daemon

| Input | Type | Required | Description |
|---|---|---|---|
| `--project` | string | yes | project id from workspace.inventory |
| `--runtime` | "native-headless" \| "native-rendered" |  |  |
| `--commit` | string |  |  |
| `--include-dirty` | boolean |  |  |
| `--viewport` | string |  |  |
| `--fixture-env` | object |  | game knobs that make this a fixture session (needs --allow fixture) |

Errors: `E_SESSION`, `E_UNSUPPORTED`, `E_RUNTIME`, `E_PERMISSION`, `E_CANCELLED`.

```
gstudio session.start --project gamo-studio-reference-sandbox
```

### `session.stop` (v1.0.0)

Stop a session (runner quits; the process group is killed if it does not) and check every real user folder.

side effect **control** · timeout 30000 ms · idempotent · runs in the daemon

| Input | Type | Required | Description |
|---|---|---|---|
| `--session` | string | yes |  |

Errors: `E_SESSION`, `E_RUNTIME`.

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
