Step 11 (#244), 2026-12-29. 위 줄이 Step 10, 아래 줄이 Step 11이다.

- `pc_1_places.jpg`: 시작, 집, 팝콘 기계, 판매대, 가게 안. 1280×720.
- `pc_2_field_and_tools.jpg`: 밭 가운데, 낸 길에서 돌아본 집, 갈퀴, 청소기, 총.
- `pc_3_rocket_and_tree.jpg`: 로켓을 쏘기 전, 터질 때, 뒤, 업그레이드 나무, 멈춘 화면.
- `phone_upright.jpg`, `phone_lying.jpg`: 같은 자리를 폰의 세로(585×1266)와 가로(1266×585) 모양에서. 이 컴퓨터의 화면이고 폰이 아니다.
- `views_before_after.json`: 그 자리마다의 드로 콜, 삼각형, 노드. [앞, 뒤].
- `s23_chrome.json`, `s23_two_thumbs_and_fixture_rocket.jpg`: **실제 Galaxy S23의 Chrome**(`tests/web.sh handset`). 밭 가운데, 청소기, 로켓은 고정 상황(FIXTURE)이다. 번 것이 아니다. 진동은 폰이 사람 곁에 있어 실제로 울리지 않고, 게임이 몇 ms를 청했는지만 적었다.

위의 다섯 그림은 표시된 QA 접근으로 찍었다(`tests/play.sh views`). 돈과 도구는 번 것이 아니다.

## 어디서 왔나

모두 이 저장소의 코드가 수로 만들었다. 받아 온 것, 사 온 것, 생성 모델로 만든 것은 없다.

| 무엇 | 만든 것 |
|---|---|
| 집, 기계, 판매대, 울타리, 깃발 / 손과 도구 / 옥수수 / 하늘 | `src/view/farm.gd` / `gear.gd` / `corn_view.gd` / `sky.gd` (`shapes.gd`로) |
| `assets/ground/grain.png`, `yard.png`, `clouds.png` | `tools/build_ground.gd` |
| `assets/sounds/*.wav` | `tools/build_sfx.py` |
| `assets/icons/*.svg` | 이 게임을 위해 손으로 적은 SVG |

## 폰에서만 드러난 것

첫 판은 S23에서 첫 터치 뒤 십여 초 만에 페이지가 죽었고, 폰이 뒤에 있던 앱들까지 닫았다. 바람 소리에 틱마다 "계속하라"고 한 것이 원인이다. 브라우저는 그때마다 소리 전체를 새로 복사해 처음부터 튼다. 이 컴퓨터의 Chromium에서도 1.4–2.0 GB까지 늘었는데 아무 시험도 보지 않았다. 고친 뒤 같은 자리에서 0.58–0.79 GB에 머문다(Step 10은 0.63–0.68). 이제 `tests/web.sh sound`가 서 있는 동안 새로 시작한 소리를 세고, `handset`은 폰의 남은 메모리가 1 GB 아래면 스스로 멈춘다.

첫 수확의 150 ms짜리 프레임은 먼지 구름의 셰이더가 그때 만들어진 것이었다. 고친 뒤 25 ms다. `tests/web.sh ready`가 놀이 중에 만들어지는 셰이더가 없는지 본다.
