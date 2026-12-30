# Step 34의 증거

Step 34 (#267), 2026-12-30. Claude Code. 업그레이드를 보고, 고르고, 단추로 산다. 공개된 게임은 그대로 0.1.11이다. 사람이 한 것은 없다.

| 파일 | 무엇 | 어떻게 얻었나 |
|---|---|---|
| `pc_look_choose_buy.jpg` | 마우스를 올린 카드 → 고른 카드 → 산 순간 → 모자란 것 → 오른쪽 끝의 노드 → 다 산 것 | `tests/play.sh card_frames`(1280×720, 마우스, 고정 상황) |
| `phone_wide_tablet.jpg` | 위 셋: 폰 모양의 페이지(844×390)에서 엄지로. 넷째: 20:9(1600×720). 아래: 태블릿(1024×768) | `tests/web.sh tree`, `SIZE=… tests/play.sh card_frames` |
| `phone_shaped_taps.mp4` | 20:9의 폰 모양 페이지(900×405)에서 실제 터치 입력: 손을 세 번 눌러도 사지지 않음, 단추로 삼, 기계의 단추를 연달아 두 번, 모자란 것의 단추 | `SIZE=900x405 VIDEO=… tests/web.sh tree`(데스크톱 브라우저의 터치. 실제 폰이 아니다) |
