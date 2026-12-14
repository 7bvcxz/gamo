// Builds assets/fonts/NotoSansKR-subset.ttf: Noto Sans KR (SIL OFL 1.1) cut to ASCII plus every non-ASCII character
// that appears in scripts/Loc.gd (the Korean table) and scripts/Fmt.gd (the 만/억/조/경 units). Player text lives only there. tests/unit/test_loc.gd fails if a
// Korean string uses a character this font lacks, so the two cannot drift apart.
//
//   NODE_PATH=/tmp/fonttool/node_modules node quadrillion-corn/tools/build_kr_font.cjs [source.ttf]
//
// The source (default ~/.local/share/fonts/noto-kr/NotoSansKR-VF.ttf) is a variable font; it is pinned to weight 400 so
// the output is a plain static TrueType (no fvar), which is smaller and renders the same everywhere.
const { readFileSync, writeFileSync } = require('node:fs');
const { dirname, join, resolve } = require('node:path');
const subsetFont = require('subset-font');
const game = resolve(dirname(__filename), '..');
const src = process.argv[2] || join(process.env.HOME, '.local/share/fonts/noto-kr/NotoSansKR-VF.ttf');
const files = ['Loc.gd', 'Fmt.gd'].map((f) => join(game, 'scripts', f));
let text = '';
for (let c = 0x20; c < 0x7f; c++) text += String.fromCharCode(c);
for (const f of files) for (const ch of readFileSync(f, 'utf8')) if (ch.codePointAt(0) > 0x7f) text += ch;
text += '×·•…';        // x . bullet ellipsis, in case a later string uses them
(async () => {
  const out = await subsetFont(readFileSync(src), text, { targetFormat: 'truetype', variationAxes: { wght: 400 } });
  const dest = join(game, 'assets', 'fonts', 'NotoSansKR-subset.ttf');
  writeFileSync(dest, out);
  console.log(`${[...new Set(text)].length} characters -> ${out.length} bytes -> ${dest}`);
})();
