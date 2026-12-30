// Where the upgrade page puts things, for a thumb: src/view/upgrades.gd (_fit, _show_card) and src/view/upgrade_card.gd (beside), in the canvas's own units.
export const page = (data, W, H) => {
  const at = (u) => [u.at[0] * 172, u.at[1] * 190];      // held upright the tree is the lying one's too: the game is on its side (#256)
  const by = (id) => data.upgrades.find((u) => u.id === id);
  const room = { x: 16, y: 106, w: W - 32, h: H - 122 };
  const fit = (ids) => {
    const p = ids.map((id) => at(by(id)));
    const x0 = Math.min(...p.map((q) => q[0])) - 80, x1 = Math.max(...p.map((q) => q[0])) + 80, y0 = Math.min(...p.map((q) => q[1])) - 66, y1 = Math.max(...p.map((q) => q[1])) + 110;
    const big = Math.min(1.25, room.w / (x1 - x0), room.h / (y1 - y0));
    return { big, x: W / 2 - (x0 + x1) / 2 * big, y: room.y + room.h / 2 - (y0 + y1) / 2 * big };
  };
  // the middle of a node, with these on the page
  const node = (id, ids) => { const f = fit(ids), [x, y] = at(by(id)); return [f.x + x * f.big, f.y + y * f.big]; };
  // the middle of a tab. Six of them fit between the money and the way out on every glass the browser tests use (_place_tabs)
  const tab = (id) => { const t = data.tabs.filter((x) => !x.when).map((x) => x.id), side = Math.min(88, (W - 460) / t.length - 8); return [(W - t.length * (side + 8) + 8) / 2 + t.indexOf(id) * (side + 8) + side / 2, 14 + side / 2]; };
  // the middle of the button on its card
  const button = (id, ids) => {
    const { big } = fit(ids), [x, y] = node(id, ids), gx = Math.max(52 * big + 16, 92 * big), gy = 104 * 0.3 * big, w = 400, h = 236;
    let to = null;
    for (const [i, j] of [[1, 1], [-1, 1], [1, -1], [-1, -1]]) {
      const cx = i > 0 ? x + gx : x - gx - w, cy = j > 0 ? y - gy : y + gy - h;
      if (cx >= room.x && cy >= room.y && cx + w <= room.x + room.w && cy + h <= room.y + room.h) { to = [cx, cy]; break; }
    }
    to ??= [Math.max(room.x, Math.min(room.x + room.w - w, x < W / 2 ? x + gx : x - gx - w)), Math.max(room.y, Math.min(room.y + room.h - h, y - gy))];
    return [to[0] + 200, to[1] + 136 + 43];
  };
  return { node, button, tab };
};
