// What the command log keeps of a call's input (Steps 23/25 re-review R-5). The log (logs/commands.ndjson, written by the
// CLI, the Web Editor and the MCP server in one line shape) replays as a batch, so a call that ran keeps its input whole.
// But it is not a store of whatever was sent: a call refused before it ran (its input did not match, its registry
// version or its command is unknown, it was not permitted, the gateway was full) has nothing to replay, and an input
// beyond a replayable size is not kept either. Such a line holds the input's size and sha256 under `input_omitted`
// instead — five refused 3.5 MB content.get calls added 17.5 MB to the log in one second before this. A replay refuses
// an omitted step by name (batch.run: E_SCHEMA), never running it with some other input.
import crypto from 'node:crypto';

/** A call that ran keeps its input whole up to this many bytes of JSON (the Web Editor's whole request body is 1 MiB). */
export const LOG_INPUT_MAX_BYTES = 1024 * 1024;
/** A call refused before it ran keeps its input whole only up to this (enough to see a typo; a flood costs a line each). */
export const LOG_REFUSED_INPUT_MAX_BYTES = 1024;
/** The codes of a call refused before it ran: by validation, by the registry version or name, by a permission (the
 * registry's ceiling or a front end's policy), or by a full gateway. */
export const NOT_RUN_CODES = Object.freeze(['E_SCHEMA', 'E_VERSION', 'E_UNKNOWN_COMMAND', 'E_PERMISSION', 'E_BUSY']);
/** The key a line carries instead of `input` when the input was not kept. */
export const INPUT_OMITTED = 'input_omitted';

/**
 * The input fields of a log line: `{input}` when it is kept, else `{input: {}, input_omitted: {bytes, sha256, reason}}`.
 * `input` stays an object so every reader of the line shape keeps working; the replay refuses the step by its marker.
 * `env` is the call's envelope (or {ok, error}); a value that cannot be serialised is omitted, with a null digest.
 */
export function loggedInput(input, env) {
  let text;
  try { text = JSON.stringify(input ?? {}); } catch { text = null; }
  const bytes = text === null ? null : Buffer.byteLength(text);
  const notRun = !env?.ok && NOT_RUN_CODES.includes(env?.error?.code);
  const max = notRun ? LOG_REFUSED_INPUT_MAX_BYTES : LOG_INPUT_MAX_BYTES;
  if (bytes !== null && bytes <= max) return { input: input ?? {} };
  return { input: {}, [INPUT_OMITTED]: { bytes, sha256: text === null ? null : crypto.createHash('sha256').update(text).digest('hex'),
    reason: text === null ? 'the input cannot be serialised' : notRun ? `refused before it ran (${env.error.code}) and over ${LOG_REFUSED_INPUT_MAX_BYTES} bytes` : `over ${LOG_INPUT_MAX_BYTES} bytes` } };
}
