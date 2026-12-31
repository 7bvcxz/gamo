Step 54 (#287), 2026-12-31. Claude Code. 사람이 논 것은 없다. 카메라를 정해진 자리에 놓고 찍은 고정 상황(FIXTURE)이다. 리눅스, 게임의 렌더러(CPU가 그린다), 1280×720. 앞의 판은 `49a02c57`(Step 53까지)이다. 짝마다 왼쪽이 앞의 판, 오른쪽이 이번 판이고 카메라, 때, 씨앗이 같다.

| 파일 | 무엇 | 어떻게 얻었나 |
|---|---|---|
| `before_and_after_the_yard.jpg` | 집, 팝콘 기계, 가게, 가게 안 | `tests/play.sh looks` |
| `before_and_after_trees_and_rocks.jpg` | 참나무, 소나무, 바위, 풍차, 등대 | 같은 것 |
| `before_and_after_corn_and_tools.jpg` | 눈앞의 옥수수, 줄지어 선 옥수수, 손에 든 도구 | 같은 것 |
| `before_and_after_robots.jpg` | 수확 로봇과 배달 로봇, 그 집과 짐 | 같은 것 |
| `before_and_after_far_and_wide.jpg` | 밭 너머로 멀리 보이는 것 | 같은 것 |
| `a_phones_shape.jpg` | 844×390에서 이번 판만 | `SIZE=844x390 SOME=1 tests/play.sh looks` |
| `costs.json` | 자리마다의 삼각형과 드로 콜, 한 프레임의 처리 시간, 빽빽한 장면의 앞뒤 | 한 코어로 그리게 하고 앞뒤 판을 번갈아 두 번씩(`LP_NUM_THREADS=1`), 그리고 `tests/play.sh profile` |

짝 그림의 오른쪽은 빽빽한 데서 덜 그리는 것(그루마다 고르기, 멀리서 본 집)을 넣기 바로 전의 판이다. 넣은 뒤 스물여섯 자리를 다시 찍어 옥수수 두 자리를 견주니 눈으로 구별되지 않았다. `costs.json`의 수는 넣은 뒤의 것이다.

폰에서 잰 것은 없다. 처리 시간은 이 컴퓨터의 CPU가 그린 것이라 폰의 그래픽 칩이 얼마나 쓰는지는 말해 주지 않는다. 드로 콜과 삼각형의 수는 어디서나 같다.
