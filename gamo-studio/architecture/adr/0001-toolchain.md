# ADR-0001 — Studio is a Node.js toolchain plus a GDScript SDK

**Context.** Studio needs a process that outlives game runs (sessions, jobs, artifacts), drives
browsers, serves a local editor and speaks MCP; and code inside Godot that steps the game and
captures frames. The repository already uses Godot 4.7 (pinned `5b4e0cb0f`), Node (24 locally, 22
in CI), Playwright 1.64.1, bash and Python 3.12 without Pillow (AUDIT F10, infrastructure B9).

**Options.**
| Option | For | Against |
|---|---|---|
| A. Node.js (ESM) core + GDScript SDK | Playwright and MCP are native to Node; already used by every browser suite; JSON-first; no build step needed | Two languages |
| B. Everything in GDScript (Godot as the server) | One language | No browser automation, no MCP library, a Godot process would have to outlive games; headless Godot as a server is unusual and hard to supervise |
| C. Python core | Familiar for tooling | Playwright for Python not installed; no Pillow; repo's browser code is JS |
| D. A new engine/runtime | — | Explicitly out of scope (#196) |

**Decision.** A. Node.js ESM (`.mjs`), no transpile step, JSDoc types where useful; GDScript SDK
for the in-engine half. Python is not used by Studio.

**Consequences.** Node version pinned in `package.json` `engines` (≥ 22, tested on 24); a single
lockfile for Studio's dependencies (Step 03). CI for Studio installs Node and Godot like the
existing workflows.

**Reversibility.** High for the core language (the wire protocol and the registry are
language-neutral JSON); the SDK is GDScript by necessity.

**Status.** accepted (Step 02 freeze, 2026-12-14).
