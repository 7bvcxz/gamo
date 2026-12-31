Step 46 (#279), 2026-12-31. Claude Code. 손은 모두 스크립트이고 사람이 한 것은 없다. 농장은 모두 고정 상황(FIXTURE)이다.

| 파일 | 무엇 | 어떻게 얻었나 |
|---|---|---|
| `rake_falls_lies_is_picked_up.jpg` | 갈퀴가 벤 뒤 6, 22, 46틱(넘어짐, 떨어짐, 놓임), 다가가 줍는 두 때, 비탈에 놓인 것 | `tests/play.sh drop_frames`, 리눅스, 게임의 렌더러(CPU가 그린다), 844×390 |
| `rocket_circle_and_map.jpg` | 로켓이 터진 뒤 16, 32, 90틱, 많이 놓인 밭, 발치, 지도의 주황 점 | 같은 것, 1280×720 |
| `full_bag_cuts_on.jpg` | 가방이 찬 순간, 찬 가방으로 손이 하나 더 벤 것(떨어지는 때와 놓인 것), 청소기, 청소기가 남긴 것, 로켓 셋 뒤 | `tests/play.sh bag_frames`, 1280×720. #279의 바뀐 본문을 따른 판 |
| `phone_8000_on_the_ground.jpg` | 옥수수 8,000개가 놓인 두 밭 | **실제 폰**(Galaxy S23, Chrome), `DROPS=1 tests/web.sh handset`, 손가락은 스크립트. 페이지 부분만 잘랐다 |

폰의 그림은 #279의 본문이 바뀌기 전의 화면이라 왼쪽 아래에 한도와 막대가 보인다.
