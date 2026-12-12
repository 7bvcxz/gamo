# ARCHITECTURE — 구조와 Motorio 재사용 표

상태: `[초안]` · 2026-12-12 · 감사 대상: `motorio/` 실제 파일 (Main 5.6k줄 · Sim 4.8k · Defs 3.5k · HUD 3.2k · MachineLayer 1.7k · Audio 786 · SaveMigration 478 …)

## 원칙

1. **시뮬레이션이 상태의 유일한 주인이다** `[확정]`. 뷰는 읽기 전용 스냅샷과 이벤트만 받는다. 입력은 *명령*이고, 명령은 표현 상태를 바꾸지 않는다.
2. **밸런스·정의·에셋 규격은 한 곳** `[확정]`. 수치는 `Defs`(상수 표)에만, 스프라이트 규격은 `tools/sprite/spec.json`에만. 문서에 손으로 옮겨 적지 않고 덤프 스크립트로 생성한다(Motorio `dump_balance.gd` 교훈).
3. 인터페이스는 **작게**. HUD·월드 레이어·플레이어·FX·오디오·저장 여섯 개뿐. ECS·전역 싱글턴 남발 없음 — Autoload는 `Audio` 하나.
4. 다른 게임의 코드는 **런타임에 import하지 않는다**. 필요한 패턴은 이 폴더로 *옮겨 쓰고* 파일 머리에 출처(`## Adapted from motorio/...`)를 적는다.

## 계층

```
Main (얇은 조율: 입력 모으기 → Sim.step → 이벤트 분배 → 뷰 갱신)
 ├─ Sim            RefCounted. 고정 스텝 권위 상태. 명령 in / 이벤트 out / 스냅샷 read
 │   ├─ Ledger     옥수수·돈·인벤토리 정수 원장 + 불변식
 │   ├─ World      구역 카탈로그, 청크 생성(시드), 희소 변경(delta)
 │   └─ Agents     자동 수확·줍기·기계 스케줄러 (플레이어와 같은 원장 API; 계약은 AUTOMATION_CONTRACT.md)
 ├─ Defs           const 데이터: 구역·업그레이드·장비·가공·경제 (단일 원본)
 ├─ Views (읽기만)  GroundLayer · CropLayer · ActorLayer(깊이 정렬) · FxLayer
 ├─ HUD            화면 공간. HudStyle(한 곳의 색·간격·글꼴) + Touch(조이스틱)
 ├─ Audio (Autoload)  이벤트→소리 은행, 버스, 우선순위, 폴리포니 상한
 └─ SaveStore      버전 붙은 스키마, 원자적 쓰기, 마이그레이션 훅
```

### 고정 스텝 `[초안]`
`Sim`은 `1/30 s` 고정 스텝. Main이 벽시계 `Time.get_ticks_usec()`로 누산(프레임당 상한 있음, 넘치면 기록). Godot의 `_process(delta)`는 한 프레임에 약 0.133초를 넘지 못한다는 AGENTS 교훈 때문에 `delta`를 믿지 않는다. 시뮬레이션은 같은 입력열이면 같은 결과(결정성 테스트).

### 수 표현 `[확정]`
- 개수·돈은 **int64**(GDScript `int`). 돈 단위는 `[초안]` **센트(1/100 $)**, 상한을 `Defs.MONEY_MAX`로 두고 `Ledger.add_money`가 검사한다.
- JSON/JS 경계에서 2^53을 넘을 수 있는 값은 **문자열**로 저장한다. 부동소수로 돈을 들지 않는다.
- 위치·애니메이션 시간은 float(표현·이동용), 저장 시 양자화.

### 월드 크기 `[확정]`
옥수수 10^12개를 배열로 만들지 않는다. 구역은 `(area_id, cell_index)`로 식별하고, 청크가 **보일 때만** 시드로 생성한다. 변경(수확·떨어짐·주움)은 청크별 희소 delta/비트셋, 다 비운 청크·구역은 요약으로 압축한다(Step 07, 13).

## 렌더링 `[초안]`
- 월드는 `Node2D` 몇 개의 `_draw()` 레이어. 식물·바닥은 **노드로 만들지 않는다**(Motorio GroundLayer/WorldLayer와 같은 방식). 정적 스프라이트는 청크 단위 캐시, 보이는 청크만 갱신.
- 깊이 정렬은 발(root) Y 기준. "플레이어 항상 위" 같은 우회 없음.
- 쿼터뷰 변환 한 쌍(`world↔screen`, `world↔grid`)을 한 파일에. 충돌 발자국은 그림과 독립.

