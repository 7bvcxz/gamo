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
| `tests/e2e/smoke.mjs` | 가로 5개 크기(640×360, 844×390, 915×412, 1024×768, 데스크톱 1280×720)에서: 캔버스가 실제로 그려짐(중앙 마커 픽셀), 시뮬레이션 시계가 감, 개발 빌드 표시, **터치가 손가락 위치(뷰포트 비율)에 정확히 도착**, 탭 둘 = 터치 정확히 둘(합성 마우스 이중 입력 없음), 콘솔·페이지 오류 0 |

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
| `node tools/screenshot.mjs [출력 폴더] [뷰포트,...]` | 지원 뷰포트별 실제 캔버스 스크린샷. 파일 이름에 `emulated`가 붙는다 — 에뮬레이션은 실기기가 아니다 |

## 아직 없는 것 (후속 단계)
스프라이트 규격 검사(Step 03) · 월드/렌더 벤치(04) · 조이스틱·HUD 검사(05) · 오디오 신호 검사(06) · 세이브·성능 예산·Foundation Gate(07).
