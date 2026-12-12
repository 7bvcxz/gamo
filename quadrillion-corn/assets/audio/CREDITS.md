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
| `wind_loop` | 9 s seamless low-passed noise bed at 22.05 kHz, equal-power crossfaded seam |

Level policy: one-shots peak at about -3 dBFS before the buses; the wind bed peaks near -18 dBFS and is played
about -17 dB below that. `tools/audio/audit.py` checks peak, DC offset, clipping, the loop seam and length.
