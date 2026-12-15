# Step 11* (#229) — independent review and its resolution

The shared QA and GAMO STUDIO documentation groups. Reviewer: a separate agent with its own context and worktree, at
`d6e618e6`. Report: `~/Workspace/gamo-studio-artifacts/step11s/review/REVIEW.md`, appended unedited below.

**The reviewer's runs:**
- **Builds:** both, in its own worktree. The committed `docs/` matched a fresh Pages build except for the build id;
  all 12 game export folders were identical.
- **Navigation:** all 9 game doc sites still worked after the `DocShell` change, on both builds, desktop and mobile.
- **No JSX edit:** a probe page was added, edited and removed through real builds, with no JSX edit.
- **Accuracy:** H-001 checked against the catalogue, #187 and AGENTS.md; the 70 cases and the requirements checked;
  the command index equals the registry (119).
- **Mutations:** 16 of 25 generator mutants caught.

**Verdict: met after listed non-blocking corrections**, the four mediums to be corrected before the completion report.

## Resolution

| Finding | Correction | Test |
|---|---|---|
| **M1** on a phone the article started at y=1549: a tap showed nothing new | `DocShell` scrolls to the article when the sidebar stands above it, after a click and after a hash change | the browser check: the tapped page's title is on screen on a phone (25/25) |
| **M2** a page that is a link was published from wherever it pointed; a folder named `*.md` crashed the build | A linked page must stay inside its group's folder (`unsafe_page`); a folder is not a page, in the page-id pass too | web test "review corrections" |
| **M3** the documented metadata example failed the build; links inside code were rewritten | A ` # comment` after a value is a comment; links inside code spans and blocks are left as written; the guide documents both | web test |
| **M4** "120 commands" (119); Step 19 called "검증됨"; Step 16 "완료" before its issue closed | Progress corrected (the commit message cannot be); the pages no longer restate a Step's status, they point to the roadmap page, which is `ROADMAP.md` itself | — |
| L1 pages scrolled sideways on a phone | Provenance lines are short links; long links and code wrap | the browser check: no page wider than the screen |
| L2 no counter-examples; no per-lesson status | The lessons page generates the 13 counter-examples (§D) and says where a lesson's check status lives (its owning Step's review) | web test: 13 rows |
| L3 test gaps; temp folders left; no build runs the tests | Tests for every listed survivor (missing picture, unknown generator, missing source, the requirement column, an empty command index, the tie-break, stale pictures, a file-name id, links inside a source, the link rule); the tests remove their folders; **every site build runs them first** (`npm run build`, `build:pages`) | web tests 9/9 |
| L4 front-matter edge cases | CRLF normalised; empty and repeated keys refused; an empty block read as empty | web test |
| L5 redaction narrower than the rule | Widened: a home folder with or without a path, `/root`, `/tmp`, Windows user folders, every e-mail; not inside a relative path. The AGENTS.md rule now calls it a backstop | web test (redaction) |
| L6 renderer artifacts | `\*` is unescaped; summaries lose single-asterisk emphasis; the two bold-with-code lines rewritten | — |
| L7 two ids depended on file numbering | `id: overview` on both overview pages | — |
| L8 content nits | The root AGENTS.md named; the clock modes (`realtime`, `engine-fixed-step`, `step`; `max` a speed); `replay.record.start`/`.stop`; #187 linked; `#…` links must name a page (`dead_anchor`); the dev instruction | web test (dead anchor) |
| L9 the browser check was weaker than described | Every check recorded and the run goes on; every page scanned; the tapped page on screen; all nine game doc sites opened, a section switched and back | — |
| Info: Motorio's published chunks show a `~/Workspace/download/…` path (commit `69bc4060`) | Not this issue's: reported, not changed | — |

## Appended: the reviewer's report (unedited)

# Independent review — #229 [Step-11*] Shared QA Knowledge Base and GAMO Studio Documentation Portal

- Reviewed: `5d241df6` (sources) and `d6e618e6` (Pages rebuild of `docs/`), local to `gamo-studio-wt`, not pushed.
- Worktree: detached at `d6e618e6` in `step11s/wt` (removed after the review). I wrote nothing in `gamo-studio-wt` or
  `gamo`, made no commit, push, comment or deployment, and messaged no session.
