#!/usr/bin/env node
/**
 * Gathers the four picture manifests and the code-drawn objects into one sheet.
 *
 *   node motorio/tools/sprite/build_sheet.mjs           # write graphic/sheet.json
 *   node motorio/tools/sprite/build_sheet.mjs --check   # exit 1 if it is out of date
 *
 * publish_art.py, build_objects.py, build_freeze.py and sprite_tool.py each write
 * their own manifest into motorio/graphic/ and then call this. HeyDive reads only
 * sheet.json (the game's page there, "그림"): it says what to show and what each
 * picture is called, never how it looks. Paths are relative to graphic/.
 *
 * Names and notes a person wrote are in labels.json. A name missing there falls
 * back to the id, so a new object shows up before anyone has named it.
 *
 * graphic/ carries a .gdignore. Without it Godot would import every picture here
 * and ship it inside the game.
 */
import { existsSync, readFileSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const HERE = join(dirname(fileURLToPath(import.meta.url)), "../../graphic"), OUT = join(HERE, "sheet.json");
const read = (name) => JSON.parse(readFileSync(join(HERE, `${name}.json`), "utf8"));
const art = read("art"), objects = read("objects"), freeze = read("freeze"), sprites = read("sprites"), say = read("labels");
const { OBJECTS } = await import(pathToFileURL(join(HERE, "things.js")));

const mb = (n) => `${(n / 1e6).toFixed(1)} MB`;
const rank = (list, v) => { const i = list.indexOf(v); return i < 0 ? list.length : i; };
const facing = (f) => say.facings[f] ?? f;

/** A request id reads "worker-carry_empty-e": who, what they do, which way they face. */
const moves = sprites.requests
  .map((r) => { const [who, motion = "", side = ""] = r.id.split("-"); return { ...r, who, motion, side }; })
  .sort((a, b) => rank(say.motion_order, a.motion) - rank(say.motion_order, b.motion) || rank(say.facing_order, a.side) - rank(say.facing_order, b.side) || a.id.localeCompare(b.id));
const people = [...new Set(moves.map((r) => r.who))].sort((a, b) => rank(Object.keys(say.characters), a) - rank(Object.keys(say.characters), b));

const now = {
  kind: "now", id: "now", title: "지금 게임에 든 그림",
  note: "후보가 아니라 게임이 실제로 불러오는 파일이다. 작은 쪽이 게임에서 그려지는 크기이고, 판단은 그쪽으로 한다. 128 에만 있는 디테일은 아무도 보지 않는다.",
  items: objects.adopted.map((x) => ({ id: x.role, name: x.name, facts: `${Math.round(x.draw)}px로 그림 · ${x.stored}px 저장 · ${x.from}`, size: Math.round(x.draw), small: x.sizes[String(Math.round(x.draw))], image: x.sizes["128"] })),
  more: objects.belt_loop && { title: "컨베이어가 이어지는 방식", note: "직선·코너·분배기 세 조각뿐이다. 벨트 그림에서 단면 하나를 재서 길을 따라 쓸어 만들었다. 모든 팔이 칸 경계에 직각으로 닿고, 만나는 두 타일은 경계의 픽셀이 같다.", image: objects.belt_loop },
};
const thaw = {
  kind: "steps", id: "thaw", title: "얼어붙은 고양이가 녹는 단계",
  note: `기지 2칸 안에 내려놓으면 ${freeze.stages.length}단계에 걸쳐 12초 동안 녹는다. 단계는 시간이 아니라 남은 얼음의 양으로 골랐다. 마지막 단계에 얼음이 조금 남은 것은 그다음에 평소의 고양이 시트가 오기 때문이다.`,
  items: [...freeze.stages.map((s) => ({ name: `${s.index + 1}단계`, facts: `얼음 ${Math.round(s.ice * 100)}%`, size: freeze.cell, image: s.image })), { name: "깨어난 뒤", facts: "평소의 고양이 시트", size: freeze.cell, image: freeze.live }],
  more: { title: "게임이 불러오는 시트", image: freeze.sheet },
};
const motion = {
  kind: "motion", id: "motion", title: "움직임",
  note: "발 기준점·팔레트·실루엣 검사는 모두 지났다. 남은 판단은 이 캐릭터가 이 동작을 하는 것으로 보이는가 하나다. 이음매는 마지막 프레임과 첫 프레임의 차이로, 0 에 가까울수록 반복이 끊기지 않는다.",
  groups: people.map((who) => ({
    id: who, name: say.characters[who] ?? who,
    items: moves.filter((r) => r.who === who).map((r) => ({
      id: r.id, name: r.id.slice(who.length + 1), note: say.motions[r.motion] ?? "", facts: `${facing(r.side)} 방향 · ${r.cell.join("×")} 칸`, cell: r.cell,
      mirror: r.mirrors ? `${facing(r.mirrors)} 방향은 같은 시트를 좌우로 뒤집어 쓴다. 발 기준점이 칸의 세로 중심선에 있어 뒤집어도 자리가 어긋나지 않는다.` : "",
      video: r.source_video ?? null,
      choices: r.candidates.map((c) => ({ id: c.id, sheet: c.sheet, frames: c.frames, fps: c.fps, facts: `${c.frames}프레임 · ${c.fps}fps · 이음매 ${c.closure}${c.seed >= 0 ? ` · seed ${c.seed}` : ""}`, note: c.note ?? "" })),
    })),
  })),
};
const choice = {
  kind: "choice", id: "objects", title: "사물의 후보", note: "128 은 픽셀로 옮길 때 따라 그리는 크기, 64 는 게임에 가까운 크기다.",
  groups: objects.subjects.map((s) => ({ id: s.id, name: say.objects[s.id] ?? s.id, note: say.object_notes[s.id] ?? "", choices: s.candidates.map((c) => ({ id: c.id, image: c.sizes["128"], small: c.sizes["64"], facts: `원본 ${c.source.join("×")}` })) })),
};
const stock = {
  kind: "stock", id: "stock", title: "가지고 있는 소재", note: "",
  groups: [["tiles", "타일", "바닥과 지형용으로 마련한 시트."], ["cats", "고양이", "가챠 등급이 붙은 것은 결과창에 이 그림이 그대로 나온다."]].filter(([k]) => art[k]?.length)
    .map(([k, name, note]) => ({ id: k, name, note, items: art[k].map((p) => ({ id: p.id, name: p.label ?? p.id, badge: p.grade || (p.id === "tile_org_16" ? "사용 중" : ""), facts: `${p.id} · ${p.source.join("×")} · ${mb(p.bytes)}`, note: p.note ?? "", image: p.image })) })),
};
const drawn = {
  kind: "drawn", id: "drawn", title: "코드로 그린 사물",
  note: "게임의 그리기 코드(MachineLayer.gd)를 옮긴 것이라 게임과 어긋날 수 있다. 규칙과 정한 것은 문서에 있다.", document: "motorio/design/GRAPHICS.md",
  grounds: [{ name: "온기", color: "#8a6a45" }, { name: "눈밭", color: "#d3dbe6" }], code: "things.js",
  items: OBJECTS.map(({ id, name, kind, note, states }) => ({ id, name, kind, note, states })),
};

const text = `${JSON.stringify({ parts: [now, thaw, motion, choice, stock, drawn] }, null, 1)}\n`;

// A sheet that names a picture nobody has is worse than an old sheet.
const named = [...text.matchAll(/"(?:small|image|sheet|video|code)": "([^"]+)"/g)].map((m) => m[1]);
const lost = [...new Set(named)].filter((p) => !existsSync(join(HERE, p)));
if (lost.length) { console.error(`SHEET: ${lost.length} files are named but missing: ${lost.slice(0, 5).join(", ")}`); process.exit(1); }

if (process.argv.includes("--check")) {
  const same = existsSync(OUT) && readFileSync(OUT, "utf8") === text;
  console.log(same ? `SHEET: up to date (${new Set(named).size} files)` : "SHEET: out of date. Run node motorio/tools/sprite/build_sheet.mjs");
  process.exit(same ? 0 : 1);
}
writeFileSync(OUT, text);
console.log(`SHEET: 6 parts, ${new Set(named).size} files -> motorio/graphic/sheet.json`);
