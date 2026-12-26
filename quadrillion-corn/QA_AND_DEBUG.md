## Step 28 (1부) — GAMO Studio 시계 이음새 (Studio #224, v0.1.13)
- **출시 동작은 그대로다.** 게임의 시계는 여전히 `Main._realtime_ticks`(이전 `_process` 앞부분을 그대로 옮긴 함수): 벽시계를 쌓아 1/30 s 틱으로 쓰고, 한 프레임에 최대 8틱, 나머지는 `dropped_ticks`로 센다. 줄 순서·부동소수 계산도 같다. 바뀐 것은 함수로 나눈 것(`_tick`·`_held`·`_pacer_rebase`·`_frame_metrics`)뿐이고, 1x A/B가 Step 27과 같은 저장 상태 해시(300·900·1,800틱)를 다시 낸다.
- **이음새(`Main.studio_seam`)는 GAMO Studio 어댑터만 켠다.** 게임 안의 어떤 코드도 부르지 않고, `_ready`가 이음새의 물리 단계를 끈다(`set_physics_process(false)`). 브라우저·플레이어 실행에서는 영원히 꺼져 있다. 켜지면(Studio의 engine-fixed-step·step 시계) `_physics_process`가 **엔진 물리 단계 하나에 정확히 한 틱**을 돌린다: 벽시계 없음, 8틱 상한 없음, 버림 없음. Studio는 `--fixed-fps 30`으로 띄우고 물리 속도를 30으로 맞춘다(프로젝트 설정 60은 그대로 — 게임은 엔진 물리를 쓰지 않는다). 게임 자신의 정지 규칙(세로 화면, `UPGRADE_PANEL_PAUSES`)은 그대로 먼저 묻는다. 이음새가 꺼지면 페이서는 '지금'부터 다시 시작한다(밀린 시간을 따라잡지 않는다).
- **이벤트 싱크**: `_dispatch`가 모든 시뮬레이션 이벤트를 `studio_sink`(설정된 경우만)에 한 번씩 건넨다. Studio가 64칸 텔레메트리 로그를 거치지 않고 모든 이벤트를 본다.
- **표현의 시계**: 이음새가 켜지면 보간 alpha는 1(그 틱의 상태를 그림), 월드의 장식 움직임은 프레임 시간의 합으로 돌고(0.1.14부터 벽시계를 읽는 것이 없어 `clock_msec`를 지웠다), 힌트 갱신 주기는 `WorldView.frame_no()`가 틱을 돌려준다(출시 상태에서는 엔진 프레임 수). HUD의 카드 반짝임(450 ms)·열쇠 흔들림·알림·확인 대기·소리는 벽시계로 남는다(Studio 매니페스트에 선언).
- **시험**: `tests/unit/test_studio_seam.gd`(23 체크: 출시 상태에서 꺼짐·페이서가 틱함, 켜면 물리 단계 30번 = 30틱·`_process`는 틱하지 않음·5 s 정지를 따라잡지 않음, 싱크가 발걸음까지 모든 이벤트를 받음, 그리는 위치 = 틱의 위치, 세로 화면이 틱 사이에도 정지를 걸고 풂, 끄면 페이서가 지금부터 재시작, 같은 입력 두 번 = 같은 저장 상태). `tests/run.sh` 37/37.
- **Studio 감사에서 찾았고 이 단계에서 고치지 않은 것**(출시 저장·규칙이 바뀌므로 2부에서 결정): `Sim.swings`(Finale·Shockwave 발동 주기), `proc_cd`, `_full_notice`, `Frontier._rates_cache`가 저장되지 않고 `adopt()`도 초기화하지 않아 불러오기 후 연속 실행과 갈라질 수 있다. `FxLayer._draw_automation`/`_draw_machine`이 그리는 중에 빈 `Robots.depot`/`Sim.proc` 항목을 만든다(그리는 틱에 결정적).

