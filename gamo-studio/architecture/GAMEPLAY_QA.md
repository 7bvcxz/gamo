# GAMO Studio — Gameplay QA, autonomous legal play and balance (normative, Step 22)

A gameplay bot plays a game the way a player can: it **observes** through read commands and **acts** through the
game's legal input actions, at exact ticks, recording every action in a replay. A run is **measured**: where the time
went, where the presses went, where it got stuck. Balance runs the same bot on **data variants** over **common seeds**
and compares them. A measure is a proxy, not proof of enjoyment: people playing are the gap Studio states, never
fills. Commands: `COMMANDS.md` (`play.*`, `balance.*`). Contract: `contracts/play-policy.schema.json`. Tests:
`TESTS.md` Step 22.

## 1. What a bot may do

| May | Never |
|---|---|
| read the state (`state.get`), the entities (`entity.inspect`, `entity.list`), the events (`events.since`), the game's data for its walls (`content.get`) | set state, add currency, teleport, take a fixture or a test control |
| hold or tap the game's own input actions (`input.batch`), scheduled at exact ticks | press anything the policy does not name |
| pause between decisions (the session is stepped: no tick runs while it decides) | decide on information a player could not have |

The contract has no field for anything else: a policy with an unknown field is refused, and so is a predicate that is
not exactly one of `all`, `any`, a state `path`, an `entity`'s `field` or an `event` count (the last three with `op`
and `value`). A run says what it was:
- **legal input**: no fixtures; observation by read commands only; stepped and headless;
- **earned**, or a **variant** of the data (not the shipped game).

## 2. Policies

A policy is data: `<adapter>/play/policies/<id>.json` (`studio.json` `play.dir`), or the Studio home's.

| Field | What it says |
|---|---|
| `decision_ticks` | game ticks between decisions; the decided actions hold that long |
| `player`, `movement` | the player's entity, and the four movement actions |
| `obstacles` | the arena and the rectangles read from the game's data for the current level (`content.get`), inflated by the player's half size |
| `goals` | in order: a condition (state, an entity field, an event count) and a target (a named entity, or the nearest of a kind) |
| `extras` | an action now and then while moving (the reference dashes every 9 decisions) |
| `done`, `max_ticks` | when the play has finished, and its bound |
| `milestones` | events (with a count) or conditions marking progress |
| `reward_events`, `upgrade_events`, `resources` | what counts as a reward, an upgrade and a resource |
| `tie_band`, `explore` | the seeded choices: near-ties broken by the seed; with probability `explore` a fresh choice — every one, after each target is gone — takes any target of its kind |

**One decision:**
1. take the first goal whose condition holds, and its target;
2. find a path with A* on a grid over the obstacles (8 neighbours, no corner cutting);
3. steer toward the farthest path point within a look-ahead;
4. hold the movement actions whose component passes a dead zone.

**Recovery:** a player inside an inflated obstacle steps out to the nearest free cell first, and after a stuck
decision it follows the very next waypoint with a small dead zone. The reference run that motivated this held
"right" into a wall's corner for 2,856 ticks.

**A seed is one player.** The same seed gives the same choices, so configurations are compared over common seeds.
The reference policy explores (0.3): seeds 1–4 finish the round in 384–516 ticks.

## 3. A run

`play.run` starts a fresh session (stepped, headless), or a session of a data variant, and records a replay from tick 0.
Every decision interval it:
1. observes;
2. checks `done`;
3. decides;
4. schedules the actions on the next tick;
5. advances the interval.

**Each decision records:**
- its tick, and the tick its input takes effect;
- the wall time it took, and the time since the start;
- the player's position, the goal and the target;
- the actions;
- the path length against the straight line;
- whether the previous decision moved (stuck when it held a move and moved under `stuck_px`).

**The run controls:**
- `play.pause` / `play.resume`: pause and resume between decisions; no tick runs while paused;
- `play.inspect`: a running play's tick, last decisions and the game state, or a finished play's summary;
- `play.report`: the report and the decision log;
- `play.replay`: plays the replay again from a fresh session at 1x, 10x, 20x or max, through `replay.play`, and says
  whether each is the same game tick by tick (`E_CHECK_FAILED` otherwise).

## 4. Measures

