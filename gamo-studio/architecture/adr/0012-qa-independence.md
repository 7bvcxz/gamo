# ADR-0012 — QA independence

**Context.** Checks in this repository have validated results with the function that produced them
(H-002), passed beside script errors (H-058), and passed their own bad controls (H-062). In this
program a step's first draft claimed a review before it existed (Step 00, `REVIEW_STEP00.md` R-3).

**Options.**
| Option | For | Against |
|---|---|---|
| A. Author self-checks only | cheap | the failure modes above |
| B. **Separate-context reviewer given requirements + artifacts, not conclusions; identity recorded; developer cannot pass its own gate** | catches what the author cannot see (Step 00: 2 blockers; Step 01: 1 blocker) | costs a full context per review; same model family, so correlated blind spots |
| C. Human review of every step | strongest | not available continuously |

**Decision.** B, with the honest label: "separate context, same model family, launched by the author
session". If no separate reviewer can run, the gate is reported unmet. Human review is requested for
decisions the owner reserves (`[질문]` items, releases). Role contracts and orchestration: Step 20, `TEAM.md`
(`team.*` commands enforce the self-review refusal and the unmet gate).

**Consequences.** Every step has a review file with the reviewer's report unedited and a resolution
table; corrections after the last review pass are labelled "not re-reviewed".

**Reversibility.** High.

**Status.** accepted (Step 02 freeze, 2026-12-14).
