# ADR-0012 — QA independence

**Decision.** A gate that requires independent review is satisfied only by a reviewer running in a
separate context that receives the requirements and the artifacts, not the developer's
conclusions; the reviewer's identity (model, context, who launched it) is recorded truthfully;
the developer role cannot mark its own gate passed; if no separate reviewer can run, the gate is
reported unmet. Detailed role contracts, handoff schemas and orchestration are Step 20.

**Status.** proposed (practised in Step 00: two review passes, both recorded unedited).
