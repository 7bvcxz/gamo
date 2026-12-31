# Quadrillion Corn (3D)

옥수수밭 한가운데 나무집에서 시작해, 손으로 옥수수를 거두고 팝콘을 팔아 밭을 넓혀 가는 1인칭 증분 게임. `quadrillion-corn/`(쿼터뷰)과는 다른 게임이고 저장도 따로다.

| 무엇을 | 어디서 |
|---|---|
| 무엇이 정해졌고 무엇이 초안인가 | `design/DESIGN.md` |
| 수치 | `data/rules.json` |
| 규칙(화면을 모른다. 시간은 틱으로만 센다) | `src/rules.gd`, 옥수수는 `src/field.gd` |
| 입력을 규칙으로, 규칙을 그림으로 | `src/main.gd` |
| 손가락, 멈춘 화면, 플레이어의 설정 | `src/view/touch.gd`, `src/view/pause.gd`, `src/settings.gd` |
| 그림 | `src/view/` (모양은 모두 `shapes.gd`가 수로 만든다. 남의 모델이나 그림은 없다) |
| 소리 | `assets/sounds/`, `tools/build_sfx.py`가 만든다(남의 소리는 없다). 무엇이 언제 나는지는 `src/view/sound.gd` |
| 음악 | `assets/music/`, `tools/build_music.py`에 음표와 악기가 모두 있다. 누가 언제 울리는지는 `src/view/music.gd` |
| 표지 | `cover/`(게임의 묶음에는 들어가지 않는다) |
| 진행 기록 | `PROGRESS.md` |
| 시험 | `TESTS.md` |
| 직접 해 볼 때 볼 것 | `PLAYTEST.md` |
| 공개: 등록한 것, 올리는 순서, 알고 있는 것 | `RELEASE.md` |

```bash
godot --path quadrillion-corn-3d            # 플레이. 저장은 진짜 저장 폴더에 남는다
quadrillion-corn-3d/tests/run.sh            # 규칙 시험
```

조작: WASD로 걷고 마우스로 본다. 화살표나 IJKL로도 볼 수 있다. 왼쪽 버튼이나 F를 누르고 있으면 수확, Space로 뛰고, Esc로 멈춘다. 멈춘 화면에서 보는 속도와 키를 바꾼다. 폰에서는 왼쪽 엄지로 걷고 오른쪽을 끌어서 본다.

아이콘(`assets/icons/*.svg`, `icon.svg`)은 이 게임을 위해 손으로 썼다.