## 입력 `[확정]`
조이스틱 하나, 손가락 소유권, `touchcancel`/포커스 손실/리사이즈에서 해제, 합성 마우스 억제(Motorio `TouchControls`의 750ms 가드 패턴), `emulate_mouse_from_touch=false`. 데스크톱 WASD/화살표는 테스트용.

## 테스트 `[확정]`
러너가 `SCRIPT ERROR`·`FAIL`·타임아웃을 실패로 센다(Godot가 0을 반환해도). 단위/통합(헤드리스), 결정성 재생, 브라우저 스모크(실제 HTTP, 실제 터치 이벤트), 성능 측정. 자세히는 `../TESTS.md`.

---

> 월드 구현의 실제 구조는 `WORLD_RENDERING.md`(Step 04). 이 문서의 계층도는 그 구현과 일치한다.

## 재사용 표 (Motorio 감사 결과)

| Motorio | 무엇을 하나 | 여기서는 | 이유 |
|---|---|---|---|
| `Main.gd` (5.6k줄) | 모든 것을 조율 | **얇게 다시** (수백 줄 목표) | 거대 Main은 Motorio 스스로 `Zone.gd` 표·술어 분리로 고치던 중이다. 구조가 아니라 교훈만 가져온다: 예외·장소 규칙은 한 표에 |
| `Sim.gd` / `Defs.gd` | 권위 상태 / 수치 표 | **패턴 채택**: 순수 RefCounted, 헤드리스 테스트, 수치는 Defs에만 | 내용은 공장·고양이용이라 복사 불가. `dump_balance.gd` 개념(문서는 덤프에서 생성)은 채택 |
| `HudStyle.gd` | 한 곳의 간격·색·`StyleBoxFlat` 패널 | **구조 채택, 팔레트 폐기** | 차가운 남색 팔레트는 따뜻한 가을과 맞지 않음. "한 함수가 모든 패널을 그린다" 구조만 |
| `HUD.gd` (3.2k줄) | 패널·창 모두 | 복사 안 함 | 크기·내용 모두 다름. 작은 HUD 셋(영역 표시·지갑·업그레이드)만 |
| `TouchControls.gd` | 오른쪽 휠 + 왼쪽 버튼 | **조이스틱만, 변경**: 8방향 스냅 **폐기→아날로그 360°**, 왼쪽 버튼 **폐기**, 750ms 가드·손가락 소유권·`_clamp_to_screen` 채택 | 이 게임은 버튼이 없다 |
| `PlayerActor.gd` | 걷기·달리기·채굴 시트, 발 기준점 | **발 기준점 개념·거리 기반 프레임·idle 안정화 채택** | 시트·상태는 이 게임의 것을 새로 |
| `GroundLayer/WorldLayer/MachineLayer` | `_draw` 기반 레이어, 화면 밖 `queue_redraw` 생략 | **채택**(청크 단위로 확장) | 노드 없는 그리기가 모바일에 맞다 |
| `FxLayer.gd` | 풀링된 +N·링·버스트·획득 비행 | **채택**(예산 상한 추가) | 같은 목적 |
| `WorldProgress.gd` | 대상 위의 닫히는 링 | **채택**(수확 HP 표시 등) | "세계가 말한다" 원칙과 일치 |
| `Audio.gd` / `Music.gd` / `default_bus_layout.tres` | 은행·버스·폴리포니·거리 감쇠 / 악보 재생 / 선언된 버스 | **Audio·버스 채택, Music은 재검토** | 런타임에 만든 버스는 웹에서 조용히 무음이었다(교훈). 버스는 `default_bus_layout.tres`에 선언 |
| `SaveMigration.gd` | v11→v12 변환 | 복사 안 함 | 첫 스키마부터 버전·훅만(Step 07). 마이그레이션은 변경이 생길 때 |
| `tools/sprite/spec.json` | 스프라이트 규격 단일 원본 | **구조 채택**, 값은 레퍼런스에서 다시 | "저장 해상도 = 표시 해상도" 원칙 채택 |
| `design/*.md`, `TESTS.md`, `PRESENTATION_RULES` | 문서 규약 | **채택** | 상태 태그·테스트 목록 규약 |
| `.gdignore` for design/ 교훈 | 문서 그림이 PCK에 실림 | 채택 | `design/`·`evidence/`·`tools/`에 둔다 |
| 8방향 스냅·왼쪽 3버튼·Z/X/C 키 | 공장 조작 | **복사 금지** | 이 게임의 입력 규칙과 반대 |
