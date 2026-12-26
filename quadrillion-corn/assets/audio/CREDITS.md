# Audio provenance

Every file in this folder is **original**, synthesised by `tools/audio/build_sfx.py` from nothing but the
Python standard library (sine/noise generators, filters, envelopes; fixed seeds so a rerun writes the same
bytes). No recordings, no samples, no downloads — so there is nothing to license. Released CC0.

| File(s) | What it is |
|---|---|
| `hit_1..3` | a sickle meeting a stalk: band-limited noise swish + a short low thump (three variants) |
| `swing_1..2` | blade through air: noise band that sweeps down |
| `step_1..3` | soft footfall on grass (low-passed noise) |
| `drop_1..2` | a cut ear falling: short falling sine + a tiny click |
| `pickup_1..3` | two soft rising notes |
| `sale_1..2` | a small bell, two partials |
| `key` | four-note rising bell arpeggio (C E G C) |
| `upgrade` | three ascending bell notes |
| `gate` | a wooden creak and a thunk |
| `pop_1..2` | a kernel popping: click + short sweep |
| `ui_tap` / `ui_open` / `ui_close` | 70 ms soft ticks |
| `leaf_1..2` | a few tiny rustles, rare accents over the bed |
| `tool_pitchfork` `tool_knife` `tool_boomerang` | a stab with a short ring of the tines; a bright slice; a beating whirr |
| `tool_grenade` `tool_cannon` `tool_laser` | launch at 0 and arrival at 1/6 s: a hollow thump and a burst; two deep booms; a charge that rises and a beam that falls |
| `tool_airstrike` `tool_giant_bomb` | a propeller that passes overhead at 1/6 s and five pops; a falling whistle and one long blast |
| `rake` / `vacuum` | five short scrapes; a breath of air that rises |
| `golden_found` | an open fifth of high bells (E B E B) with a shimmer, 0.95 s: higher and longer than any other bell here |
| `golden_pickup` | two of the same bells |
| `wind_loop` | 9 s seamless low-passed noise bed at 22.05 kHz, equal-power crossfaded seam |

Level policy: one-shots peak at about -3 dBFS before the buses; the wind bed peaks near -18 dBFS and is played
about -17 dB below that. `tools/audio/audit.py` checks peak, DC offset, clipping, the loop seam and length.