- Date: 2026-12-15, 20:50–23:15.
- Host: load average 1.5–3.0 during the runs. `free -m` showed 15–16 GB available (above the 4000 MB floor) and
  swap full at 8191/8191 MB.
- Node v24.20.0. Playwright Chromium comes from `gamo-studio-wt/gamo-studio/node_modules`.
- Evidence is in `step11s/evidence/` and listed in `SHA256SUMS`.

**Verdict: MET AFTER LISTED NON-BLOCKING CORRECTIONS.** Nothing blocks. Four mediums should be fixed before the
completion report:

- M1: the mobile sidebar now pushes the article two screens down.
- M2: a symlinked page leaves the publication boundary.
- M3: the on-site authoring guide is wrong in two places.
- M4: the status and count claims overstate the evidence.

The live-URL check and the Korean report on #229 are still owed after the push.

---

## 1. What I ran

| Step | Command | Result |
|---|---|---|
| worktree | `git -C …/gamo-studio-wt worktree add --detach …/step11s/wt d6e618e6` | ok |
| unit tests | `cd web && TMPDIR=<scratch> node --test scripts/test/*.test.mjs` | **8/8 pass** (`evidence/web-tests.txt`) |
| install | `npm ci --prefer-offline` (same lockfile) | ok |
| Vercel build | `npm run build` | exit 0. Output: `doc-groups: QA: 7 pages` / `GAMO STUDIO: 10 pages`. `web/lib/generated/*.json` byte-identical to the commit. |
| Pages build | `npm run build:pages` | exit 0. to-docs kept every game, `momonium-experiments`, `nowhere` and `engine`. Against `d6e618e6`, only the Next build id differs; every content-hashed chunk is identical, so the committed `docs/` is the build of the committed source. |
| serve | `python3 -m http.server` on `vercel-out/` (`:18731`), and on a folder whose `gamo` → `wt/docs` (`:18732`, `/gamo/` base) | `curl -sI` 200 on `/doc/`, `/gamo/doc/`, `/gamo/motorio/index.html` |
| builder's browser check | `node gamo-studio/tools/acceptance/doc-groups-browser.cjs <base> <out>` on both | **27/27 on Vercel, 27/27 on Pages** (reproduced) |
| reviewer's browser check | `evidence/scripts/review-browser.cjs` (12 desktop + 14 mobile checks, both targets) | 20/26 per target; the failures are findings M1, M3(b), L1 and L6, and a pre-existing console error that is not #229 (§2, item 3) |
| registry | `evidence/scripts/reg.mjs`: `buildRegistry().invoke('docs.commands')` vs committed `COMMANDS.md` vs the generated page | `COMMANDS.md` equals the registry output; registry 119 commands, page 119, none missing, none extra |
| end-to-end authoring | add / edit / remove `qa-docs/99-review-probe.md`, `npm run build`, real browser reads the menu | menu and content follow each change; no JSX touched; tree clean after (`evidence/e2e-add-edit-remove.txt`) |
| mutations | 26 generator mutants + 3 component mutants (§4) | 16 of 25 valid generator mutants caught by the unit tests |
| game exports | blob-hash of every non-site file under each `docs/<game>/`, `cedd5414` vs `d6e618e6` | all 12 folders identical (`motorio` 33 files, `momonium-experiments` 38, …, `engine` 4); top-level `docs/` entries identical |
| private material | grep of the Vercel output and the Pages site files for `/home/`, user name, `@gmail`, artifacts dir, session URLs, key patterns, `(local path)`, `(e-mail)`, any e-mail | nothing from #229. Two chunks carry `~/Workspace/download/motorio-img.png` from Motorio's own `GRID_V2.md` and decisions — pre-existing, and already noted by the builder. |

## 2. Acceptance items

### 1. Both categories appear in /doc/ in the site's style, with meaningful content; existing navigation and games unchanged — **MET**

- **Groups and order.** The sidebar is START, REFERENCE, **QA** (7), **GAMO STUDIO** (10), 게임별 문서 (9), LINKS (2), on
  both targets, desktop and mobile.
- **Style.** The pages use the same `DocShell` and `Markdown` as Motorio's design documents: the title is an h2 with a
  top rule, and tables, code and blockquotes look the same (`screens/pages-motorio-doc-vision.png` vs
  `screens/desktop-qa-time-scale.png`).
