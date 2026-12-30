# Step 36의 증거

Step 36 (#269), 2026-12-30. Claude Code. 임무에 제목, 작은 한 줄, 진행이 있다. 공개된 게임은 그대로 0.1.11이다. 사람이 한 것은 없다.

| 파일 | 무엇 | 어떻게 얻었나 |
|---|---|---|
| `mission_pc.jpg` | 1280×720, 영어: 치기 → 20초 뒤의 한 줄 → 된 것 → 4/10 → 튀기는 중 → 가방 → 밭 → 문 | `SPEAKS=en tests/play.sh mission_frames`(고정 상황) |
| `mission_wide_touch.jpg` | 1600×720, 한국어, 손가락의 단추와 함께 | `SIZE=1600x720 HANDS=touch tests/play.sh mission_frames`(고정 상황) |
| `phone_shaped_first_run.mp4` | 폰 모양의 페이지(844×390)에서 두 엄지로 처음부터 손을 살 때까지, 세 배 빠르게 | `VIDEO=… tests/web.sh guide`(데스크톱 브라우저의 터치. 실제 폰이 아니다. 준 것 없음) |
