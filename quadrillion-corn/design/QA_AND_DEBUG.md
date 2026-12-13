# QA와 디버그 — 관측, 변경, 실제 플레이

갱신: 2026-12-12 · Step 07*. 이 문서가 디버그 스키마와 QA 계약의 정본이다. 기능 단계가 늘 때마다 **같은 스키마**를 늘린다(`Debug.gd`의 `block()`), 새 파일을 만들지 않는다.

## 1. 세 가지 표면 — 섞지 않는다

| 표면 | 켜는 법 | 할 수 있는 것 | 못 하는 것 |
|---|---|---|---|
| **관측** `window.__qc` | `?debug=…` 또는 `?qa=fixture`일 때만 발행(읽기 전용 스냅샷, 10 Hz) — **일반 플레이는 발행 비용을 내지 않는다** | 상태를 읽는다 | 아무것도 쓰지 않는다 |
| **디버그 창** | `F3` 또는 `?debug=1`(패널 + 텔레메트리), `?debug=telemetry`(패널 없이 텔레메트리만) | 풍부한 `debug` 블록, 프레임 trace, 오버레이(F4), JSON 내보내기(F6) | **상태를 바꾸지 못한다.** fixture를 켜지도 못한다 |
| **fixture 브리지** `window.__qc_dev` / `__qc_art` | `?qa=fixture` **그리고** `Defs.DEV_BRIDGE` | 위치·돈·귀·저장 손상 등을 주입 | 일반 플레이·실제 플레이 QA·디버그 창에서는 존재하지 않는다. **릴리스 후보에서는 `DEV_BRIDGE=false`**(`test_project`가 단계 표기와의 일치를 검사) |

URL 플래그는 공용 runner가 주소창을 정리한 뒤에도 `performance.getEntriesByType('navigation')`에 남으므로 거기서 읽는다(공용 로더는 수정하지 않았다).
fixture 없이 `window.__qc_dev`에 값을 써도 아무 일도 일어나지 않는다(`step07star`가 확인한다).

## 2. `debug` 블록 (schema 1)

`player{world, prev, render, screen, velocity_units_s, speed_units_s, facing, state, anim, z_band}` · `input{cmd, source(stick|keys|none), stick_owner, stick_vec, panel_open, portrait_paused}` · `camera{centre, origin}` · `area{name, bounds, enclosed, gate{present, edge, locked, rect}}` · `counts{planted_in_area, cut_in_area, on_ground, picked_in_area, carried, capacity, sold}` · `nearby{radius, plants[≤8], drops[≤8]}` · `collision{inside_bounds, last_correction, corrections, player_radius}` · `economy{money_cents(문자열), ledger_bad[]}` · `save{…}` · `perf{frame_ms{p50,p95,max}, ticks, dropped_ticks, nodes, draw_calls, mem_static_kb, process_ms}` · `events[≤24]` · `panel{on, overlay, folded, rect}` · **`unimplemented[]`**.

- **아직 없는 것은 `0`이 아니라 `unimplemented`에 이름으로 적는다** (현재: `hp, interaction, equipment, talents, machines, automation, key, gate_state`). 기능을 만든 단계가 그 이름을 지우고 실제 필드를 넣는다.
- 유계: 근처 목록 8개, 이벤트 로그 64개(링 버퍼), 프레임 trace 900개(링 버퍼), 블록 크기 < 6 KB. 조 단위 배열은 노출하지 않는다.
- 디버그가 꺼져 있으면 `debug`는 `null`이고 기록·trace·근처 질의가 전혀 돌지 않는다. 측정: `step07star`의 "debug cost".

## 3. 프레임 trace

`window.__qc_trace_req = 1`로 요청하면(2는 비우기) `window.__qc_trace_data`에 `{fields, rows}`가 온다. 필드: `t_ms, dt_ms, ticks, alpha, cmd_x, cmd_y, prev_x, prev_y, cur_x, cur_y, foot_sx, foot_sy, cam_x, cam_y, correction, anim, dropped, interp`.
화면에 실제로 그려진 플레이어 위치(발 + 카메라 오프셋)로 프레임당 이동량을 재고, **경과 시간 × 속도**와 비교한다(`play.mjs motion()`). 임계값은 발명하지 않고 `PLAYER_SPEED × px_per_unit`에서 유도한다.

## 4. 실제 플레이 QA

