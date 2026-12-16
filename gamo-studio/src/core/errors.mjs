// Stable error codes (ADR-0004). A StudioError carries one; everything else becomes E_INTERNAL.
export const ERROR_CODES = Object.freeze({
  E_SCHEMA: 'input or output does not match the command schema',
  E_UNKNOWN_COMMAND: 'no command with that id',
  E_UNSUPPORTED: 'the capability is not supported by this Studio, session or game',
  E_PERMISSION: 'the command needs a permission the caller or session does not have',
  E_SESSION: 'the session does not exist or is not in a state that accepts this command',
  E_BUSY: 'the gateway or the front end is at its bound of calls in flight: nothing ran; call again when an earlier call has answered',
  E_TIMEOUT: 'the command did not finish in time',
  E_CANCELLED: 'the command was cancelled',
  E_REVISION: 'the target changed since the revision the caller named',
  E_TICK_PAST: 'an input was addressed to a tick that has already run',
  E_CLOCK_OVERRUN: 'the clock fell behind further than the session policy allows',
  E_CLOCK_GUARD: 'the game changed an engine time knob (Engine.time_scale, the physics rate) under Studio\'s clock',
  E_VERSION: 'incompatible registry, protocol, SDK or adapter version',
  E_PATH: 'a path is outside the allowed roots',
  E_RUNTIME: 'the game runtime failed',
  E_CHECK_FAILED: 'a check or gate ran to completion and its verdict is fail (the report is in details)',
  E_NOT_RUN: 'a gate judged nothing: no required check was selected and run (the report is in details)',
  E_INTERNAL: 'a Studio defect',
});
// Exit codes per ADR-0011.
// Every error code has an explicit exit code (a test checks the two tables match).
export const EXIT_CODES = Object.freeze({ ok: 0, failed: 1,
  E_CHECK_FAILED: 1, E_REVISION: 1, E_CANCELLED: 1,
  E_SCHEMA: 2, E_UNKNOWN_COMMAND: 2, E_VERSION: 2, E_PATH: 2, E_TICK_PAST: 2,
  E_UNSUPPORTED: 3, E_PERMISSION: 4,
  E_SESSION: 5, E_BUSY: 5, E_RUNTIME: 5, E_CLOCK_OVERRUN: 5, E_CLOCK_GUARD: 5,
  E_TIMEOUT: 6, E_NOT_RUN: 7, E_INTERNAL: 10 });

export class StudioError extends Error {
  constructor(code, message, details) {
    if (!(code in ERROR_CODES)) throw new TypeError(`unknown error code ${code}`);
    super(message ?? ERROR_CODES[code]); this.code = code; this.details = details;
  }
}
export const exitCodeFor = (envelope) => (envelope.ok ? 0 : (EXIT_CODES[envelope.error?.code] ?? EXIT_CODES.failed));