| Measure | How |
|---|---|
| milestones | the first tick each event count or condition held |
| time to first action, reward, upgrade | the first decision that pressed, the first reward event, the first upgrade event. **Unsupported**, said as such, when the game has none: the reference has no upgrades |
| phases | from the start to each milestone in turn, and to the end. Per phase: ticks, share, decisions, stuck and idle ticks, presses, and the worst detour (path ÷ straight line) |
| bottleneck | the longest phase when its share reaches `bottleneck_share` (0.35), with a cause and advice: **unreachable** (over a quarter of it with no path to the target: the data walls it off, so that part cannot be finished as it stands), **stuck** (over a quarter of it pressing into something), **detour** (a path ≥ 1.5 times the straight line), **waiting** (nothing to do), or **distance** |
| idle work | decisions with nothing to press |
| input burden | presses in total, per reward and per milestone; the longest run of the same input |
| failure recovery | stuck episodes, their ticks, the mean recovery, the unrecovered. An episode is recovered only by a decision that moves; one that ends idle (no path, no target) is given up and counted unrecovered |
| resource conservation | per declared resource, start + gained − spent = end |
| throughput | rewards per 1,000 ticks, overall and in the **endgame**: the last phase that was played to a milestone (not the few ticks after the last milestone before the run notices it is done); in an unfinished run, the phase being played |
| decision latency | in game ticks (observation → effect: 1 when stepped) and in wall time (p50, p95, max) |

**Every report also says:**
- **human playtest: not run.** Fun, clarity and frustration need people;
- **judgment: not run.** An independent judgment (a person, or an agent in a separate context) can review the report as
  gameplay-QA or balance-QA through `team.packet` (Step 20). No paid model is called.

## 5. Balance

**`balance.simulate`** runs the policy on the base data and on each variant, over the same seeds.
- **A variant** is a list of JSON-pointer changes to the game's declared data files, named as `content.*` names them
  (`file`: `content`, `strings`…; default `content`). It is checked by `content.validate` before anything runs — by
  `session.start` too, whoever calls it.
- **It applies to the session copy** (`session.start content_variant`), before the copy is hashed: the variant's
  `source_tree_sha256`, identity, replays and checkpoints are its own.
- The copy is changed through own data only: a pointer through `__proto__`, `constructor`, `prototype` or an array's
  `length`, a path that does not exist, or a file outside the game is refused.
- A variant play keeps its replay but `play.replay` refuses it (it replays against the shipped game, which is not the
  variant's); a balance run keeps no replay unless `record` is asked for.
- **The repository's data is never written.**

The result has:
- a row per configuration and seed;
- a table per measure: mean, min and max per configuration, the change against the base, and whether the seeds are
  common;
- each configuration's bottleneck.

**`balance.compare`** compares two configurations of one simulation, or two simulations, measure by measure. It
refuses when the seeds differ, when the player differs (policy id or hash) or when the run limit (`max_ticks`)
differs — another bot or another run length is not a game-balance change — and names the policy it compared.

**`balance.sweep`** varies one data value over a list and gives each value's measures and bottleneck.

**Reproducible:** sessions are stepped and the bot is seeded, so the same seeds give the same numbers, run again.

## 6. The acceptance on the reference

| What | Result | Evidence |
|---|---|---|
| a fresh run, legal input, autonomous progress | the collector plays both levels: 5 milestones; 384 ticks (seed 2); earned; no fixture | T-PLAY-RUN; `step22/` |
| 1/10/20 replay equivalence | the recorded play replayed at 1x, 10x and 20x: equal state, inputs and events on all 384 ticks | T-PLAY-REPLAY |
| a seeded bottleneck found | a variant makes level 1's block a tall wall (`[300, 20, 40, 300]`): every run's bottleneck is the level-1 phase, cause **detour**, with its advice; the base has none | T-PLAY-BALANCE |
| reproducible before/after tuning | the tuned wall (`[300, 20, 40, 180]`, a gap) against the tall one over common seeds: fewer ticks; re-run, the same numbers | T-PLAY-BALANCE |
| the human-playtest gap and an actionable report | every report states it; the bottleneck carries advice | §4 |

**Found on the way:** in the tall-wall variant, the coin the wall covered was collected at tick 1, by the wall. The
reference's `_on_coin` does not check that the body entering a coin is the player; no shipped data puts a coin inside a
block, so it is latent. It is reported, not changed here: this step does not rebalance or rewrite games.

## 7. Not done, stated

- **Policies are per game.** The reference's is a 2D collector with walls from its data. Other games' policies come with
  their adoption (Steps 27–30).
- **Live pace is not built.** A running clock with decisions racing it was left out, because every acceptance claim
  needs stepped, exact play. The latency it would measure is reported as 1 game tick (stepped) plus the wall time of
  deciding.
- **No AI judge.** No model is called, and an agent's judgment is a team review (Step 20), not a field this command
  fills.
- **Fun is not measured.** The measures are proxies for Fun First and Minimum Input, Maximum Impact: presses per reward,
  stuck time, detours. They are not those values.