## Step 27 — 안전한 새 게임 초기화 (#195, v0.1.12)
- **진입점은 하나**: 설정 모달 맨 아래 "Reset Game / 게임 초기화"(구분선 아래, 위험색 빨강 버튼). **Upgrade 패널 머리의 Reset(두 번 탭 무장)은 삭제**했다(`reset.label`/`reset.armed`/`Defs.RESET_CONFIRM_SECONDS`/`reset_armed` 전부 지움). 누르면 **별도 확인 모달**("Start over? All game progress will be deleted." / "게임을 처음부터 시작할까요? 모든 진행 상황이 삭제됩니다.")이 설정 위에 뜬다: 취소/Cancel(초록, 포커스 링 = 안전한 기본값)과 초기화/Reset(빨강), 두 버튼 사이 ≥ 24 px.
- **확인은 오직 확인 모달의 Reset 버튼을 눌렀다 떼는 것**(`Hud._release_confirm`가 `reset_confirmed`를 내는 유일한 곳). 밖 탭은 확인도 취소도 아님(삼켜짐, 아래 설정·카드로 안 샘), Esc·Enter·Space는 **취소**(키보드로는 절대 확인 안 됨, echo 무시), 열린 뒤 450 ms(`CONFIRM_ARM_MSEC`) 안의 Reset 눌림은 무시(더블 탭), 누름과 뗌이 모두 버튼 위여야 함, 모달이 열리기 전에 시작된 터치는 `_owned`가 비워져 무효, 시간 초과로 확인되는 경로 없음. 열고 닫을 때 스틱·이동 키를 놓는다. 취소는 정확한 no-op(원장·구역·설정 모달 상태 동일, 시험이 비교).
- **확인 뒤 순서**(`Main._reset_game`): ① 저장 게이트를 닫는다(`_reset_gate`: 자동 저장·백그라운드 저장·대기 중인 `_save_t` 전부 `save_now`에서 거부) → ② `Store.erase_all`이 **이 게임의 모든 복구 세대**(`quadrillion_corn_save.json` + `.bak` + `.tmp` + `.legacy.bak` + `.erased`)를 진짜 삭제(`.erased`의 "한 단계 undo"는 초기화에서는 더 이상 남기지 않음; 평소 `Store.erase`는 그대로) → ③ `sim.reset()`(기존 `Sim.adopt(Sim.new())` 수명주기 = 일반 새 게임과 같은 시드 정책), `view.enter_area`(FX·카메라·띠 정리), `hud.reset_view_state()`(모달·탭·깜빡임·스틱·알림), 오디오 한 소리 정지(`Audio.stop_voices`, 음소거·볼륨·설정 파일은 그대로), 큐에 있던 이벤트 폐기(adopt가 비움), 페이드·`_dev_move`·픽스처의 `_block_save` 해제 → ④ **웹에서는 IndexedDB(`/userfs`·`FILE_DATA`)에 이 게임의 키가 하나도 없게 될 때까지 기다린 뒤에만** "새 게임" 알림과 게이트 해제(`_flush_js`/`_poll_reset`; 기다리는 동안 "Resetting..."). 지워지지 않거나(6초) IndexedDB가 열리지 않으면 `reset_state="failed"`와 현지화된 실패 알림("Reset could not be saved - the old save may return after a reload. Try again.")을 띄운다 — 메모리의 게임은 이미 새 게임이고 다시 시도할 수 있다. 엔진이 `FileAccess`/`DirAccess` 삭제를 IDBFS로 알아서 동기화하는 것(`remove_absolute` → IDB 키 삭제)을 시험이 직접 IDB를 읽어 확인한다.
- **범위**: 이 게임 파일 이름만 이름으로 지운다(`SaveStore.RECOVERY_SUFFIXES`). **다른 localStorage 키·다른 IndexedDB·같은 `/userfs`의 다른 게임 항목·언어/소리 설정 파일은 건드리지 않는다**(센티널 시험). `.corrupt-<시각>` 격리 증거는 아무것도 자동으로 읽지 않으므로 남긴다.
- **여러 탭**: 같은 origin의 탭들은 IndexedDB를 공유하고 각자 메모리에 옛 게임을 들고 있다. 초기화한 탭이 `BroadcastChannel('quadrillion_corn')`으로 알리면 다른 탭은 `stale_tab`이 되어 **저장을 영구히 거부**하고(`save_now`), 자기 메모리의 파일 사본을 지우고(IDBFS가 되살리지 못하게), "The game was reset in another tab. Reload this page."를 3600초 띄운다. 새로고침하면 초기화된(또는 이후 진행된) 저장을 읽는다. 한계: BroadcastChannel이 없는 브라우저, 초기화 직전에 다른 탭이 이미 쓴 저장 한 번(초기화가 그 뒤에 지우므로 사실상 없음), 탭 B가 알림을 받기 전 몇 ms 사이의 저장.
- **시험**: `tests/unit/test_reset.gd`(HUD 흐름·확인 우회 전부·4개 크기×2개 언어 배치·실제 Main으로 후반 상태 + 5개 복구 파일 + 센티널 파일 → 지운 뒤 페이로드가 `Sim.new()`와 JSON 동일·해시 동일·로드 시 `none`·설정/음소거 유지·게이트·stale 탭·반복·실패 알림), `tests/e2e/play_reset.mjs`(아래 TESTS.md), `save.mjs`·`test_hud`·`test_loc` 갱신. 새 키 7개는 EN/KO 모두(`reset.question/cancel/confirm`, `settings.reset`, `notice.resetting/reset_failed/other_tab`), 한글 글꼴을 다시 잘랐다(324자, 102 KB).
- **픽스처 한정 개발 명령**(`?qa=fixture`만): `tools`(own/equip), `recovery_files`(남은 복구 세대 흉내), `pending_save`(자동 저장이 지금 예정). 스냅샷 `save.reset = {state, count, gate, stale_tab, recovery}`, HUD 사각형 `set_reset`·`conf`·`conf_cancel`·`conf_reset`·`confirm_open`.

