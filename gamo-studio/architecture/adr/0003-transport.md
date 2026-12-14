# ADR-0003 — Transports

**Context.** Two links: gateway ↔ game runtime, and client (CLI, Editor, MCP) ↔ gateway. #201
requires no public control server, explicit handshake, bounded queues, no orphan processes.

**Gateway ↔ runtime options.**
| Option | Native | Web | Notes |
|---|---|---|---|
| A. stdin/stdout of the Godot process | possible | no | `OS.read_string_from_stdin` blocks; needs a thread; engine logs share stdout |
| B. **TCP loopback, game connects out to a per-session port with a token** | yes (spike S1e) | no | non-blocking `StreamPeerTCP` polled per frame; logs stay separate |
| C. WebSocket from the game | yes | yes | adds a server dependency; a game-side network client in QA builds |
| D. **CDP `page.evaluate` into a `JavaScriptBridge` callback** | no | yes | no network from the page; Playwright already drives every Web suite |
| E. HTTP polling | yes | yes | latency, more moving parts |

**Decision.** B for native, D for Web, behind one message protocol (`hello/welcome/req/res/evt`,
newline-delimited JSON, ids, versions). Binary payloads go to files in the session run directory,
referenced by path and SHA-256.

**Client ↔ gateway decision.** One-shot CLI commands run the gateway in-process (no daemon needed
for stateless work or for a scripted batch in one process). Long-lived sessions use a daemon on a
Unix domain socket (mode 0600) under the Studio run root, JSON-RPC 2.0. The Editor uses HTTP + WS
on 127.0.0.1 with a per-launch token and an origin check. MCP uses stdio. No non-loopback
listener exists in any mode.

**Consequences.** Two runtime bindings to test (conformance suite runs both). The daemon needs
lifecycle commands (`daemon start/stop/status`) and stale-socket handling.

**Reversibility.** High; the protocol is transport-neutral.

**Status.** proposed.