- `tests/e2e/play.mjs`: 일반 입력만(키보드·조이스틱 마우스 드래그·CDP 터치). 읽기 전용 텔레메트리로 **어디로 갈지**만 정한다. 순간이동·재화 지급·이벤트 주입·숨은 가속 없음. `walkTo`는 타임아웃·정체 감지·유한 재시도가 있고 포기하지 순간이동하지 않는다.
- 각 테스트는 새 브라우저 컨텍스트(= 빈 저장소 = 새 세이브)에서 정상 시계로 돈다.
- **fixture 테스트는 `lib.mjs open()`(`?qa=fixture`)를 쓰고, 보고서에서 "fixture"로 따로 표시한다.** 실제 플레이의 증거로 세지 않는다.
- 스크립트가 초록이라는 것은 시각 품질을 증명하지 않는다: 스크린샷과 녹화를 **직접 보고** 이상을 적는다. 사람의 재미나 실기기 검증은 증거 없이 주장하지 않는다.

이름 있는 검사는 `TESTS.md`.

## 5. 연속 실행 계약 (2026-12-12, 사용자 승인)

사용자가 Step 07* → #174 → … → #184의 **중간 승인 없는 연속 실행**을 명시적으로 승인했다. 이전의 "기반 검토·승인 전에는 Step 08을 시작하지 않는다" 문구를 **대체**한다. 유지되는 것: 기술 품질 게이트(실패하면 고치고 다시 돈다), 저장소 규칙, 다른 게임 불변, 비가역·외부 서버·결제·상용 출시 금지. 풀리지 않은 설계·밸런스는 보수적이고 되돌릴 수 있는 기본값을 택해 `[초안]`/위임 결정으로 적고 실제 플레이로 검증한다. 실기기·외부 자격이 없는 검사는 막힘이 아니라 **추적되는 미검증**으로 정직하게 적는다.

## 6. 시각 검사 계약 (Step 19, 2026-12-13) — "10 연속 렌더 프레임"
플레이어 애니메이션·입력·HUD를 바꾸는 모든 변경과, 새로 보이는 애니메이션 상호작용마다 `visual test`(`TESTS.md`)를 돌린다.
- **프레임은 진짜여야 한다**: `requestAnimationFrame` 래퍼가 Godot의 렌더 직후 같은 태스크에서 캔버스를 복사하고 게임의 프레임 id(`window.__qc_frame`, `?debug=telemetry`에서 `window.__qc_cap`이 켜졌을 때만)를 붙인다. id가 1씩 늘지 않으면 틈으로 보고하고 재시도한다. 스틸 복제·긴 간격의 정지 화면은 증거가 아니다.
- **측정은 픽셀에서**: 보고된 값(telemetry)은 *어디를 볼지*와 *어느 소스 프레임인지*만 알려 준다. 가슴 주머니 위치와 방향(거울/비거울)은 렌더된 캔버스에서 소스 패치의 NCC로 다시 찾는다. 가려져서(NCC < 0.75, reach는 0.7) 못 잰 프레임은 못 쟀다고 적고 통과로 세지 않는다.
- **합격 기준**(가림 없는 시야, game px): 주머니-루트 편차 RMS ≤ 1.0, max ≤ 2.0; 오른쪽 입력 = 거울, 왼쪽 = 비거울(telemetry와 픽셀 둘 다); 일정한 입력 중 idle/walk 깜빡임 0; 방향 전환 중 프레임당 주머니 이동이 그 프레임 길이에 비례한 한도 이내(한 프레임 28 px 점프 없음); HUD 지갑·Upgrade가 튜토리얼 첫 프레임부터 우상단. 위/아래는 앞·뒤 그림이 없어 **방향 판정을 하지 않고 안정성만** 잰다.
- `--fixture`는 첫 농장으로 옮겨 시야를 확보하는 설정이다(표시됨, 입력은 진짜). 옥수수가 가리는 자연 시작에서는 등록 수치가 참고용이다.
- 증거 형식: `evidence/stepNN/<label>/<sequence>/frames/fNN.png`(무손실 전체 프레임), `contact_2x5.png`(프레임 id·포즈·방향 표시, 분홍 십자 = 픽셀에서 찾은 주머니, 초록 원 = 게임이 그린다고 말한 위치), `report.json`(프레임별 입력·sim/카메라·기대 대비 관측).
