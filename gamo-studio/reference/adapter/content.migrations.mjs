// Step 17: the reference game's data-format migrations (the game's own: Studio runs them, it does not know the
// formats). Each step takes a document of `from` and returns one of `to`; content.migrate chains them.
//
// gamo-content 1 → 2: version 1 counted the dash cooldown in seconds (`dash_cooldown_s`) and named the exit's
// price `coins_needed`; version 2 counts game ticks (60 a second: the time contract) and calls it `price_coins`.
export const migrations = {
  content: [
    {
      from: 1,
      to: 2,
      migrate(doc) {
        const out = structuredClone(doc);
        const { dash_cooldown_s: s, ...player } = out.player;
        out.player = { ...player, dash_cooldown_ticks: Math.round(s * 60), wallet_max: player.wallet_max ?? 9 };   // v1 had no cap: the v2 default
        const order = ['id', 'speed_px_s', 'dash_speed_px_s', 'dash_ticks', 'dash_cooldown_ticks', 'wallet_max'];
        out.player = Object.fromEntries(order.map((k) => [k, out.player[k]]));
        out.levels = out.levels.map((l) => {
          const { coins_needed: price, ...exit } = l.exit;
          return { ...l, exit: { id: exit.id, at: exit.at, size: exit.size, price_coins: price, next: exit.next } };
        });
        out.format_version = 2;
        return out;
      },
    },
  ],
};