## Step 26 — 영어/한국어 현지화 + 설정 창 (v0.1.11)
- **구조**: `scripts/Loc.gd`(EN·KO 표, 안정 키 `hud.upgrade`·`tool.pitchfork`·`talent.chain.text`…, `{이름}` 자리표시자, 영어 fallback, 없는 키는 키 자체를 돌려주지만 시험이 UI에 그런 키가 없음을 강제), `scripts/Settings.gd`(설정 파일 `user://quadrillion_corn_settings.cfg`의 **유일한 쓰기 경로**: 읽고 → 한 값 바꾸고 → 임시 파일에 저장 → 교체; `Audio`는 `audio`, `Loc`은 `ui/locale` 섹션). 시뮬레이션·저장 스키마·이벤트 id·도구/재능 id는 그대로다 — 화면의 이름은 id로 `Loc`에서 찾는다. 판매 이벤트의 `text`는 영어로 고정(`Fmt.money(c, "en")`)하고 화면은 `cents`로 현재 언어 표기를 만든다.
- **언어 선택**: `QC_LOCALE`(시험용 환경변수, `tests/run.sh`가 `en`으로 고정) > 저장된 명시적 선택 > 브라우저/OS 언어(`ko*` → 한국어, 그 외·빈 값·미지원 → 영어). **되돌릴 수 있는 UX 기본값**: 한 줄(`Loc.initial()`)만 바꾸면 된다. 잘못된 locale은 거부(크래시 없음, 상태 불변).
- **설정 창**: 톱니(Area Corn 패널 오른쪽, 시각 32 px·히트 ≥ 44 css px, 튜토리얼 첫 프레임부터)가 모달을 연다(언어·소리·닫기). 모달은 포인터를 소유한다(밖 탭 = 닫기, 안쪽 빈 곳은 삼킴, 뒤 Upgrade·카드로 새지 않음), 열고 닫을 때 `stick.cancel()`과 이동 액션 해제, Esc로 닫힘, Upgrade 패널과 동시에 열리지 않는다. 월드 시계는 멈추지 않는다(Upgrade 패널과 같은 정책, `UPGRADE_PANEL_PAUSES=false`) — 그래서 로봇은 모달 뒤에서도 일한다. **Sound 칩은 Upgrade 패널 머리에서 설정 창으로 옮겼다**(중복 없음); `hud.sound` 사각형은 이제 모달의 소리 버튼이다(`audio.mjs`가 `settings` 브리지 키로 연다). **Reset은 Upgrade 패널 머리에 그대로**(Step 27이 옮김; 진입점은 하나).
- **글꼴**: 엔진 기본 글꼴에는 한글이 없다. Noto Sans KR(SIL OFL 1.1, `assets/fonts/OFL.txt`)을 `tools/build_kr_font.cjs`로 ASCII + `Loc.gd`/`Fmt.gd`에 나온 글자만 잘라(209 한글 + ASCII, wght 400 고정) `assets/fonts/NotoSansKR-subset.ttf`(약 100 KB)로 넣고 `ThemeDB.fallback_font.fallbacks`에 한 번 추가한다 → HUD(`_font`)·FxLayer 팝업·WorldView 문구·회전 카드·Label이 모두 한글을 그린다. `test_loc`이 **모든 한국어 글자에 `Font.has_char`**를 검사한다(번역을 고쳤는데 글꼴을 안 다시 만들면 실패). 새 한글 글자를 쓰면: `NODE_PATH=/tmp/fonttool/node_modules node tools/build_kr_font.cjs` 후 `godot --headless --path . --import`.
- **PCK 크기**: v0.1.10 3,146,372 B → v0.1.11 3,225,748 B (**+79,376 B, +2.5%**; 글꼴 약 100 KB가 압축돼 들어감 + 코드/문구).
- **한국어 표기**: 큰 수는 만(10^4)·억(10^8)·조(10^12)·경(10^16) — `$12.4만`, `$150만`, `1.2만`, 10^12는 `1조`. 만 미만(돈은 $10,000 미만)은 정확한 수, `$`와 정수는 그대로(환율 환산 없음). 도구 사다리: 손/쇠스랑/갈퀴/칼/부메랑/진공청소기/유탄발사기/대포/레이저포/공습/대형폭탄. 문구는 AI 초안이며 사람 검수 전이다.
- **시험**: `tests/unit/test_loc.gd`(키·자리표시자 일치, 모든 한국어 글자가 글꼴에, 설정 파일 병합, 레이아웃 겹침 4개 크기×2개 언어, 모달 입력 소유), `tests/e2e/play_settings.mjs`(진짜 터치/마우스, 양쪽 언어 모든 탭·팝업·알림·모달 스크린샷, 연속 프레임, 소리·언어 리로드). 결과와 스크린샷 검토 내용은 아래 "결과" 참고.
- **결과** (헤드리스 Chromium 소프트웨어 GL, 부하 1–10 — 실기기 아님): `tests/run.sh` 35/35 (`test_loc` 247 체크), `play_settings.mjs` 전체 78/78(640×360·844×390·915×412 터치, 1280×720 마우스, 해시/진행 불변, 처음 접속 언어 5종, 세로 회전 카드 2종) + 푸터 간격 수정 뒤 844×390 25/25·1280×720 12/12 재실행, `audio.mjs` 21/21(소리 토글을 설정 창에서 누르도록 고침), `hud.mjs` 121/121, `save.mjs` 21/22 — 남은 1개는 손상 저장 시험이 남기는 엔진 콘솔 오류(`Parse JSON failed`)로 **변경 전 빌드(0.1.10)에서도 똑같이 실패**한다(회귀 아님). 스크린샷(`evidence/step26/<크기>/`)을 눈으로 확인: 두 언어 모든 탭·팝업·알림·모달에서 글자 깨짐(두부) 없음, 한글 가독성 OK. 눈으로 잡아 고친 것: **재능 탭 아래 별 칩(`x N`)이 `Found …` 줄과 겹치던 기존 결함**(영어도 동일) → 줄을 오른쪽으로 옮김. 연속 프레임: 설정 창을 여는 14프레임(ID 연속, `evidence/step26*/frames-settings-open/`).
- **알려진 한계**: Debug 창/`__qc` 텔레메트리/개발 표식(`FOUNDATION DEV BUILD`)은 영어, 웹 로더 HTML 문구는 번역하지 않음(게임 캔버스가 뜨기 전), 한국어 문구는 모국어 검수 전, 실기기 시험 없음(헤드리스 Chromium 소프트웨어 GL), 한글 글자 폭이 영어보다 넓은 곳은 크기를 줄이지 않고 문구를 줄였음(재능 카드 설명은 영어보다 짧게).

