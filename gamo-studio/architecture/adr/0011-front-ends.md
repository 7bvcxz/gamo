# ADR-0011 — Front ends

**Context.** The owner requires CLI, Web Editor and MCP to use the same command architecture, and
Command First: no capability reachable only through a GUI.

**Options.**
| Option | For | Against |
|---|---|---|
| A. **CLI as the reference front end; Editor and MCP thin over the same gateway** | one behaviour; parity testable by comparing envelopes | the Editor cannot shortcut the registry |
| B. Godot editor plugin as the Editor | native feel | requires `addons/` in each game (ADR-0002 rejected); not usable for Web sessions |
| C. Separate APIs per front end | freedom per UI | parity drifts — the status quo across games (AUDIT F7) |

**Decision.** A. The CLI exposes every command, generated help, `--json` and NDJSON output and stable
exit codes (0 ok, 1 command failed, 2 usage/schema, 3 unsupported, 4 permission, 5 runtime/session,
6 timeout, 10 internal). The Web Editor is a static app served by an `editor/server` transport over
the gateway on loopback; every GUI action shows the equivalent CLI invocation and goes through the
registry. MCP exposes registry commands as tools with the same schemas and returns artifact handles,
not bulk data.

**Consequences.** Parity tests compare the envelope and the resulting state hash of the same command
issued through CLI, Editor and MCP (T-PARITY-*).

**Reversibility.** High for the Editor and MCP; the CLI surface is a contract.

**Status.** accepted (Step 02 freeze, 2026-12-14).
