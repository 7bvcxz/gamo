// Step 17: the reference game's data-format migrations (the game's own: Studio runs them, it does not know the
// formats). Each step takes a document of `from` and returns one of `to`; content.migrate chains them.
//
// gamo-content 1 → 2: version 1 counted the dash cooldown in seconds (`dash_cooldown_s`) and named the exit's
// price `coins_needed`; version 2 counts game ticks (60 a second: the time contract) and calls it `price_coins`.
// gamo-content 2 → 3: version 3 adds the wallet's cap (`player.wallet_max`, Step 18). A version-2 file had none, and
// the game's own default for a missing cap is 99, so the step adds 99: a migrated game plays as it did (Step 17
// review M-5: the cap had been added to version 2 itself, which broke every shipped version-2 file).
export const migrations = {
  content: [
    {
      from: 1,
      to: 2,
      migrate(doc) {
        const out = structuredClone(doc);
        const { dash_cooldown_s: s, ...player } = out.player;
        const ticks = Math.round(s * 60);
        // a cooldown that would round to nothing is refused, not silently turned off (review L-6)
        if (s > 0 && ticks === 0) throw new Error(`dash_cooldown_s ${s} is less than half a tick: it would round to 0 ticks (no cooldown)`);
        out.player = { ...player, dash_cooldown_ticks: ticks };
        const order = ['id', 'speed_px_s', 'dash_speed_px_s', 'dash_ticks', 'dash_cooldown_ticks'];
        out.player = Object.fromEntries(order.map((k) => [k, out.player[k]]));
        out.levels = out.levels.map((l) => {
          const { coins_needed: price, ...exit } = l.exit;
          return { ...l, exit: { id: exit.id, at: exit.at, size: exit.size, price_coins: price, next: exit.next } };
        });
        out.format_version = 2;
        return out;
      },
    },
    {
      from: 2,
      to: 3,
      migrate(doc) {
        const out = structuredClone(doc);
        // a file that already carries a cap (Step 18's file, labelled 2) keeps it; a real version-2 file gets 99
        out.player = { ...out.player, wallet_max: out.player.wallet_max ?? 99 };
        const order = ['id', 'speed_px_s', 'dash_speed_px_s', 'dash_ticks', 'dash_cooldown_ticks', 'wallet_max'];
        out.player = Object.fromEntries(order.map((k) => [k, out.player[k]]));
        out.format_version = 3;
        return out;
      },
    },
  ],
};
