// One list of time-relevant code patterns for the time-domain lint and the engine-fixed-step
// eligibility lint (Step 08 review M-4: the two disagreed on `process_mode = 3`).
export const WALL_READ = /Time\.get_ticks_(msec|usec)|Time\.get_unix_time_from_system|Time\.get_(datetime|date|time)_[a-z_]*from_system|OS\.get_ticks_(msec|usec)|OS\.get_unix_time|OS\.get_system_time/;
export const PROCESS_ALWAYS = /PROCESS_MODE_ALWAYS|PROCESS_MODE_WHEN_PAUSED|process_mode\s*=\s*[23]\b|set_process_mode\(\s*[23]\s*\)|\.?set\(\s*["&]*"process_mode"\s*,\s*[23]\b/;
export const TIME_SCALE_WRITE = /\.time_scale\s*[-+*/]?=(?!=)|Engine\.set_time_scale\(|\.set\(\s*["&]*time_scale"/;
export const FRAME_COUNTER = /Engine\.get_(physics|process)_frames\(|Engine\.get_frames_drawn\(|get_tree\(\)\.get_frame\(/;
export const FRAME_AWAIT = /await\s+get_tree\(\)\.(process_frame|physics_frame)|await\s+RenderingServer\.frame_(post|pre)_draw|await\s+[^#\n]*\.timeout\b/;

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