## Step 25 — GridPack v03 도구 아이콘 통합 (v0.1.9)
- 출처: Drive `06_Gamo/01_QuadrillionCorn/QC_GridPack_v03.zip`(7,497,815 B), manifest v03 "normalized candidates; in-engine validation pending". rclone(`gdrive:`)으로 내려받음(공개 링크는 로그인 페이지만 반환).
- **채택**: `02_tool_icons.png`(512x384, 셀 128x128, 11개) → `assets/art/gridpack/` + 매니페스트 발췌 `tool_icons.json`(출처·해시·콘텐츠 사각형). Tools 탭 카드의 아이콘으로 사용(손 제외 10개; Hand는 카드가 없음). 도구 ID→아이콘 ID 매핑은 `Hud.ICON_ID`. 그려진 픽셀 영역(content_rect)만 비율 유지로 맞춰 그림(늘리지 않음), 128→약 44px 축소이므로 mipmaps + LINEAR_WITH_MIPMAPS(HUD 캔버스). 살 수 없는 도구는 투명도 55%.
- 검증: `tools/art/check_gridpack.gd` — 파일 SHA-256, 아틀라스 크기, 셀별 콘텐츠 경계=매니페스트(1~2px 허용; giant_bomb 1px 차이), 투명 여백 ≥ 7, 셀 밖으로 번짐 없음 → PASS(11/11).
- **미채택(보류) 및 이유**: `03_handheld_tools`/`04_large_tools`(월드 스프라이트) — 손 잡는 지점(grip)·방향·구운 효과 주석이 없고 Step 19 가슴 앵커와 맞춰야 하므로 이번에는 기존 절차적 손 그림/효과 유지(Step 23). `01_character_*`(포즈 후보, 바구니 구움·방향 미검증), `05_crop_states`(흙 구움), `11_projected_tiles_REFERENCE`(참고 전용), `12_robots`, `13~16`(공장/물류/건물/소품), `17_fx`, `06`~`10`, `07` — 이번 단계에서 통합·검증하지 않음(현재 더 나은/검증된 에셋 유지).
- 한계: 실기기 시험 없음. 월드 스케일(960x540 논리 해상도에서 카테고리별 크기) 검증은 아이콘(UI)에 한정. 팩 전체 통합은 미완.

