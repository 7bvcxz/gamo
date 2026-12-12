# quadrillion-corn — 테스트 목록

무엇이 어떤 결함을 막고, 어떻게 돌리는지. **종료 코드로 판단하지 않는다** — Godot headless는 SCRIPT ERROR 뒤에도 0을 돌려주고, 끊긴 함수 앞의 검사만으로 PASS를 찍는다(AGENTS 교훈 2026-09-27).

## 전부 돌리기

```
quadrillion-corn/tests/run.sh               # 단위 테스트 전부 + 실제 Main 씬 헤드리스 부팅
quadrillion-corn/tests/run.sh test_sim      # 이름에 test_sim이 들어간 것만
quadrillion-corn/tests/run.sh --selftest    # 러너 자신이 나쁜 입력을 거부하는지 증명
```

러너(`tests/run.sh`)가 파일을 통과시키는 조건: 시간 안에 끝남(걸리면 KILL = 실패) · `PASS <이름>` 판정 줄이 있고 `FAIL` 줄이 없음 · `SCRIPT ERROR`·`ERROR:`·`WARNING:` 줄이 없음. 깨끗한 체크아웃에는 `.godot/`가 없으므로 먼저 `--import`를 한다. 출력은 `test-results/`(gitignore)에 파일로 남는다.

## 단위·통합 (헤드리스)

| 파일 | 막는 것 |
|---|---|
| `tests/unit/test_sim.gd` | 고정 스텝(30틱=1초), 대각선이 더 빠른 것, 아날로그 세기, 입력 재생 결정성(같은 입력 → 같은 해시) |
| `tests/unit/test_project.gd` | 프로젝트 계약을 **실제 설정에서** 읽음: 960×540, canvas_items/expand, 가로, 터치→마우스 에뮬레이션 꺼짐, GL Compatibility, 전용 user 디렉터리(웹 origin 공유), 단일 스레드 Web preset, export 제외 폴더, 총량 10^12 |
| `tests/unit/test_art.gd` | 아트 파이프라인 계약: 제공 원본 sha256 불변, 검증 게이트 18개 전부, manifest 개수(16·8·3·9)와 placeholder 정확히 둘, 한 방향 명시, 애니메이션 프레임 존재, 밉맵·무손실 import, 키잉 단위(종이 제거·그림자 제거·조각 제거) |
| `tests/unit/test_world.gd` | 변환 왕복·화면 AABB가 모서리를 덮음, **구역마다 정확히 count개·칸 중복 없음·uid 유일·구역 안**, 이웃 간격 ≥ 0.4, 두 월드가 같은 식물(위치·id), 청크가 이전 생성 순서와 무관, 반경 질의 = 브루트 포스 + 가까운 순, 작은 질의는 청크 ≤ 4, 캐시 상한, **10^12 구역에서도 O(1)·왕복 정확**, uid 40비트 분할, `mulmod` 정확성(10^12), 충돌(울타리·소품 발자국·미끄러짐) |
| `tests/unit/test_view.gd` | 카메라(5개 종횡비에서 경계 밖 안 봄·좁은 축은 가운데·진동/오버슈트 없음·프레임율 독립), 띠 z = 띠 번호, **플레이어 z가 발을 따라감**(남쪽일수록 큼), 실루엣 규칙(밭 안 O / 열린 곳 X), 3000주가 3000노드가 되지 않음, 가만히 있으면 재구성 없음, 띠 갱신 분할, 아틀라스 뒤집기 거울 대칭·발이 앵커선에 |
| `tests/unit/test_hud.gd` | 숫자 서식(콤마·$24·$12.4K·$1T), **스틱**(데드존·아날로그 재조정·6개 각도 보존·클램프·손가락 소유권·취소·floating 링이 구역 안으로), 6개 화면(안전 영역 포함)에서 HUD가 화면 안·서로 안 겹침·Upgrade가 지갑 바로 아래·상단 패널이 엄지 구역 밖·**히트 영역 ≥ 44 css px**·패널 8행이 들어감, 구역별 `n / 총량`(튜토리얼 `0 / 100` → 농장 `0 / 3,000`), 튜토리얼은 지갑·Upgrade를 숨김, 패널 모달(두 번째 손가락 탭으로 열림·쥔 스틱 놓아짐·몸통 탭 삼킴·밖 탭/Esc로 닫힘·떼는 곳이 다르면 탭 아님), 리사이즈 중 유지, cancel_all, 합성 마우스 가드, 들고 있는 수 말풍선은 들고 있을 때만 |
| `tests/unit/test_main_scene.gd` | 실제 Main 씬: 시계가 프레임과 함께 감, **긴 멈춤이 되감기지 않음**(상한 + dropped 기록), 터치 탐침이 한 번만 셈 |
| 부팅 (러너 내장) | 실제 씬이 120프레임 도는 동안 로그에 오류·경고 0 |
| `tests/fixtures/bad_*.gd` | **러너의 자기 검사**: SCRIPT ERROR인데 PASS, FAIL 줄, 멈춤, 판정 없음, 엔진 ERROR — 전부 거부되어야 하고 `good_fixture`는 통과해야 한다 |

