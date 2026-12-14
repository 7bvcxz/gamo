// Time domains (Step 08). The normative text is architecture/TIME_DOMAINS.md; this table is its
// machine-readable form, served by `time.domains` (a test checks the two agree).

export const DOMAINS = Object.freeze({
  game: 'Advances only when a tick runs: stopped by game holds and Studio pauses, exact at any speed and in step mode. Read as the tick count (or the game\'s own counter); never from a wall clock.',
  'presentation-game': 'Presentation sampled from game time: its phase at tick T equals the 1x phase at T; at high speed frames may skip phases, never shift them (bound in Step 10).',
  'presentation-free': 'Presentation on engine frame time, not bound to ticks: speed- and frame-rate-dependent, paused with the tree. Never evidence of game time; Step 10 binds it or declares it unsupported.',
  'wall-guard': 'Wall time that protects people or the process: accessibility and confirmation timers, watchdogs, QA timeouts. Never scaled, keeps running while game time is paused.',
  'wall-operational': 'Wall time for operations: metrics, logs, file durability, networking, timestamps. Never scaled; never read by a rule.',
});

// What each consumer reads, and how it behaves under pause, speed N and step (TIME_DOMAINS.md §2).
export const CONSUMERS = Object.freeze([
  { consumer: 'simulation rules', domain: 'game', pause: 'stops', speed: 'N ticks per wall tick-period', step: 'exactly the stepped ticks', mechanism: 'the scheduler runs ticks (exact / engine-fixed-step)', test: 'T-CLK-RATE, T-LOOP-EQUIV' },
  { consumer: 'physics', domain: 'game', pause: 'stops', speed: 'same fixed dt, more steps per second', step: 'one physics step per tick', mechanism: '--fixed-fps R with pause gating; never Engine.time_scale', test: 'T-PHY-STEP, T-CLK-TIMESCALE' },
  { consumer: 'AI and pathing', domain: 'game', pause: 'stops', speed: 'per tick', step: 'per tick', mechanism: 'runs inside the tick', test: 'T-LOOP-EQUIV' },
  { consumer: 'cooldowns', domain: 'game', pause: 'stops', speed: 'counted in ticks', step: 'counted in ticks', mechanism: 'tick counters, not create_timer', test: 'T-CLK-DOMAIN' },
  { consumer: 'gameplay timers', domain: 'game', pause: 'stops', speed: 'counted in ticks', step: 'counted in ticks', mechanism: 'tick counters or Timer nodes under the paused tree; never a SceneTreeTimer with process_always', test: 'T-CLK-LINT' },
  { consumer: 'RNG and event ordering', domain: 'game', pause: 'no draws', speed: 'per tick, ordered by (tick, seq)', step: 'per tick', mechanism: 'seeded per run; events stamped with the tick', test: 'T-CLK-ORDER' },
  { consumer: 'input timing', domain: 'game', pause: 'queued for their tick', speed: 'applied at their tick', step: 'applied at their tick', mechanism: 'tick-addressed input queue (CLOCK §5)', test: 'T-INPUT-GESTURE-AT-TICK' },
  { consumer: 'animation and tweens (idle or physics callback)', domain: 'presentation-game', pause: 'frozen at the tick', speed: 'one step per tick; frames may skip ticks', step: 'one step per tick', mechanism: 'engine-fixed-step: the tree runs only in iterations that run a tick, idle phase included (PRESENTATION.md §1); exact-mode games bind advance(dt) at adoption', test: 'T-PRES-PHASE, T-PRES-RUNNING' },
  { consumer: 'animation (cosmetic, on engine time)', domain: 'presentation-free', pause: 'as declared', speed: 'engine time', step: 'engine time', mechanism: 'a node in PROCESS_MODE_ALWAYS or reading wall time', test: 'declared per adapter' },
  { consumer: 'FX: particles', domain: 'presentation-game', pause: 'frozen at the tick', speed: 'one step per tick with a fixed seed; GPU particles only when every frame is drawn', step: 'one step per tick', mechanism: 'engine default; unseeded particles, physics interpolation and GPU particles with skipped draws are reported (presentation.exact)', test: 'T-PRES-FRAME-AT-TICK, T-PRES-CONDITIONS' },
  { consumer: 'FX: shader time', domain: 'presentation-free', pause: 'TIME keeps moving', speed: 'engine time; a uniform set from the tick is presentation-game', step: '—', mechanism: 'the time lint finds TIME in .gdshader, scene shaders and shader code in GDScript strings', test: 'T-PRES-FRAME-AT-TICK control, T-CLK-LINT' },
  { consumer: 'camera and render interpolation', domain: 'presentation-game', pause: 'holds the last tick', speed: 'a drawn frame shows its tick; frames between ticks are repeats with a source_frame', step: 'one frame per tick, repeats between', mechanism: 'no sub-tick interpolation under engine-fixed-step (CLOCK §7 amended); Godot physics interpolation is reported', test: 'T-EVD-ALPHA' },
  { consumer: 'audio triggers (which sound, at which tick)', domain: 'game', pause: 'none fire', speed: 'fire at their tick', step: 'fire at their tick', mechanism: 'a game event at the tick', test: 'T-CLK-ORDER' },
  { consumer: 'audio playback (pitch, time stretch, voices, music loops)', domain: 'wall-operational', pause: 'pauses with the tree (pausable players)', speed: 'heard only at real time under auto (1x outside time.step); never pitch-shifted or time-stretched', step: 'muted under auto', mechanism: 'playback policy on the master bus, TIME_DOMAINS.md §4', test: 'T-PRES-AUDIO, T-PRES-AUDIO-UNPACED, T-PRES-MUSIC' },
  { consumer: 'UI modal (the game\'s own pause or menu)', domain: 'game', pause: 'is a hold reason', speed: 'opens and closes at its tick', step: 'at its tick', mechanism: 'adapter hold() (CLOCK §3)', test: 'T-CLK-HOLD' },
  { consumer: 'UI accessibility and confirmation timers', domain: 'wall-guard', pause: 'keep running', speed: 'never scaled (a toast stays readable at 20x)', step: 'wall time', mechanism: 'wall clock read in a node that runs while paused, classified wall-guard', test: 'T-CLK-DOMAIN' },
  { consumer: 'autosave cadence', domain: 'game', pause: 'no saves', speed: 'N times the writes per wall second at Nx (or wall cadence, declared per adapter)', step: 'per game time', mechanism: 'adapter classifies each periodic write (CLOCK §8)', test: 'T-IO-CADENCE (Step 09)' },
  { consumer: 'save durability (flush, fsync, file timestamps)', domain: 'wall-operational', pause: 'n/a', speed: 'wall', step: 'wall', mechanism: 'the write path', test: 'Step 12' },
  { consumer: 'QA timeouts and watchdogs', domain: 'wall-guard', pause: 'keep running', speed: 'never scaled', step: 'wall', mechanism: 'gateway request timeouts, runner watchdog', test: 'T-RUN-EXIT, T-GW-SERIAL' },
  { consumer: 'metrics and logs', domain: 'wall-operational', pause: 'n/a', speed: 'wall (effective speed = ticks / running wall / rate)', step: 'wall', mechanism: 'monotonic clock (Time.get_ticks_usec, process.hrtime)', test: 'T-CLK-RATE' },
  { consumer: 'networking', domain: 'wall-operational', pause: 'n/a', speed: 'wall', step: 'wall', mechanism: 'not used by any game today; a networked rule would need its own contract', test: '—' },
  { consumer: 'background jobs (loading, threads)', domain: 'wall-operational', pause: 'may continue', speed: 'wall', step: 'wall', mechanism: 'a rule that waits for one is a barrier (CLOCK §5); the reference loads level 2 on a worker thread under deferred_rule_effect', test: 'T-PRES-JOB, T-CLK-BARRIER' },
]);

export const SYSTEM_TIME = 'Studio never changes the system clock or the time the game reads from the system: only game time is scheduled. A game that reads Time.get_unix_time_from_system() sees the host\'s wall time at every speed (T-CLK-SYSTIME).';
export const TIME_SCALE = 'Engine.time_scale alone is not acceleration: it scales delta but not the number of physics ticks, so a 20x time_scale runs 60 ticks per second with dt 20/60 s (different collisions, a game counter at 1x). Studio never uses it and its guard fails a run that changes it (T-CLK-TIMESCALE, T-CLK-GUARD).';
