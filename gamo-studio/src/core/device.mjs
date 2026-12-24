// The device a session is (Step 34): what a game asks before it lays itself out for a thumb. Absent means a desktop, as every session was
// before, and nothing of a desktop session's identity, recordings or checkpoints changes.
//  - Web: Chromium's own emulation of a phone (Playwright: a touchscreen, a mobile page, its pixel ratio, a phone's user agent).
//  - Native: the engine is told that it has a touchscreen (Input.emulate_touch_from_mouse is what DisplayServer.is_touchscreen_available()
//    answers from where the display has none of its own), before any game code runs; a mouse Studio sends stays a mouse. It is no phone:
//    OS.has_feature("mobile") and the web's features stay false there.
// Neither is a phone. What only a phone shows (its browser's bars, a real finger's drift, its speed) is not seen here.
import { StudioError } from './errors.mjs';

export const DEVICE = { enum: ['desktop', 'touch'], description: 'the device the session is: touch gives the game a touchscreen (Web: a phone emulated by Chromium; native: the engine reports one, but it is no phone). Default desktop' };
export const DEVICE_SCALE = { type: 'number', minimum: 1, maximum: 4, 'x-unit': 'device pixels per page pixel', description: 'Web touch sessions only: the phone\'s pixel ratio (default 1; a phone has 2 to 3, and drawing costs as much more)' };
export const PHONE_VIEWPORT = '390x844';

/** What a session's device is, from what was asked for, or null for a desktop. */
export function deviceOf({ device = 'desktop', device_scale } = {}, runtime) {
  if (device !== 'touch') { if (device_scale !== undefined) throw new StudioError('E_SCHEMA', 'device_scale is a touch device\'s pixel ratio: ask for device touch'); return null; }
  if (device_scale !== undefined && runtime !== 'web') throw new StudioError('E_UNSUPPORTED', 'a native window has no pixel ratio of its own: device_scale needs runtime web', { runtime });
  return runtime === 'web' ? { kind: 'touch', scale: device_scale ?? 1, emulated: 'chromium' } : { kind: 'touch', emulated: 'engine' };
}
/** The device of a recording or a checkpoint as the input of the native session that opens it: {} for a desktop. What was made on a phone emulated by Chromium opens a native touch device: no page, no pixel ratio, no phone's user agent. */
export const deviceInput = (d) => (d?.kind === 'touch' ? { device: 'touch' } : {});
/** The kind of device a header names: every one from before Step 34 is a desktop's. */
export const deviceKind = (d) => d?.kind ?? 'desktop';
