// One list of time-relevant code patterns for the time-domain lint and the engine-fixed-step
// eligibility lint (Step 08 review M-4: the two disagreed on `process_mode = 3`).
// A frame rate (Engine.get_frames_per_second, the Performance time monitors: TIME_FPS, TIME_PROCESS, TIME_PHYSICS_PROCESS,
// TIME_NAVIGATION_PROCESS, 0–3 by number) is frames or seconds per WALL second: it changes with Studio's speed and the host
// as a clock read does, so it is one (Step 28 functional QA D8: a rule that read the frame rate passed both lints and
// diverged at 20x). Round 2's D12: the monitor named through its enum (Performance.Monitor.TIME_FPS), a space before the
// parenthesis and a method reference (Engine.get_frames_per_second.call()) are the same reads; an alias of the singleton
// (var e = Engine) is not seen (CLOCK_CONTRACT §6, what the lint cannot see)
export const WALL_READ = /Time\.get_ticks_(msec|usec)|Time\.get_unix_time_from_system|Time\.get_(datetime|date|time)_[a-z_]*from_system|OS\.get_ticks_(msec|usec)|OS\.get_unix_time|OS\.get_system_time|Engine\.get_frames_per_second\b|Performance\.get_monitor\s*\(\s*(Performance\.(Monitor\.)?TIME_(FPS|PROCESS|PHYSICS_PROCESS|NAVIGATION_PROCESS)|[0-3]\s*[)\]])|Performance\.(Monitor\.)?TIME_(FPS|PROCESS|PHYSICS_PROCESS|NAVIGATION_PROCESS)\b/;
export const PROCESS_ALWAYS = /PROCESS_MODE_ALWAYS|PROCESS_MODE_WHEN_PAUSED|process_mode\s*=\s*[23]\b|set_process_mode\(\s*[23]\s*\)|\.?set\(\s*["&]*"process_mode"\s*,\s*[23]\b/;
export const TIME_SCALE_WRITE = /\.time_scale\s*[-+*/]?=(?!=)|Engine\.set_time_scale\(|\.set\(\s*["&]*time_scale"/;
export const FRAME_COUNTER = /Engine\.get_(physics|process)_frames\(|Engine\.get_frames_drawn\(|get_tree\(\)\.get_frame\(/;
export const FRAME_AWAIT = /await\s+get_tree\(\)\.(process_frame|physics_frame)|await\s+RenderingServer\.frame_(post|pre)_draw|await\s+[^#\n]*\.timeout\b/;

/**
 * A line of GDScript code in the one call form the patterns are written for (Step 28 functional QA round 3, R3-F1): no
 * space before a call's parenthesis (`Engine.get_physics_frames ()` passed both lints while `Engine.get_physics_frames()`
 * was refused) and a method reference called through its Callable (`Engine.get_physics_frames.call()`, `.callv([])`) as the
 * call itself, and no space around a member's dot (`Time .get_ticks_msec()`, round 4's R4-F2) (`.callv([args])` as `(args`, so `get_monitor.callv([0])` is `get_monitor(0]` and the monitor pattern takes
 * `0]` as it takes `0)`: round 3's D17). Matching only — the line's text in a finding is the original.
 */
export function callForm(code) {
  return code.replace(/([\w)\]])\s*\.\s*([A-Za-z_])/g, '$1.$2').replace(/\.callv\s*\(\s*\[/g, '(').replace(/\.call\s*\(/g, '(').replace(/([\w)\]])\s+\(/g, '$1(');
}

/** A GDScript line without its comment (a "#" inside a string is not a comment). */
export function stripComment(line) {
  let q = null;
  for (let i = 0; i < line.length; i++) {
    const c = line[i];
    if (q) { if (c === '\\') { i++; continue; } if (c === q) q = null; continue; }
    if (c === '"' || c === "'") { q = c; continue; }
    if (c === '#') return line.slice(0, i);
  }
  return line;
}