## #192의 마무리 — 언제 무엇이 오는가 (v0.1.14)

**무엇을 쟀나.** `tools/balance/pace.gd`의 봇이 규칙대로 걷고, 베고, 줍고, 팔고, 번 돈으로만 산다. 돈도 위치도 넣어 주지 않는다. 쉬지 않고, 옥수수가 어디 있는지 안다. 사람이 아니므로 **순서와 비율**로 읽는다. 단위는 게임 시간의 분이다.

| 순간 | 도구 먼저: 전 | 후 | 가장 싼 것 먼저: 전 | 후 | 재능 없이: 전 | 후 |
|---|---:|---:|---:|---:|---:|---:|
| 열쇠 | 1.7 | 1.7 | 1.7 | 1.7 | 1.7 | 1.7 |
| 첫 판매·첫 업그레이드 | 2.3 | 2.3 | 2.3 | 2.3 | 2.3 | 2.3 |
| 첫 황금 | 5.0 | 5.0 | 5.0 | 5.0 | 5.0 | 5.0 |
| 첫 로봇 | 11.7 | 13.0 | 11.7 | 11.7 | 12.1 | 13.7 |
| 쇠스랑 | 22.7 | 12.2 | 40.8 | 36.1 | 27.3 | 12.8 |
| 갈퀴 | 30.2 | 21.3 | 42.1 | 40.9 | 35.5 | 23.5 |
| 첫 농장 끝 | 38.2 | 35.7 | 37.5 | 37.5 | 43.8 | 38.7 |
| 칼 | 42.2 | 38.3 | 49.5 | 46.5 | 47.9 | 41.5 |
| 부메랑 | 45.3 | 41.3 | 54.3 | 51.9 | 51.5 | 44.8 |
| 진공 | 53.3 | 46.2 | 64.5 | 선물 | 59.8 | 49.6 |
| 유탄발사기 | 63.6 | 53.5 | 75.6 | 66.7 | 70.7 | 57.3 |
| 대포 | 75.1 | 선물 | 79.0 | 74.8 | 84.4 | 선물 |
| 레이저 | 82.0 | 66.6 | 82.6 | 76.7 | 92.7 | 71.8 |
| 공습 | 86.5 | 75.2 | 84.3 | 79.7 | 98.2 | 82.0 |
| 대형 폭탄 | **91.0** | 81.4 | 87.7 | 82.3 | **103.7** | 89.6 |
| 마지막 농장 끝 | **91.3** | 86.3 | 90.4 | 88.4 | **100.9** | 92.4 |
| 황금 15개 | 209.9 | 206.2 | 202.7 | 201.1 | 242.3 | 235.6 |
| 세계의 끝 | 215.9 | 212.2 | 208.7 | 207.0 | 248.3 | 241.5 |

