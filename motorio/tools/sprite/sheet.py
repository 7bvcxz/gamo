"""Where the picture sheet lives, for the four tools that write to it.

    publish_art.py    graphic/art/      graphic/art.json
    build_objects.py  graphic/objects/  graphic/objects.json
    build_freeze.py   graphic/freeze/   graphic/freeze.json
    sprite_tool.py    graphic/sprites/  graphic/sprites.json

Each tool owns its own folder and its own manifest, because each deletes the
files its own manifest no longer names. Paths inside a manifest are relative to
graphic/, so nothing here knows or cares what serves them. When a manifest is
written, `rebuild()` gathers all four into graphic/sheet.json, the one file
HeyDive reads.
"""

import subprocess
import sys
from pathlib import Path

GRAPHIC = Path(__file__).resolve().parents[2] / "graphic"


def ready() -> bool:
    """The folder is required to exist, never created here.

    Making a missing folder is what once hid a stale path in these tools: the
    pictures went to one place, the manifest to another, and everything looked
    published. The .gdignore matters on its own account -- without it Godot
    imports every picture in here and ships it inside the game.
    """
    if (GRAPHIC / ".gdignore").is_file():
        return True
    print(f"{GRAPHIC}/.gdignore가 없습니다. 폴더를 만들 것이 아니라 경로가 낡은 것인지 먼저 확인하세요.",
          file=sys.stderr)
    return False


def rebuild() -> None:
    subprocess.run(["node", str(Path(__file__).with_name("build_sheet.mjs"))], check=True)