- **Content.**
  - No page is a placeholder; all are 700 B–22 KB.
  - The lessons index has 70 rows and the command index 119.
  - The roadmap is published from `ROADMAP.md` with a provenance line.
- **Existing navigation.**
  - The START and REFERENCE ids (`what-is-gamo`, `satisfactory-level-design`) still deep-link.
  - The 9 game links and the 2 LINKS entries are unchanged.
- **The DocShell change on every other doc site.** All 9 game doc sites were checked on both targets, desktop and
  mobile: each opens, switches section by click, goes back and reloads a deep link.
- **Not changed.** No game code, runtime or export changed (§1).

### 2. Isolated fixture tests: add/edit/remove changes the menu with no JSX edit; ids, order, duplicates, UTF-8, empty/missing/deleted, safe links — **MET, with gaps (L3)**

- **What runs in a fixture repository.** The 8 tests use a temporary directory and cover:
  - add, relabel/reorder and remove;
  - `_draft` files;
  - an id kept across a rename;
  - duplicate, bad and unknown front matter, with nothing written;
  - Korean with a BOM;
  - empty and missing groups;
  - sibling, cross-group, repository and picture links;
  - `javascript:`, links out of the repository, and pictures from elsewhere refused;
  - the symlink trap for `source:`;
  - redaction;
  - "`page.jsx` names no page".
- **Historical docs.** No historical document is deleted.
- **Mutations.** 16 of the 25 valid mutants are caught. The 9 survivors are listed in §4 and L3.
- **The menu itself.** The unit tests prove the manifest; the menu is proven only in a browser. My end-to-end run
  closes that gap: a real build and a real browser showed the page added at the top (order 5), moved to the bottom and
  relabelled (order 2000, `label: 바뀐 이름`), and removed.

### 3. Both builds, HTTP browser checks, output inspection, public URL — **MET locally; M1 and L1 to correct; live check pending**

- **Builds.** Both targets build, and the committed `docs/` reproduces.
- **Browser, on both targets and both viewports:**
  - Opening each of the 17 pages by click and by a reloaded deep link works.
  - Back ×3 to the bare `/doc/` (START), then forward ×3, works.
  - An unknown hash on a fresh load opens START.
  - In-page `#` links all resolve.
  - All 36 distinct GitHub links name a file or folder that exists in the reviewed tree.
  - Korean renders (screenshots).
  - No HTTP status of 400 or more.
  - No console error caused by #229. The only console error is `motorio/decisions` probing its local Decisions API at
    `127.0.0.1:8790` from a localhost origin (`web/lib/decisions.js`); that predates #229.
- **Mobile.** The sidebar fits the width, but the article is out of reach (M1), and three generated pages scroll
  sideways (L1).
- **Output inspection.**
  - No private material from #229.
  - No broken links.
  - No export folder lost.
- **Not yet done.** The public URLs (`gam0.vercel.app/doc/`, `7bvcxz.github.io/gamo/doc/`) were not checked, because
  nothing is pushed. The builder's Progress says so ("Next: … push; check the public sites live"). That must happen,
  and be reported, before #229 closes.

### 4. A real historical example; a future lesson becoming a shared check; command reference against the registry; planned features labelled — **MET, with M3, M4, L2, L8**

- **H-001 is accurate.** I checked it against the catalogue entry (`defect-history.md` lines 67–69), the #187
  completion report and the root `AGENTS.md` 2026-12-13 lesson:
  - 64 game px offset;
  - left-facing sheet;
  - negative-width `draw_texture_rect_region` keeping `position` as the left edge;
  - 38/71, mirror 0/11, residuals 3–14 px;
  - chest-pocket registration, physics root unchanged, 0.25 s blend;
  - idle 0.03–0.12 / walk 0.1–0.5 px RMS.
