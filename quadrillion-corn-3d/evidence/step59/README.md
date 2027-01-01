# Step 59 (#292)

게임이 직접 그린 화면과 게임이 직접 낸 소리다. 손은 정해 둔 대로 움직인 것이고(scripted), 그리기는 K12의 소프트웨어 그리기다. 진짜 폰의 것이 아니다.

- `corn_laboratory.mp4`, `corn_odyssey.mp4`, `corn_sketchbook.mp4`: Step 58과 같은 손으로 찍은 49초(제목, 마당, 기계에 붓기, 팔기, 손, 갈퀴, 흡입기, 총, 로켓, 업그레이드, 지도, 풍차 옆). 기본 테마의 것은 `evidence/step58/golden_harvest.mp4`다. 한 프레임씩 그려 모은 것이라 매끄러움은 성능을 말하지 않는다. 밝은 장면이라 파일을 줄이느라 화질을 낮췄다.
- `corn_laboratory.jpg`, `corn_odyssey.jpg`, `corn_sketchbook.jpg`: 자리마다의 그림 열여섯(`theme_frames`의 마흔세 장 가운데).
- `heard.json`: 영상의 소리를 열두 부분으로 나눠 기본 테마와 견준 것. 어느 부분도 두 배로 크거나 절반으로 작지 않고 잘리는 곳이 없다. 가장 큰 차이는 Laboratory 2.0 dB, Odyssey 2.7 dB, Sketchbook 2.9 dB. **잰 것이지 들어 본 것이 아니다.**

| `THEME=… tests/play.sh profile` (아홉 자리의 가장 큰 값) | 드로 콜 (한도 220) | 삼각형 (한도 200,000) | 묶음 (한도 5 MB) | 브라우저에서 처음 입기 |
|---|---|---|---|---|
| Corn Laboratory | 216 | 192,014 | 3.71 MB | 6.0초 |
| Corn Odyssey | 212 | 183,341 | 3.85 MB | 6.1초 |
| Corn Sketchbook | 210 | 194,579 | 3.51 MB | 6.3초 |

브라우저의 수는 `THEME=<id> tests/web.sh themes`(Chromium, 같은 기계, 옆에서 도는 것 없이)의 것이고, 그중 받는 시간은 같은 기계 안의 것이다.
