# CURRENT_STATE — 지금 무엇이 있는가

갱신: 2026-12-12 · Step 07* 직후 (연속 실행 승인됨 — `QA_AND_DEBUG.md` §5)

## 있는 것
- 설계 문서(VISION·CORE_LOOP·ARCHITECTURE·ART_DIRECTION·ART_PIPELINE·AUDIO_DIRECTION·PROGRESSION).
- 독립 Godot 프로젝트(Main/Sim/Defs), 엄격한 테스트 러너, 브라우저 스모크(Step 02).
- 아트 파이프라인과 처리된 아틀라스(Step 03): 캐릭터 16프레임, 옥수수 8, 소품 3, 바닥 타일 7 + placeholder 2. 개발용 아트 점검 장면(`window.__qc_art`, 개발 빌드 전용).
- 월드 렌더링·카메라·공간 기반(Step 04): 쿼터뷰 월드, 결정적 식물 배치(튜토리얼 100 / 시험용 3000), 띠 기반 깊이 정렬, 실루엣 규칙, 자동 추적 카메라, 화면 방향 이동 + 충돌. 
- 입력·HUD(Step 05): 오른쪽 아래 아날로그 조이스틱 하나(`Stick`), 통합 HUD(`Hud`: Area Corn · $ · Upgrade · 들고 있는 수), 모달 Upgrade 패널 껍데기(8스탯 데이터 바인딩, 구매 없음). 수확·줍기·판매는 아직 없음.
- 오디오·피드백(Step 06): 선언된 버스 7개, 이벤트→소리 은행(변형·쿨다운·상한·우선순위·거리), **믹스 예산(클리핑 불가)**, 브라우저 제스처 잠금, 음소거·볼륨 영속, 원본 합성 효과음 25개 + 바람 베드, 월드 반응(흔들림·바운스·비행·팝업·키·문), 예산 있는 FxLayer. 시뮬레이션 이벤트는 개발용 `window.__qc_dev`로만 만든다.
- 상태·저장(Step 07): 정수 원장(cut → drop → pick up → sell, 보존 불변식), 희소 청크 비트셋, 버전·체크섬·원자적 쓰기·`.bak` 복구·**손상은 거부하고 보관하고 알림**, 자동 저장·배경 체크포인트·2탭 Reset, 성능 예산(`perf/budgets.json`)과 soak, **Foundation Gate** 스크립트.
- Foundation Quality Pass(Step 07*): **이동 보간**(30 Hz 시뮬레이션을 화면 주기에 맞춰 부드럽게 — `Sim.prev_pos`·`render_pos(alpha)`), 보이는 널판 울타리와 **잠긴 문 하나**가 있는 튜토리얼 펜(12×12 밭 + 문 앞 3칸 마당), 가로 전용(세로 창이면 회전 카드 + 시계 정지 + 입력 해제), 데스크톱에서도 조이스틱, **디버그 창**(F3/F4/F6, `?debug=1`)과 버전 있는 `debug` 스냅샷, 프레임 trace, **fixture 브리지는 `?qa=fixture`로만**, 실제 플레이 러너(`play.mjs`)와 Playability Gate. `QA_AND_DEBUG.md`.
- 게임플레이: **없음**(수확·줍기 자동화·판매 지점·튜토리얼 문/열쇠는 Step 08~09).

## 자동화 설계 계약 (#185)
`AUTOMATION_CONTRACT.md`가 Step 05~18의 정본이다(구현 아님). 기반 호환성 검토 결과 인터페이스는 충분했고, 증거가 요구한 작은 수정 하나(드롭이 항상 도달 가능한 자리에 떨어지게 구역 안으로 한정)만 했다.

## 레퍼런스 에셋
Step 01 시점에는 `~/Workspace/download`에 이미지가 없었고, **Step 02 중에** `mouv-launcher-showcase-25/final-v12/quad-corn-01~06.png` 여섯 장이 나타났다(파일 시각 2026-12-12 04:08). 내용으로 식별해 `art_src/`로 복사했다(원본 무수정, sha256은 `art_src/inventory.json`). Step 01 보고의 "이미지 없음"은 그 시점에는 맞았고 지금은 틀렸다. 상세: `ART_PIPELINE.md`.

## 알려진 아트 문제
`ART_PIPELINE.md`의 '발견'과 '없는 것'. 요약: 한 방향뿐, 바구니가 몸에 구워짐, 풀/흙은 placeholder, 문·열쇠·울타리·도구·팝콘 기계 에셋 없음, 길 타일은 변위로 정렬한 것.

## 열린 `[질문]`
VISION.md 6개 + (Step 03) 카메라 고도: 레퍼런스에 맞춘 30°를 쓸지, '더 가파른' 각도로 갈지.
