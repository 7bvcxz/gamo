// The slow capture's repeats, said as they happened (corn-speed-28 E; Step 28 time QA D3 and its round-2 reopen).
// capture.frames reports `repeated`: frames that show a tick already shown. Three different things are counted there, and
// the label names each from the frames themselves:
//  - the paused tick shown as the capture began: the first frame drawn after the resume can show the tick the session was
//    paused on, which was on screen before the capture; capture.frames flags that frame a repeat (and, being the first
//    frame of the capture, also fresh — so repeated + fresh can be one more than the frames);
//  - the first tick drawn again: frames after the first that still show the first frame's tick;
//  - ticks drawn twice while running: a later frame that shows the tick the frame before showed (the host drew faster than
//    the game ticked).
// Round 1's label called all of them the paused tick; round 2's first fix counted the paused-tick frame as "while running"
// (7 drawn again: 1 of the first tick, 6 while running, where the frames show 5 ticks drawn twice while running).
/** x: { repeated, ticks: [tick of each frame, in order] } (capture.frames). Returns the label, or '? repeats'. */
export function slowRepeats(x) {
  if (!x?.ticks || typeof x.repeated !== 'number') return '? repeats';
  const t = x.ticks.map(Number);
  let firstAgain = 0; let running = 0;
  for (let i = 1; i < t.length; i++) {
    if (t[i] !== t[i - 1]) continue;
    if (t[i] === t[0]) firstAgain += 1; else running += 1;
  }
  const paused = Math.max(0, x.repeated - firstAgain - running);
  return `${x.repeated} reported as repeats: ${paused} the paused tick shown as the capture began, ${firstAgain} the first tick drawn again, ${running} ticks drawn twice while running (the host drew faster than the game ticked)`;
}