- **고친 문제 1.** 가장 비싼 도구가 쓸 곳이 없어진 뒤에 왔다. 폭탄을 산 지 18초 만에 마지막 농장이 끝났고, 재능 없이 하면 농장이 끝난 뒤에야 샀다. 지금은 3–6분을 쓴다. 여전히 짧다.
- **고친 문제 2.** 레이저와 공습이 대포보다 적게 거뒀다(분당 622·659 대 792). 줍기가 병목이었다. 진공의 거리 1.5→2.4, 속도 1.5→2.0, 개수 8→12, 레이저 폭 0.8→1.3, 공습 반경 1.1→1.5.
- **고친 문제 3.** 두 번째 농장의 선물이 갈퀴였는데, 그때는 누구나 갈퀴를 가지고 있었다. 이제 이미 있으면 아직 없는 다음 도구를 준다.
- **재능 없이도 끝난다**(4.0시간). 황금 15개는 모두 끝나기 전에 나온다.

처리량(농장 1, 60초, 업그레이드 0, `tools/throughput_curve.gd`). 이제 모든 줄이 앞 줄보다 많다.

| 수확 | 줍기 | 전: 주운 수/분 | 후 |
|---|---|---:|---:|
| 손 | 손 | 20 | 20 |
| 쇠스랑 | 손 | 53 | 53 |
| 쇠스랑 | 갈퀴 | 66 | 66 |
| 칼 | 갈퀴 | 122 | 122 |
| 부메랑 | 갈퀴 | 137 | 137 |
| 부메랑 | 진공 | 379 | 379 |
| 유탄발사기 | 진공 | 584 | 636 |
| 대포 | 진공 | 792 | 977 |
| 레이저 | 진공 | 622 | 1,084 |
| 공습 | 진공 | 659 | 1,304 |
| 대형 폭탄 | 진공 | 993 | 1,611 |

- **남은 질문.** 마지막 농장이 끝난 뒤 세계의 끝까지 약 두 시간은 Frontier의 집계가 돈다. 그동안 손으로 할 일은 사는 것뿐이다. Step 17의 설계이고, 이번에 바꾸지 않았다.

## Step 24 — 밸런스·적대적 시험·성능 게이트 (v0.1.8)
- 처리량 곡선(`tools/throughput_curve.gd`, 농장 1 밀집 구역 60초, 업그레이드 레벨 0, 옥수수 $1, 순간이동 이동 시간은 청구하지 않음; 초안):

| harvest | collect | cut/min | ears/min | $/min (corn $1) | cost to reach (cents, cumulative) | payback of last purchase (min) |
|---|---|---|---|---|---|---|
| hand | hand | 20 | 20 | 20 | 0 | - |
| pitchfork | hand | 54 | 53 | 53 | 15000 | 4.5 |
| pitchfork | rake | 66 | 66 | 66 | 35000 | 15.4 |
| knife | rake | 122 | 122 | 122 | 95000 | 10.7 |
| boomerang | rake | 140 | 137 | 137 | 195000 | 66.7 |
| boomerang | vacuum | 379 | 379 | 379 | 445000 | 10.3 |
| grenade | vacuum | 600 | 584 | 584 | 1045000 | 29.3 |
| cannon | vacuum | 819 | 792 | 792 | 2545000 | 72.1 |
| laser | vacuum | 927 | 622 | 622 | 5045000 | - |
| airstrike | vacuum | 989 | 659 | 659 | 10045000 | 1351.4 |
| giant_bomb | vacuum | 1507 | 993 | 993 | 22045000 | 359.3 |

