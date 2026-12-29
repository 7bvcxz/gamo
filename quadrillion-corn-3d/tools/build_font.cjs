// Builds assets/fonts/NotoSansKR-subset.ttf: Noto Sans KR (SIL OFL 1.1, assets/fonts/OFL.txt) cut down to the letters of
// src/words.gd that are not ASCII. Player text lives only there; tests/test_art.gd fails if a word uses a letter this font lacks.
//   NODE_PATH=<a folder with `npm install subset-font`>/node_modules node tools/build_font.cjs [source.ttf]
// The source (default ~/.local/share/fonts/noto-kr/NotoSansKR-VF.ttf) is a variable font; it is pinned to weight 500 so the result is a plain
// TrueType. A build-time tool: nothing of it is in the game.
const { readFileSync, writeFileSync } = require('node:fs');
const { dirname, join, resolve } = require('node:path');
const subsetFont = require('subset-font');
const game = resolve(dirname(__filename), '..');
const src = process.argv[2] || join(process.env.HOME, '.local/share/fonts/noto-kr/NotoSansKR-VF.ttf');
let text = ' ';      // Latin letters and digits stay the engine's own font's
for (const ch of readFileSync(join(game, 'src', 'words.gd'), 'utf8')) if (ch.codePointAt(0) > 0x7f) text += ch;
(async () => {
  const out = await subsetFont(readFileSync(src), text, { targetFormat: 'truetype', variationAxes: { wght: 500 } });
  writeFileSync(join(game, 'assets', 'fonts', 'NotoSansKR-subset.ttf'), out);
  console.log(`${[...new Set(text)].length} characters -> ${out.length} bytes`);
})();
