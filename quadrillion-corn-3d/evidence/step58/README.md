# Step 58 (#291)

게임이 직접 그린 화면과 게임이 직접 낸 소리다. 손은 정해 둔 대로 움직인 것이고(scripted), 그리기는 K12의 소프트웨어 그리기다. 진짜 폰의 것이 아니다.

- `golden_harvest.mp4`, `midnight_harvest.mp4`, `neon_corn.mp4`: 같은 손으로 찍은 49초. 제목, 마당, 기계에 붓기, 팔기, 손, 갈퀴, 흡입기, 총, 로켓, 업그레이드, 지도, 풍차 옆. 영상은 한 프레임씩 그려서 모은 것이라 매끄러움은 성능을 말하지 않는다.
- `midnight_harvest.jpg`, `neon_corn.jpg`: 자리마다의 그림 열여섯(`theme_frames`의 마흔세 장 가운데). 기본 테마의 같은 자리는 `evidence/step54/`와 게임에 있다.
- `neon_in_a_browser.jpg`: Chromium에서 받아 입은 Neon Corn. 제목, 농장, 다음 방문.
- `lab.jpg`: 고르는 화면. 받기 전, 오는 중, 듣는 중, 게임 안에서.
- `heard.json`: 영상의 소리를 부분마다 잰 것. 두 테마 모두 어느 부분도 기본보다 6 dB 넘게 크거나 작지 않다(가장 큰 차이 1.9 dB). **잰 것이지 들어 본 것이 아니다.**

| `tests/play.sh profile` (아홉 자리의 가장 큰 값) | 드로 콜 (한도 220) | 삼각형 (한도 200,000) | 묶음 |
|---|---|---|---|
| Golden Harvest | 212 | 194,906 | 없음 |
| Midnight Harvest | 212 | 196,323 | 4.3 MB |
| Neon Corn | 212 | 197,578 | 4.3 MB |