- 재가격(초안, 센트): pitchfork 15000, rake 20000, knife 60000, boomerang 100000, vacuum 250000, grenade 600000, cannon 1.5M, laser 2.5M, airstrike 5M, giant bomb 12M. Step 23 대비: 초반 회수를 5~15분대로 낮췄고 후반 도구 위력(반경·수량·속도)을 올렸다. Vacuum은 줍기 병목을 줄이도록 +8개·+1.5/s. 옛 도구 ID는 도구를 그대로 가진 채 이관(옛 가격이 더 비쌌음).
- 한계(정직): 후반(laser 이후) 도구의 회수 시간은 업그레이드 0 기준으로 여전히 수백 분이다(Corn Price 레벨·로봇·Frontier가 곱해지는 것을 이 표는 포함하지 않는다). 줍기 병목 때문에 도구를 올려도 ears/min이 선형으로 늘지 않는다.
- 실제 새 플레이(play_farm): 튜토리얼 106초, 첫 판매 139초, 농장 10분 동안 $160(손만) → 첫 업그레이드(~$12)는 약 3분, 피치포크($150)는 손만으로 약 9~10분 지점. 황금 첫 발견 시간은 이번에 측정하지 않았다.
- 적대적 시험 `tests/unit/test_tool_adversarial.gd`(35): 청크 경계를 가로지르는 대형 공격(중복 대상 없음·상한 48), 플레이어+수확 로봇+수집 로봇+Chain+폭탄 동시, 마지막 작물, 가득 찬 바구니(드롭 유지·여유가 생기면 수거), 스윙 중간 저장→로드, 동일 설정 두 번 실행 시 같은 상태 해시, 폭탄 1분 이동 중 틱당 이벤트 상한.
- 미구현: 선택적 카메라 흔들림/모션 감소, 도구별 전용 효과음(기존 소리 재사용), 황금 발견 전용 VFX 재검토, 실기기 시험.

## Step 23 — 수확 도구 사다리 (v0.1.7)
- 순서(확정): Hand → Pitchfork → Rake → Knife → Boomerang → Vacuum Cleaner → Grenade Launcher → Cannon → Laser Cannon → Airstrike → Giant Bomb. 역할(확정): **Rake·Vacuum = 수집 전용**(slot pickup, 베지 않음), **나머지 8개 = 수확 전용**(slot harvest, 줍지 않음), Hand = 두 슬롯 모두(기본 스케줄러 둘). 새로 산 도구는 자기 슬롯만 자동 장착.
- 가격 [초안] 40k/70k/150k/300k/500k/900k/1.8M/4M/9M/25M cents. 옛 ID 매핑(`Defs.LEGACY_TOOLS`): sickle→pitchfork, power_cutter→knife, corn_vacuum→vacuum, combine→grenade — **가격이 같아** 보유 가치가 그대로(재구매·환불 없음). 스키마 12가 저장의 보유/장착 ID를 매핑한다.
- 발자국(`pattern`, `Sim._choose_plants`): poke/arc = 가장 가까운 N그루, boomerang = 같은 대상에 되돌아오는 2차 타격(`boomerang_back`), burst = 첫 대상 주변 원(grenade 1.3, cannon 1.6), line = 플레이어에서 대상 방향 폭 0.5 띠, strike = 5개 원(십자), wave = 반경 3.0. 모두 실제 서 있는 식물만, 안정 순서, `harvest_amount`와 `PATTERN_MAX_TARGETS`(48)로 제한. 타격은 기존 HP/컷/드롭 원장 그대로, 판매에 직접 영향 없음.
- 표시: Tools 탭이 HARVEST(2열)와 COLLECT(1열)로 나뉘고 "ACTIVE NOW"가 두 슬롯의 활성 도구와 대상 수를 보여 준다. 손에 든 그림 8종 + 효과(부메랑 곡선·유탄/대포 궤적과 지면 원·레이저 빔·공습 그림자와 원 5개·대형폭탄 씨앗과 확장 파동)는 절차적 임시 아트(완성 아트 아님). 시뮬레이션은 타격을 `HARVEST_HIT_DELAY`에 한 번에 적용하고, 파동의 확장은 표시만 한다.
- 증거 도구: `tests/e2e/capture_fx_demo.mjs`(**fixture `fx_demo`** 로 모양을 재생, 시뮬레이션 변경 없음, 18프레임 연속), `capture_tool_fx.mjs`.
- 테스트: `tests/unit/test_tool_ladder.gd`(110), `test_equipment.gd`(137), `tests/e2e/play_tools.mjs`(62), `play_equipment.mjs`(37).
- 한계: Boomerang 되돌림은 2차 타격만(화면의 곡선은 표시), 효과음 재사용, 드라이브 에셋 팩은 Step 25에서 통합, 도구별 속도·가격은 초안(측정 표는 보고서).