- **The chain to a shared check is real:**
  - L-02 (`LESSONS.md` line 23);
  - `T-ANIM-OBSERVE-MIRROR` (`tests/integration/animation16.test.mjs:164`);
  - the 8 px placement failure and the reviewer's mutation "placement forced to pass → caught" (`REVIEW_STEP16.md`
    lines 41 and 370);
  - "pending on Corn" correctly points at Steps 27–28 (#223/#224, open).
- **Lessons index.** It reflects the catalogue faithfully:
  - 70 `H-NNN` entries;
  - every H-ID maps to at least one L-row (the `…` ranges are expanded correctly);
  - the owners are the last cell of each `LESSONS.md` row.
  - The 13 counter-examples `D-1…D-13` are not published anywhere (L2).
- **Command index.** It equals the registry: 119 = 119 = `COMMANDS.md`, which itself equals `docs.commands`. The flags
  in the usage block (`--mode step --include-dirty`, `--id completion`, `--suite reference-matrix --allow fixture`)
  exist in the registry. The commit message and `Progress.md` say **120** (M4).
- **Planned work.** Editor/MCP, game integration and Steps 20–32 are labelled 계획 or 예정. The Studio overview says
  "Step 19 … 독립 리뷰 진행 중". The QA pages do not carry that caveat (M4).
- **Facts spot-checked against `AGENTS.md`.** All match:
  - H-002 56 px;
  - H-010 0.00–1.49;
  - windup 0.12.0 / 0.45 s;
  - NEAREST 2026-08-17;
  - the bot 9:16 vs 4:58;
  - $11,354 → $6,193 ("절반");
  - the offline cap 0.7 h (9 Momos);
  - the `int()` 1 ms with 20 failures;
  - the 0.133 s delta cap;
  - FPS 5.1–7.8;
  - 26 silent versions;
  - load 5 s measured as 0.8 s;
  - `test_pickaxe` nine days;
  - the 2026-09-01 schema bump;
  - Fun First 10/30/60/180 s (`popcorn-glory/FUN_FIRST.md`);
  - the sparkle at ticks 360/60 (`SCENARIOS.md`);
  - Step 19's 19.90/19.86/14.8/1.00× (`gamo-studio-artifacts/step19/run3.log`: 19.895, 19.86, 14.783, 0.997).
  - The audio-at-speed rule agrees with `PRESENTATION.md` and `TIME_DOMAINS.md`, though it cites neither.

### 5. No backend or write endpoint; no unrelated game or runtime change; nothing private; manifests generated; provenance — **MET, with M2 to harden**

- **No backend.** The generator runs at build time only. The site stays a static export, with no fetch, form or
  endpoint added.
- **No unrelated changes.** The changed files are `web/` (doc page, two shared components, scripts, the generated
  manifest), the two Markdown folders, one `AGENTS.md` rule, and Studio's `TESTS.md`, `Progress.md`, `ROADMAP.md` and
  the browser script. `CLAUDE.md` still imports `AGENTS.md`, unchanged.
- **The manifest.** `doc-groups.json` is regenerated by every build and dev start, and equals a fresh build. It is
  committed, like the repository's other generated JSON.
- **Sources referenced, not copied.** The roadmap, lessons and commands pages are built from their canonical files at
  build time, under provenance lines.
- **The publication boundary has a hole for symlinked pages (M2).** No such page exists today: all 17 are regular
  files, mode 100644.

---

## 3. Findings

### Blocker / High

None.

### Medium (non-blocking; fix before the completion report)

**M1 — On a phone, tapping a page in the sidebar shows nothing new: the article now starts two screens down.**
- **Cause.** Below 860 px the sidebar is static, above the article. The two groups add 730 px to it: QA is 287 px,
  GAMO STUDIO 399 px, plus margins.
- **Before this change.** Hiding the two groups in the same build puts the article top at y = 819 on an 844 px screen.
- **Now.** The sidebar is 1,517 px and the article top is at y = 1,549. `go()` calls `scrollTo({top: 0})`, so after
  every tap the phone shows the top of the sidebar, unchanged.
- **Why the builder's check passed.** Its only mobile assertion is `sidebar width ≤ 390`.
- **Reproduce.** `evidence/scripts/sbh.cjs` → `{"contentTopNow":1549,"contentTopWithoutNewGroups":819,"viewport":844}`.
  `reviewer-browser-*.txt` fails "mobile: after tapping a page in the sidebar, its text is on screen".
- **Fix.** Either:
  - in `DocShell.go()`, and on `hashchange` when the viewport is ≤ 860 px, scroll `.main` into view instead of the
    page top; or
  - collapse the groups on mobile (for example `<details>`, open for the current group).

  Then add a browser check that after a tap the article's h2 is inside the viewport.

**M2 — A page that is a symlink is published from wherever it points.**
- **The gap.** `collectGroup` reads every `*.md` in `qa-docs/` and `gamo-studio/doc/` with `readFileSync`, which
  follows symlinks.
  - `source:` and links go through `insideRepo` with a realpath check, and a test covers the `source:` case.
  - The pages themselves get no such check.
- **Reproduce.** `evidence/edge-cases.txt` E21: `qa-docs/leak.md → <outside>/private.md` builds with `problems: []`
  and publishes `TOKEN=not-for-the-site`. Redaction only removes paths and e-mail.
- **Why it matters.** Pages builds run on K12 (`build:pages`, `deploy/publish.sh`). A committed symlink, deliberate or
  accidental, could publish any readable local file, such as `~/.config/gamo/secrets.env`.
- **Related crash.** A folder named `x.md` crashes the generator with `EISDIR` instead of reporting a problem (E20).
- **Fix.** `lstat` each entry, refuse anything that is not a regular file (`unsafe_page`), and run `insideRepo` on its
  realpath. Add a fixture test like the existing `source:` symlink test.

**M3 — The authoring guide on the site does not work as written.**
- **(a) The metadata example fails the build.**
  - Copied verbatim from `qa-docs/01-overview.md`, the documented front-matter block fails with four problems
    (`evidence/metadata-example.txt`): `order is not a number: 40            # 작은 수가 먼저 …`, two `bad_id`, and
    `missing_source`.
  - The cause: the parser skips only lines that *start* with `#`, so a trailing `# comment` becomes part of the value.
- **(b) Links inside code are rewritten.**
  - `resolveLinks` rewrites links inside inline code and fenced code.
  - The rendered overview therefore says "다른 페이지로의 링크는 상대 경로 그대로 쓴다(`[교훈](#qa-lessons)` → 사이트
    안 링크)". The example shows the opposite of the instruction it illustrates. It was found by the
    rendered-text check, E1.
  - A hypothetical link inside a code fence stops the build with `missing_link` (E2), so the guide cannot show an
    example that points at a page that does not exist yet.
