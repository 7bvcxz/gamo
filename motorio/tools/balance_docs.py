#!/usr/bin/env python3
"""Writes the numbers in design/balance.json into the design documents.

    godot --headless --path motorio --script res://tools/dump_balance.gd
    python3 motorio/tools/balance_docs.py            # fill every marked place
    python3 motorio/tools/balance_docs.py --check    # exit 1 if a document is behind

Hand-copied numbers rot, so a number the game owns is never typed into a
document. It sits between two comments no reader sees, and this fills it in:

    반경은 <!--=warmth.base_radius-->7<!--/-->칸                 a value
    <!--=rates.miner_seconds:.1f-->5.0<!--/-->초               with one decimal
    분당 <!--=60/rates.miner_seconds:.1f-->12.0<!--/-->         per minute
    <!--=warmth.outside_speed%-->45<!--/-->%                   a share as percent
    <!--=table:belts-->                                       a whole table
    ...
    <!--/-->

Lists are reached by number, from the end with a minus: purity.-1.multiplier.
A path that no longer exists stops the run with its name and its document. The
page this replaced printed nothing in that case and two rows stood empty.
"""

import json
import re
import sys
from pathlib import Path

DESIGN = Path(__file__).resolve().parents[1] / "design"
MARK = re.compile(r"<!--=(.+?)-->(.*?)<!--/-->", re.S)
EXPR = re.compile(r"(?:(\d+)/)?([\w.-]+?)(%)?(?::\.(\d)f)?")

B = json.loads((DESIGN / "balance.json").read_text(encoding="utf-8"))


def at(path: str):
    here = B
    for key in path.split("."):
        here = here[int(key)] if isinstance(here, list) else here[key]
    return here


def number(value, digits: int | None = None) -> str:
    if isinstance(value, str):
        return value
    if digits is not None:
        return f"{value:.{digits}f}"
    return str(int(value)) if float(value).is_integer() else str(value)


def table(head: list, rows: list) -> str:
    lines = [head, ["---"] * len(head)] + rows
    return "\n" + "\n".join("| " + " | ".join(str(c).replace("|", "\\|") for c in row) + " |" for row in lines) + "\n"


# What each material is for is a sentence, not a number, so it is written here.
ROLES = {
    "수정조각": "손으로 캘 수 있는 유일한 자원. 발전기의 연료",
    "구리광석": "설비 재료. 채굴 속도가 절반",
    "열석": "발전기 연료",
}


def items() -> str:
    fuel = B["items"]["fuel"]
    return table(["재료", "연료", "역할"], [[name, "기지 연료" if name == fuel else "—", ROLES.get(name, "")] for name in B["items"]["names"]])


def purity() -> str:
    rich, pure = number(at("rings.purity_rich")), number(at("rings.purity_pure"))
    where = [f"{rich}칸 안쪽", f"{rich}칸 밖", f"{pure}칸 밖"]
    return table(["등급", "배율", "수정/분", "거리"], [
        [g["name"], number(g["multiplier"], 1) + "배", number(g["crystal_per_minute"], 1), where[i]] for i, g in enumerate(B["purity"])])


def belts() -> str:
    return table(["등급", "칸당", "10칸", "분당", "구리"], [
        [b["name"], number(b["seconds_per_tile"], 1) + "초", number(b["ten_tile_seconds"], 0) + "초", number(b["items_per_minute"], 0), number(b["copper"])]
        for b in B["belts"]])


def machines() -> str:
    return table(["설비", "비용", "처리량", "해금"], [
        [m["name"], " + ".join(f"{c['item']} {number(c['count'])}" for c in m["cost"]) or "—", m["throughput"], " · ".join(m["unlock"]) or "—"]
        for m in B["machines"]])


def levels() -> str:
    return table(["기지 단계", "열석", "온기"], [[i, number(l["stones"]) + "개", number(l["radius"]) + "칸"] for i, l in enumerate(B["warmth"]["levels"])])


def heatstone() -> str:
    return table(["기지 단계", "온기", "새 열석 띠", "광맥 수"], [
        [f"{i}단계" if i else "시작", number(b["radius"]) + "칸", f"반경 {number(b['from'])} – {number(b['to'])}칸", number(b["seams"])]
        for i, b in enumerate(B["rings"]["heatstone_bands"])])


def missions() -> str:
    return table(["ID", "Content", "Why"], [[f"`{m['id']}`", one(m["line"]), one(m["why"])] for m in B["missions"]])


def prompts() -> str:
    return table(["ID", "Keys", "Content", "Why"], [
        [f"`{p['id']}`", " ".join(f"`{k}`" for k in p["keys"]) + (" (누르고 있기)" if p.get("hold") else ""), one(p["verb"]), one(p["why"])]
        for p in B["prompts"]])


def one(text: str) -> str:
    return re.sub(r"\s+", " ", text).strip()


TABLES = {f.__name__: f for f in (items, purity, belts, machines, levels, heatstone, missions, prompts)}


def fill(expr: str) -> str:
    if expr.startswith("table:"):
        return TABLES[expr[6:]]()
    m = EXPR.fullmatch(expr)
    if not m:
        raise ValueError("cannot read this place")
    over, path, percent, digits = m.groups()
    value = at(path)
    if over:
        value = int(over) / value
    if percent:
        value = round(value * 100)
    return number(value, int(digits) if digits else None)


def main() -> int:
    check, behind, places = "--check" in sys.argv[1:], [], 0
    for path in sorted(DESIGN.glob("*.md")):
        text = path.read_text(encoding="utf-8")

        def put(m: re.Match) -> str:
            nonlocal places
            places += 1
            try:
                return f"<!--={m[1]}-->{fill(m[1])}<!--/-->"
            except (KeyError, IndexError, ValueError, ZeroDivisionError) as why:
                raise SystemExit(f"BALANCE_DOCS: {path.name}: {m[1]!r}: {type(why).__name__}: {why}")

        new = MARK.sub(put, text)
        left = MARK.sub("", new)
        if "<!--=" in left or "<!--/-->" in left:
            raise SystemExit(f"BALANCE_DOCS: {path.name}: a place is not closed, or closed twice")
        if new != text:
            behind.append(path.name)
            if not check:
                path.write_text(new, encoding="utf-8")
    if check and behind:
        print(f"BALANCE_DOCS: behind balance.json: {', '.join(behind)}. Run python3 motorio/tools/balance_docs.py")
        return 1
    print(f"BALANCE_DOCS: {places} places" + (f", updated {', '.join(behind)}" if behind else ", all current"))
    return 0


if __name__ == "__main__":
    sys.exit(main())
