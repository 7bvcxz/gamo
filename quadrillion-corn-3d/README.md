# Quadrillion Corn (3D)

옥수수밭 한가운데 나무집에서 시작해, 손으로 옥수수를 거두고 팝콘을 팔아 밭을 넓혀 가는 1인칭 증분 게임.

GAMO Studio의 템플릿(`1.0.0`)으로 만든 게임이다. 게임 파일은 이 폴더에만 있고, Studio가 게임을 읽는 어댑터는 `gamo-studio/adapters/quadrillion-corn-3d/`에 있다. 빌드에는 Studio가 들어가지 않는다.

| 무엇을 | 어디서 |
|---|---|
| 만질 수 있는 것, 수치 | `data/rules.json` (한 줄이 하나다. 코드가 아니라 데이터를 먼저 늘린다) |
| 규칙 | `src/rules.gd` (화면을 모른다. 시간은 틱으로만 센다) |
| 화면·입력 | `src/main.gd` (아무것도 결정하지 않는다) |
| 저장 | `src/rules.gd`의 `SAVED`에 이름을 더한다. 파일은 `src/save.gd` |
| 재미 확인 | `FUN_FIRST.md` |

```bash
godot --path quadrillion-corn-3d                                                        # 플레이
godot --headless --path quadrillion-corn-3d --script res://tests/test_rules.gd           # 규칙 테스트
cd gamo-studio && node bin/gstudio game.doctor --game quadrillion-corn-3d                # 무엇이 갖춰졌고 무엇이 빠졌나
```

`assets/spark.png`은 `tools/make_spark.gd`가 그린 것이고 `icon.svg`는 이 템플릿을 위해 손으로 쓴 것이다. 남의 그림은 없다. 다른 그림을 넣으면 어디서 왔고 어떤 조건으로 쓰는지를 여기에 적는다.

처음부터 끝까지의 순서는 `gamo-studio/doc/15-new-game.md`에 있다.
