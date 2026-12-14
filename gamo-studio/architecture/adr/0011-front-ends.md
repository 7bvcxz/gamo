# ADR-0011 — Front ends

**Decision.** The CLI is the reference front end: every command, generated help, `--json` and
NDJSON output, stable exit codes (0 ok, 1 command failed, 2 usage/schema, 3 unsupported,
4 permission, 5 runtime/session, 6 timeout, 10 internal). The Web Editor is a static app served by
the gateway on loopback; every GUI action shows the equivalent CLI invocation and goes through
the same registry; no GUI-only action. MCP exposes registry commands as tools with the same
schemas and returns artifact handles, not bulk data.

**Rejected.** A desktop editor plugin inside Godot (would require an `addons/` folder in each
game, ADR-0002); separate APIs per front end.

**Status.** proposed.
