# GAMO Studio — role contracts

The AI development team's roles, as data (Step 20; normative: `../architecture/TEAM.md`).

- `roles/<role>.json` — one contract per role, checked against `../architecture/contracts/role.schema.json` and the
  independence rules (`src/core/team.mjs`, T-TEAM-ROLES). The file name is the role's id.
- `policy.json` — severities (which block a gate), risk and what counts as trivial, the gate rule, conflict and
  escalation, budgets, the reviewer identity label.

To add or change a role, edit its JSON and run `npm test` (`tests/unit/team20.test.mjs`): a QA role must stay
independent, see no author notes, write nothing and return a review. `gstudio team.roles` lists them;
`gstudio team.select --json '{"paths":[...],"kinds":[...],"risk":"medium"}'` shows which a change needs.