- **Fix.**
  - Either move the comments onto their own lines, or strip ` #…` that follows whitespace.
  - Skip fenced blocks and code spans in `resolveLinks`. This also keeps `source:` heading demotion out of code
    fences.
  - Test both cases.

**M4 — Status and count claims go beyond the evidence.**
- **(a) The command count.** The commit message and `gamo-studio/Progress.md` say "the command index: **120**
  commands". The generated page, `COMMANDS.md` and the live registry all have **119**
  (`evidence/registry-vs-command-index.txt`).
- **(b) Step 19 (#215) is shown as verified while it is open and unreviewed.** `ROADMAP.md` says "open (built; matrix
  passing; independent review next)". Yet:
  - `qa-docs/06-performance-audio.md` labels `timescale.run` "검증됨";
  - `qa-docs/05-time-scale.md` presents its measurement table with no review caveat.
  - The numbers are real (run3.log), and the Studio overview correctly says "구현·검증됨, 독립 리뷰 진행 중".
- **(c) Step 16 (#212).** `gamo-studio/doc/01-overview.md` says "Step 12–17 완료 (독립 리뷰 통과)" while #212 is
  "open → closing".
- **(d) Inconsistent "verified" wording.** Elsewhere a Studio row is "검증됨 (독립 리뷰)" or plain "검증됨" without a
  rule, so a reader cannot tell builder-verified from independently reviewed.
- **Fix.**
  - Correct 120 → 119.
  - Write "검증됨 (빌더 측정, 독립 리뷰 대기 — #215)" on the Step 19 rows and the table.
  - Use one wording for independently reviewed versus builder-verified.

### Low

**L1 — Mobile pages scroll sideways.** On a 390 px screen, `qa-lessons` (413 px), `studio-roadmap` (432) and
`studio-commands` (413) scroll horizontally. The cause is the bare `https://github.com/…/defect-history.md`-style URLs in
the generated provenance lines (`evidence/mobile-overflow.txt`). Fix: emit `[file](url)` or add
`overflow-wrap: anywhere` to `.content a`.

**L2 — The counter-examples are missing, and lessons have no status.**
- **Counter-examples.** The issue asks to verify "70 historical cases **and 13 counterexamples**". `D-1…D-13`
  ("Evidence against over-generalising") appear nowhere in the QA group. They are exactly what stops a lesson being
  over-generalised into a shared rule.
- **Per-lesson fields.** The full set the issue lists (cause, evidence, regression test, status) exists only for
  H-001. The index has no status column. That is acceptable for an index, but nothing on the site says which lessons
  already have a verified check.
- **Fix.** Generate a counter-example section from §D. Optionally add a status column driven from `LESSONS.md` or a
  small status table.

**L3 — Test gaps.**
- **Mutants that survive the unit tests (§4):**
  - a missing picture (M6);
  - an unknown `generate:` (M7);
  - a missing `source:` (M8);
  - the lessons index's requirement column (M9);
  - an empty command index (M10b; the browser check's `>100 rows` would see it);
  - the label tie-break (M17);
  - stale copied pictures (M18);
  - the file-name id check (M21);
  - link checks inside a `source:` document (M24);
  - `Markdown.jsx` accepting any URL scheme (K1, invisible to every test). The renderer is shared with the Decisions
    page and Motorio's documents, whose text never passes through the generator.
- **Unasserted cases.**
  - An edit's body change is not asserted.
  - A Korean file name is untested. It is refused with a clear message (E6).
- **Test hygiene.**
  - Every run leaves 7 `doc-groups-*` folders in `os.tmpdir()`; 25 from earlier runs were already in `/tmp`.
  - `npm test` in `web/` is run by no CI and no build, the "검사 밖의 검사는 낡는다" pattern from `AGENTS.md`.

**L4 — Front-matter robustness** (`evidence/edge-cases.txt`):
- A CRLF file's block is silently ignored: the metadata is lost, the page falls back to the file-name id, and
  `---\r\ntitle: …` renders as text (E3).
- `order:` with no value becomes 0 (E4).
- `title:` with no value gives an empty sidebar label (E5).
- A duplicate key takes the last value silently (E15).
- `---\n---` swallows text up to the next `---` rule (E16).

None of these publishes anything wrong silently except E3, E4 and E5. Fix: normalise `\r\n`, reject empty values, and
reject duplicate keys.

**L5 — Redaction is narrower than the rule says.** Not redacted:
- `/home/<user>` without a trailing path;
- `/root/…`, `/tmp/…` and Windows `C:\Users\…`;
- addresses ending in `.md`.

The `AGENTS.md` rule states "빌드가 경로와 이메일을 지우고 센다". Nothing leaks today (0 redactions, clean scans).
Either widen the patterns or word the rule as a backstop.

**L6 — Renderer artifacts.**
- Bold text containing a code span renders literal backticks, in `qa-performance-audio` rule 3 and the first
  checklist item of `qa-release-checklist`.
- `\*` and single-asterisk italics show raw in the lessons index (`Step 07\*`, `*press*`) and the roadmap.
- `Markdown.jsx` has no nesting and no italics, so either avoid these in the new pages or strip them in the
  generator's summaries.

**L7 — Two ids depend on file numbering.** The two overview pages have no `id:`, so their deep links are
`#qa-01-overview` and `#studio-01-overview`. Renumbering the files breaks them. Fix: `id: overview` in both.

**L8 — Content nits.**
- `qa-docs/02-lessons.md` step 1 says to write the lesson in "그 게임의 `AGENTS.md`". Only the root `AGENTS.md`
  exists.
- `gamo-studio/doc/05-clock-replay.md` lists the modes as `step` / `engine-fixed-step` / `max`. The contract has
  `realtime`, `engine-fixed-step`, `step` and `max`, where `max` is a speed and `realtime` is the session default.
- `replay.record` is `replay.record.start` / `.stop` in the registry.
- H-001's "이슈 #187" is not a link.
- Same-page anchors (`[x](#section)`) pass the generator and are dead on the site (E7).
- The dev instructions say `npm run docs:groups && npm run dev`, which is redundant because `dev` already generates.
  They do not say that edits during `next dev` need `npm run docs:groups` again.

**L9 — The builder's browser check is weaker than its description in `TESTS.md`.**
- It stops at the first timeout with exit 2 and reports no per-check results. Under the DocShell mutant it printed
  only `CRASH`.
- It scans 4 of the 17 pages for local paths.
- On mobile it asserts width only.
- It visits only Motorio among the 9 doc sites that the `DocShell` change touches.

### Info (not #229)

- `~/Workspace/download/motorio-img.png` is in Motorio's published design and decision chunks (commit `69bc4060`),
  already noted by the builder.
- `/doc/` client bundle: the chunk carrying all 17 page bodies is 139 KB (50 KB gzip). Static HTML holds only the
  first page, as before.

---

## 4. Mutations

Generator mutants (`evidence/scripts/mutate.mjs`, `mutate2.mjs`):
- Each mutant edits `web/scripts/doc-groups.mjs` with an anchor asserted to match exactly once.
- Each runs `node --test scripts/test/doc-groups.test.mjs` and is then restored.
- `git diff` was empty after every run.

| # | Mutation | Unit tests |
|---|---|---|
| M1 | duplicate-id check removed | caught |
| M2 | `order` ignored in the sort | caught |
| M3 | `insideRepo` accepts anything | caught (2 tests) |
| M4 | realpath (symlink) check removed | caught |
| M5 | any URL scheme passes | caught |
| M6 | missing picture not refused | **missed** |
| M7 | unknown `generate:` ignored | **missed** |
| M8 | missing `source:` not refused | **missed** |
| M9 | lessons index loses the requirement column | **missed** |
| M10 | (invalid: syntax error, replaced by M10b) | — |
| M10b | command index emits no rows | **missed** (unit) |
| M11 | e-mail not redacted | caught |
| M12 | unknown front-matter keys accepted | caught |
| M13 | manifest written despite problems | caught |
| M14 | BOM not stripped | caught |
| M15 | cross-group links not resolved | caught |
| M16 | ids not namespaced | caught (2) |
| M17 | label tie-break removed | **missed** |
| M18 | stale pictures kept | **missed** |
| M19 | path redaction not counted | caught |
| M20 | a picture may come from anywhere in the repository | caught |
| M21 | bad id from the file name accepted | **missed** |
| M22 | heading title ignored | caught (2) |
| M23 | source headings not demoted | caught |
| M24 | links of a `source:` document not checked | **missed** |
| M25 | lessons index keeps only single-date entries | caught (count 70) |

Total: **16 of 25 valid mutants caught.**

Component mutants (rebuilt with `npm run build`, served, then the builder's browser check):

| # | Mutation | Builder's browser check |
|---|---|---|
| D1 | `DocShell` without the `hashchange` listener | caught (timeout, exit 2) |
| K1 | `Markdown.jsx` `linkTarget` accepts any scheme (`javascript:`) | **missed**: ALL PASS |
| K2 | `Markdown.jsx` no longer renders `[t](href)` | caught (exit 2) |

All component files were restored with `git checkout` after each run.

## 5. Owed before closing #229

1. Fix M1–M4, or record why not.
2. Push. Then check the live `gam0.vercel.app/doc/` and `7bvcxz.github.io/gamo/doc/`:
   - the groups;
   - a deep link and reload;
   - back and forward;
   - the GitHub links, which point at `blob/main/qa-docs/…` and only exist after the push.

   Report the build/push and the live verification separately.
3. Post the Korean completion report on #229. The issue requires paths, test evidence, the public URL status, the
   commit SHA, limitations, and the add/edit/delete workflow.

## 6. Cleanup

- My two HTTP servers (`:18731`, `:18732`) and the mutant and end-to-end servers (`:18733`) were stopped by PID; the
  ports were confirmed free.
- I deleted the 7 temp folders my first test run left in `/tmp`; later runs used my scratch directory.
- The review worktree was removed with `git worktree remove`, after unlinking the `gamo-studio/node_modules` symlink
  that I had pointed at the builder's `node_modules`.
- I deleted my scratch directory.
- Kept: `REVIEW.md`, `evidence/`, `SHA256SUMS`.

SHA-256 of the report file: `cc270c5c18ad7d732e0a98d92af05eb1d6b26b5cfcc5c012ecf7405aaf9c13f4` (archive `~/Workspace/gamo-studio-artifacts/step11s/review/REVIEW.md`).