## Step 22 — 재능 트리 (v0.1.6)
- 노드 10개, 비용 1–4, 총 26 > 평생 15점 [초안 전부]. 열: 물류(Corn Magnet 2 → Deep Basket 3), 경제(Critical Sale 2 → Pop Mastery 3 → Parallel Pans 3), 수동(Overkill 1 → Chain Harvest 2 → Shockwave 3), 자동화(Overclock 3; Grand Finale 4는 Shockwave + Overclock 필요). `Defs.TALENTS`의 `req`가 선행 조건, 순서는 선행 먼저.
- 효과(모두 실제 식물에만, 1단계만, 스윙당 상한): Chain = 컷 뒤 1그루 추가 타격, Shockwave = 8번째 스윙마다 사거리 내 최대 8그루, Finale = 20번째 스윙마다 1.5배 사거리 최대 12그루 2배 피해(같은 스윙이면 Finale만), Deep Basket = 용량 +60, Pop Mastery = 팝콘/시즈닝 가격 ×130%(옥수수는 안 만듦), Parallel Pans = 가공 단계 ×60% 시간, Overclock = 로봇 move/speed/loading ×125%(수확량·가격은 그대로). 황금 옥수수를 늘리는 효과는 없다.
- Factory Key / Seasoning은 재능이 아니다: 첫 농장을 떠나면 팝콘 기계, 두 번째를 떠나면 시즈닝(`Sim.processor_active/seasoning_on`). 스키마 11: 구 저장의 두 재능은 `unlocks`로 바뀌어 기계가 유지되고 점수가 환불된다(`legacy_converted`, 실제 스키마 10 파일 로드 시험 있음).
- 되돌리기: 카드 탭으로 환불(다른 재능이 필요로 하면 거부), 무료 Respec 버튼은 지불한 점수를 정확히 돌려준다(보유 + 사용 = 획득 불변). 바구니가 작아질 용량보다 많이 들어 있으면 Deep Basket 해제/Respec은 거부되어 아무것도 잃지 않는다.
- 탭에서 평생 수집 `Found x/15`와 미사용 `Unspent`가 따로 보인다. Debug `golden.tree`, `total_tree_cost`, `capacity`, `legacy_converted`.
- 3개 15점 빌드 비교(`tools/talent_builds.gd`, 같은 60초 수동 플레이): manual 690 vs 없음 450 plants, economy 팝콘 195c·단계 27틱, automation 로봇 ×1.25 + 540 plants. 수치는 초안. 미구현: Boomerang, Remote Sale, Bottomless 외 후보 노드.
- 테스트: `tests/unit/test_talent_tree.gd`(184), `tests/e2e/play_talents.mjs`(31, 데스크톱 1280x720 + 작은 가로 844x390), 게이트 전체.


## Step 21 — 전설 황금 옥수수 (v0.1.5)
- 평생 15개(`Defs.GOLDEN.cap`). [초안] 분배: tutorial 0 / farm_1 3 / farm_2 2 / farm_3 2 / farm_4 3 / Frontier 5. 농장 슬롯 k는 식물 id를 n등분한 k번째 구간의 해시 위치(`AreaGen.golden_ids`), Frontier 슬롯 k는 카탈로그 옥수수를 5등분한 k번째 구간의 고정 번호(`Frontier.golden_index`)를 집계 수확이 넘을 때 지급.
- 출처 ID: `plant:<uid>`(카탈로그 식물) / `frontier:<k>`만 유효, 그 외·16번째는 `_grant_golden`이 거부. 마일스톤·영역 보상·Frontier 영역 보상 제거(farm_4 보상은 corn_price +5 초안).
- 심기 단계는 일반 옥수수와 동일(색조·별 없음). 베면 일반 이삭 + 황금 이삭, 로봇이 베면 즉시 수거 + 알림 1회(`golden_found_by_robot`).
- 저장 스키마 10: 구 잔액을 최대 15, 카탈로그 슬롯에 결정적 매핑(`Sim.cap_golden`), 초과 재능 환불(Factory Key 유지), `.legacy.bak` 보관. Debug에서만 `golden.area_sources`, `migration`.
- 테스트: `tests/unit/test_golden.gd`(81), `tests/e2e/play_golden.mjs`(23), 게이트 전체. 한계: 구 저장 파일 실제 로드 시험 없음(함수 단위만), 효과음 재사용, 연속 프레임은 접근 구간.
