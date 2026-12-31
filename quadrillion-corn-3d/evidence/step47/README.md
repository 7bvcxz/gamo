Step 47 (#280), 2026-12-31. Claude Code. 손은 모두 스크립트이고 사람이 한 것은 없다.

| 파일 | 무엇 | 어떻게 얻었나 |
|---|---|---|
| `popcorn_in_the_hands.jpg` | 기계에 열, 셋이 손으로, 가득 찬 손과 남은 일곱, 셋을 판 순간 | `tests/play.sh popcorn_frames`(고정 상황), 리눅스, 게임의 렌더러(CPU가 그린다), 1280×720 |
| `two_new_upgrades.jpg` | 공통의 장, 팝콘 봉지와 멀리 줍기의 카드, 뒤의 장 | 같은 것 |
| `eight_metres.jpg` | 밭 하나가 모두 놓인 것, 8 m의 손이 0.4초, 0.9초, 1.7초 뒤 | 같은 것 |
| `phone_shape.jpg` | 같은 순간 넷 | 같은 것, 844×390, 엄지의 배치. **폰 모양**이지 실제 폰이 아니다 |
| `sittings.json` | 30분과 60분의 판. `first_prices_30`은 버린 값, `chosen_prices_*`는 고른 값, `every_tool_cuts_with_a_full_bag_30`은 같은 값으로 가방이 차도 모든 도구가 베게 된 뒤(#279의 바뀐 본문). `over`는 밭을 다 베고 나서 나르는 손 | `tests/play/session.gd`를 화면 없이(`--headless --fixed-fps 60`), 제목부터, 같은 키와 마우스. `nosack`·`nomagnet`은 그것을 끝까지 사지 않는 손, `*_off`는 팝콘에 한도가 없던 때 |