## 브라우저 (실제 HTTP, 실제 CDP 터치)

서버: `quadrillion-corn/tools/serve.sh [포트]` — `docs/`를 서빙하고 **우리 파일이 답하는지** 확인한다(포트가 점유되면 조용히 남의 404를 테스트하게 된다).
Playwright는 저장소에 넣지 않는다: `PLAYWRIGHT_DIR`(기본 `popcorn-glory/tests/e2e`의 설치본).

```
BASE=http://localhost:8861/quadrillion-corn/ node quadrillion-corn/tests/e2e/smoke.mjs
```

| 파일 | 막는 것 |
|---|---|
| `tests/e2e/smoke.mjs` | 가로 6개 크기(640×360, 844×390, 915×412, 21:9 1260×540, 1024×768, 데스크톱 1280×720)에서: 캔버스가 실제로 그려짐(옥수수 노랑·바닥 초록 색 비율), 시뮬레이션 시계가 감, 개발 빌드 표시, **터치가 손가락 위치(뷰포트 비율)에 정확히 도착**, 탭 둘 = 터치 정확히 둘(합성 마우스 이중 입력 없음), 콘솔·페이지 오류 0 |

| `tests/e2e/hud.mjs` | **실제 CDP 터치**로: 링을 오른쪽/위/37° 드래그하면 화면에서 그 방향으로 걸음(각도 ±12°), 떼면 0.00px 표류, 절반 밀기는 느림, **touchcancel·창 blur·탭 숨김**에서 스틱이 놓이고 플레이어가 멈춤, **쥔 채 리사이즈**해도 유지, 농장 HUD(지갑·Upgrade·들고 있는 수), **한 손가락으로 스틱을 쥔 채 다른 손가락으로 Upgrade 탭 → 패널 열림 → 쥔 엄지가 플레이어를 걷게 하지 않음**, 패널 밖 탭으로 닫힘, 스틱 드래그가 Upgrade 위를 지나도 안 눌림, 세로 화면(비지원)에서도 HUD가 화면 안, 데스크톱 방향키·WASD(링 없음). 뷰포트별 터치 목표 크기 표 출력 |
| `tests/e2e/world.mjs` | 6개 가로 뷰포트(640×360 · 844×390 · 915×412 · 21:9 1260×540 · 1024×768 · 1280×720): 튜토리얼 빈터가 옥수수·바닥을 그림, 식물 100개 전부 시야, 노드 수 작음, 3000주 밭에서 노드 ~300(≠3000), **사방으로 걸어도 울타리 안**·실제로 걸음·재구성 횟수·청크 생성 횟수·draw call·objects·**정상 상태 재구성 < 16ms**·Godot process p95 < 25ms(잠정), 콘솔 오류 0. 벤치마크 표와 환경을 출력하고 `evidence/step04/benchmark.json`에 저장 |
| `tests/e2e/art.mjs` | 개발 아트 장면(`window.__qc_art`): 모든 뷰포트에서 흰 상자 없음·길/옥수수/지붕 색 존재·콘솔 오류 0, **흔들림 없음**(서브픽셀 8위상에서 실루엣 에너지 cv ≤ 0.15%, nearest 대조군은 2배 이상 흔들려야 통과) |

## 아트 도구 (`tools/art/`, 설명은 `design/ART_PIPELINE.md`)

| 명령 | 하는 일 |
|---|---|
| `inventory.gd` | 해시·크기·진짜 알파 여부·셀 격자 → `art_src/inventory.json` |
| `process.gd` | 키잉·분리·정규화·패킹 → `assets/art/*` (같은 입력 → 같은 바이트) |
| `validate_cli.gd` | 실제 PNG로 게이트 검사, 위반 시 종료 코드 1 |
| `contact.gd` | 세 배경 위 접촉 시트 + 앵커·내용 상자 → `evidence/step03/` |
| `overlay.gd` | 투영 격자를 레퍼런스 위에 그려 카메라 보정 |
| `shot.mjs` | 개발 아트 장면 스크린샷(브라우저) |

## 도구

| 명령 | 하는 일 |
|---|---|
| `node tools/compare.mjs <레퍼런스> <우리 스크린샷> <출력>` | 레퍼런스와 나란히(구도 비교, 픽셀 diff 아님) |
| `node tools/screenshot.mjs [출력 폴더] [뷰포트,...]` | 지원 뷰포트별 실제 캔버스 스크린샷. 파일 이름에 `emulated`가 붙는다 — 에뮬레이션은 실기기가 아니다 |

## 아직 없는 것 (후속 단계)
스프라이트 규격 검사(Step 03) · 월드/렌더 벤치(04) · 조이스틱·HUD 검사(05) · 오디오 신호 검사(06) · 세이브·성능 예산·Foundation Gate(07).
