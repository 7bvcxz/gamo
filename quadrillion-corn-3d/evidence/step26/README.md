Step 26 (#259), 2026-12-30. Claude Code. **만드는 중인 세계(큰 구역)의 것이고 공개된 게임에는 없다.**

| 파일 | 무엇 |
|---|---|
| `gate_locked_no_key_with_key_opening_open.jpg` | 1280×720, 게임의 렌더러. 잠긴 문(8 m에서, 가까이에서) → 열쇠 없이 누름(자물쇠가 고개를 젓는다) → 열쇠를 가진 채 → 열리는 중 → 열림(울타리는 아직 높다). 자리와 열쇠는 고정 상황, 누름은 게임의 입력 |
| `fences_tall_gate_open_not_passed_corner_worlds_end_from_above.jpg` | 높은 울타리, 열렸지만 아직 건너지 않은 문, 네 구역이 만나는 모서리, 세계의 끝, 위에서 본 갈림길 |
| `pc_real_input_press_open_through_jump.jpg` | `tests/play.sh gates`가 찍은 것: 실제 키와 마우스 이벤트로 문까지 걷기 → 열쇠 없이 클릭 → 열쇠로 클릭 → 문짝이 열림 → 걸어서 지남(울타리가 내려가고 "뛰어넘기" 그림) → 낮은 울타리 앞 → 뛰어넘는 중 → 농가에 내림 → 바닷가 쪽 높은 울타리. 열쇠가 되는 밭 둘만 스크립트가 벴다 |
| `phone_glass_touch_no_key_open_through_jump_reload.jpg` | `tests/web.sh gates`가 찍은 것: 폰 **모양의 페이지**(844×390, 데스크톱 브라우저의 터치)에서 열쇠 없이 탭 / 문 앞 / 탭으로 열림 / 스틱으로 지남 / 뛰어넘음 / 다시 불러온 뒤. 실제 폰이 아니다 |
| `fence_before_and_after_the_far_boards.jpg` | 위 둘: 먼 울타리를 판자로 바꾸기 전과 후(같은 자리). 아래 둘: 갈림길과 세계의 모서리 |
| `fence_frames_before.json`, `fence_frames_after.json` | 울타리를 그리는 값. 같은 화면을 울타리가 있을 때와 없을 때 번갈아 다섯 번. 소프트웨어 렌더러(llvmpipe)이고 폰이 아니다 |
