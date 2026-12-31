Step 45 (#278), 2026-12-31. Claude Code. 손은 모두 스크립트이고 사람이 한 것은 없다.

| 파일 | 무엇 | 어떻게 얻었나 |
|---|---|---|
| `pc_look_buy_short_of_money.jpg` | 마우스를 올린 카드, 한 번 눌러 산 순간, 모자란 것, 살 수 있는 것 | `tests/play.sh card_frames`, 리눅스, 게임의 렌더러(CPU가 그린다), 1280×720. 돈은 넣어 준 것 |
| `web_touch_long_press_tap_too_dear.jpg` | 열린 화면, 길게 누른 카드, 짧게 두드려 산 뒤, 모자란 것을 두드린 때 | `tests/web.sh tree`, 헤드리스 Chromium의 터치, 844×390. 폰 **모양**이고 폰이 아니다. $20은 세이브에 넣어 준 것 |
