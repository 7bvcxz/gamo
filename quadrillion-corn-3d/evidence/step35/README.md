# Step 35의 증거

Step 35 (#268), 2026-12-30. Claude Code. 업그레이드를 공통과 도구마다의 장으로 나눴다. 공개된 게임은 그대로 0.1.11이다. 사람이 한 것은 없다.

| 파일 | 무엇 | 어떻게 얻었나 |
|---|---|---|
| `pages_pc.jpg` | 새 농장의 첫 장(없는 도구에 자물쇠) → 공통, 손, 갈퀴, 청소기, 로켓의 장 | `tests/play.sh card_frames`(1280×720, 고정 상황) |
| `pages_phone_shaped.jpg` | 폰 모양의 페이지(844×390): 손의 장, 갈퀴의 탭을 눌러도 열리지 않음, 공통의 장 둘 | `tests/web.sh tree`(데스크톱 브라우저의 터치. 실제 폰이 아니다) |
| `phone_shaped_tabs.mp4` | 같은 것의 녹화 | `VIDEO=… tests/web.sh tree` |
| `sittings.json` | 15분씩 여섯 판과 나누기 전의 세 판: 언제 무엇을 샀나 | `MINUTES=15 [ONLY=rake] tests/play.sh session` |
