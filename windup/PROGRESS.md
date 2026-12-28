# Windup 진행 기록 (재개 지점)

자율 개발이 끊겼을 때 여기서 다시 시작한다. GitHub 이슈("Windup Step NN")와 이 파일이 원본이며 대화 기억은 원본이 아니다.
각 step이 닫힐 때 갱신한다.

## 현재 상태

- 마지막 완료 step: 10 (#111) — 6세션 채점(개발자 + 빌드를 모르는 독립 채점자), 마찰 분류, 고침 하나(0.10.0: 힌트를 '누르는 손'으로)와
  블라인드 재검사 3번. 결과: 힌트를 타이머로 읽고 기다림 3/3 → 0/3, 첫 인형 −첫 감기 63–88초 → 50–52초, 그러나 누르고 있기는 2/3 → 1/3(손이 '클릭'으로 읽힘),
  30초 목표는 여전히 실패. `design/FUN_SCORES.md`. 사람 결과 없음(`design/HUMAN_PLAYTEST.md`)
- Step 09 (#109): 블라인드 AI 하네스 `tools/blind/`, 세션 3(+pilot), `design/BLIND_PLAYTESTS.md`
- Step 11 (#112): A/B/C 토너먼트 — 보존 빌드 `docs/windup/ref/step11/`(0.10.0), 변형마다 블라인드 3세션(순서 돌림), 독립 채점, 스크립트 입력 3분.
  결론 **검증된 승자 없음**, 다음 후보 C(낮은 확신), ITERATE. `design/TOURNAMENT.md`. **소유자 승인 대기**
- Step 12 (#113): 소유자가 C 승인(2026-11-03) → 0.12.0·0.12.1로 C를 다듬음(기본 변형 C, C 데이터 40/×1.0, 몫이 보이게, 열쇠 밖 반응, 렌더 비용).
  블라인드 재검사 두 번, 10분 플레이, 데스크톱 창. 후보 문서 `design/RELEASE_CANDIDATE.md`(점검표·판정·남은 문제·go/no-go)
- 다음 (모두 소유자 결정): 사람 플레이테스트(`design/HUMAN_PLAYTEST.md`), 확장 사다리 1칸 '다음에 깨울 인형 고르기'(`design/EXPANSION_PROPOSAL.md`) 승인 여부
- 변형: 기준·A(스프링)·B(깨어남)·C(연쇄), `?variant=a|b|c`, 고르는 페이지 `docs/windup/variants.html`(`design/VARIANTS.md`)
- 페이스: `tools/pacing_lab.gd`, 0.8.0 튜닝(첫 몫 55·첫 인형 1.8/초·둘째 160), `design/PACING.md`
- 규칙은 `src/game/atelier.gd`(순수), 수치는 `data/balance.json`만. 실제 규칙 페이스 표: `godot --headless --path windup --script res://tools/pace.gd`
- 그림 생성: OpenAI 크레딧 소진(2026-11-03 HTTP 429), TopView는 매 호출 사용자 승인 필요 → 래스터 경로는 준비만 됨(`design/ART_GUIDE.md`)
- 버전 규칙: `config/version` = `0.<step>.<재배포 횟수>` (Momonium과 같은 방식)
- 배포: 소스 커밋 → `windup/tools/deploy.sh`(공용 `deploy-web.sh` + 새 팩과 공개된 팩만 남김) → `node tools/pages/check.mjs windup` → docs 커밋 → rebase·push →
  공개 URL 확인(`WINDUP_E2E_BASE=https://7bvcxz.github.io/gamo/windup/ windup/tools/e2e.sh`)
- HeyDive 등록: 됐다. push하면 게임 목록에 저절로 들어간다(2026-12-27부터)
- 검사: `windup/tools/check.sh [--export]`(CI와 같음), 브라우저 `windup/tools/e2e.sh`
- 설계: `design/CORE_LOOP.md`(루프·시간표·가설·계측·제외·MVP 끝), `design/PLAYTEST_3MIN.md`(3분 측정과 4×5 평가표)

## 작업 방식

1. 이슈 본문을 읽는다(`gh issue view <n> --repo 7bvcxz/gamo --json title,body,updatedAt`). 닫기 직전에 `updatedAt`을 다시 본다.
2. 이 게임은 `windup/` 안에만 둔다. 다른 게임을 건드리지 않는다. 루트 `Progress.md`의 상태 줄만 예외.
3. 저장소의 체크아웃에서 `main`으로 일한다. worktree는 만들지 않는다(전에 쓰던 `windup-work`는 없어졌다).
4. 이슈에 한국어 완료 댓글(상태·변경·테스트·플레이 증거·커밋·남은 문제) → 수락 기준을 실제로 확인했을 때만 닫는다.

## Step 기록

| step | 이슈 | 내용 | 커밋 |
|---|---|---|---|
| 01 | #94 | 핵심 루프·3분 명세 | `a57c3120` |
| 02 | #95 | 프로젝트·시계·계측·브리지·검사·CI·Web·사이트 등록 (0.2.0) | `80b94b0d` `a42e3a5d` `a9ccda72` |
| 03 | #96 | SVG 그림·인형 리그·그림 가이드·래스터 경로(차단) (0.3.0) | `00529de0` `f973d800` `42687b46` |
| 04 | #97 | 규칙·감기·인형 12·도우미·빛·소리·저장·다시 시작·3분 실제 플레이 (0.4.0) | `a78b623d` `7768abc0` |
| 05 | #102 | 손맛·톱니·방 소품·오르골·접근성, 블라인드 AI 순서 맞히기 (0.5.0) | `3b23db41` `c48804ad` |
| V2 | 01–05 | 이슈에 붙은 V2 절 따라잡기(첫 3분 스토리보드·흔들림/번쩍임 제거·성격·도우미 줄) (0.5.1) | `2fda2062` `5bf6e41b` `12e4a688` |
| 06 | #103 | 같은 규칙 위의 세 변형 A·B·C와 고르는 페이지 (0.6.0) | `91295099` |
| 07 | #104 | 실제 시뮬레이션 정확성 행렬, 결함 셋 수정(멈춤 중 클릭·열쇠 스프링 폭주·깨진 저장 로그) (0.7.0) | `106ce1bc` |
| 08 | #105 | 페이스 실험실과 데이터만의 튜닝, 말 없는 누르고 있기 힌트 (0.8.0) | `a743bba3` |
| 09 | #109 | 블라인드 AI 플레이 하네스·격리 검사·세션 3(+pilot) | `731ea2b8` |
| 10 | #111 | 채점·마찰 분류·힌트를 누르는 손으로(0.10.0)·블라인드 재검사 3 | `901fb212` `ffde8165` |
| 11 | #112 | A/B/C 토너먼트(보존 빌드, 변형마다 블라인드 3, 독립 채점), 승자 없음·C 후보·승인 요청 | `6d6fd505` `c49ea3fa` |
| 12 | #113 | 제안서(`f0455b20`) → 승인 → C 다듬기 0.12.0(`a5007801`)·0.12.1(`6d8dddd5`) + 후보 문서 | (보고 커밋은 다음) |

# 단계별 요약

저장소 루트의 `Progress.md`에 있던 것을 2026-12-28에 글자 그대로 옮겼다.

## windup — 태엽 공방 (2026-11-03~)

GitHub 이슈 "Windup Step NN"(#94~)으로 진행하는 새 게임. 잊힌 양복점 공방에서 태엽을 감아 인형을 깨우고 공방을 살린다.
행동 하나(감기)·통화 하나(태엽 힘)·자라는 것 하나(공방). 진행 기록과 재개 지점은 `windup/PROGRESS.md`,
설계는 `windup/design/CORE_LOOP.md`·`PLAYTEST_3MIN.md`.

- Step 01 (#94): 핵심 루프·시간표(0–10/30/60/180초)·초기 수치 가설·계측 사건·4×5 평가표·제외 목록·MVP 끝. 게임 코드 없음.
- Step 02 (#95, 0.2.0): 루트의 독립 Godot 프로젝트 `windup/`(1280×720 PC 우선), 게임 시계(포커스·숨김 시 멈춤, 오프라인 진행 없음),
  계측(`{t, ev}` JSON 줄), 주소 옵션(`?fresh` `?seed` `?variant` `?dev`), `window.windup` 브리지, 검사 `windup/tools/check.sh`·`smoke.sh`·`e2e.sh`,
  CI `.github/workflows/windup.yml`, Web 배포 `docs/windup/`, 사이트 네 곳과 `/windup/doc/`. HeyDive 등록은 사용자 승인 대기.
- Step 03 (#96, 0.3.0): 그림 — 손으로 쓴 SVG(잠든 공방 배경·놋쇠 열쇠·인형 부품)와 인형 깨어남 컷아웃 리그(`DollRig`, 1.6초),
  그림이 없으면 도형으로 대체. 도구 조사와 방향은 `windup/design/ART_GUIDE.md`. 이미지 생성은 OpenAI 크레딧 소진으로 막혀 래스터 경로는 준비만.
- Step 04 (#97, 0.4.0): 플레이 가능한 첫 3분 — 규칙(`Atelier`, 데이터 `data/balance.json`), 누르고 있기·상한, 인형 12명의 자동 깨어남과
  도우미, 단계별 빛, 합성 효과음, 저장·두 번 눌러 다시 시작·포커스 잃으면 멈춤, 브라우저 실제 3분 플레이 기록(`windup/evidence/step04/`).
- Step 05 (#102, 0.5.0): 같은 규칙, 더 만족스럽게 — 도는 톱니 열차, 스프링 열쇠·래칫, 열쇠와 다음 인형을 잇는 실, 떨림·불꽃, 단계에 답하는 방
  (재봉틀·재킷·시계), 자라는 오르골, 소리·동작 아이콘. 같은 시점 before/after와 숫자를 가린 블라인드 AI 순서 맞히기(`windup/evidence/step05/`).
- Step 06 (#103, 0.6.0): 같은 규칙과 데이터 위의 세 변형 — A 스프링(감은 힘을 모았다 놓음), B 깨어남(느리고 큰 연출), C 연쇄(깨어난 인형이 다음을 걷어참).
  `?variant=a|b|c`, 고르는 페이지 `docs/windup/variants.html`, 설계 `windup/design/VARIANTS.md`.
- Step 07 (#104, 0.7.0): 정확성 행렬(3/10/30/60분 × 변형, 회계, 멈춤, 깨진 저장, 노드 증가, 긴 프레임) — 고친 결함: 멈춘 동안의 클릭이 힘을 더함,
  긴 프레임에 열쇠 스프링이 폭주, 깨진 저장이 엔진 오류를 찍음. `windup/TESTS.md`(기능별), `windup/tools/verify.sh`.
- Step 08 (#105, 0.8.0): 페이스 실험실(`windup/tools/pacing_lab.gd`, 실제 규칙 × 프로필 6 × 시드) → 첫 몫 75→55·첫 인형 1.0→1.8/초·둘째 170→160,
  느리게 누르는 사람에게 20초 뒤 말 없는 '누르고 있기' 힌트. 표와 남은 실패 모양은 `windup/design/PACING.md`.
- Step 09 (#109): 블라인드 AI 플레이 — 격리된 `claude -p`(샌드박스·safe mode·조작 CLI와 스크린샷만)가 공개 0.8.0을 처음부터 3분 이상 세 번(+pilot).
  하네스 `windup/tools/blind/`, 격리 검사(밖을 읽는 시도 7/7 거부), 보고 `windup/design/BLIND_PLAYTESTS.md`, 증거 `windup/evidence/step09/`.
  첫 인형 78–100초(목표 30초), 힌트 고리를 타이머로 읽음 4/4. 사람 플레이테스트 결과 없음.
- Step 10 (#111, 0.10.0): 4×5 평가표로 6세션 채점(개발자 + 빌드를 모르는 독립 채점자 `windup/tools/blind/rate_sessions.sh`), 마찰 분류,
  고침 하나(힌트를 '열쇠를 누른 채 머무는 손'으로)와 블라인드 재검사 3번: 기다림 3/3 → 0/3, 첫 인형 빨라짐, 누르고 있기는 배우지 못함(2/3 → 1/3).
  보고 `windup/design/FUN_SCORES.md`, 증거 `windup/evidence/step10/`. 사람 결과 없음.
- Step 11 (#112): A/B/C 토너먼트 — 0.10.0을 `docs/windup/ref/step11/`에 보존, 변형마다 블라인드 AI 3세션(순서 돌림), 빌드를 모르는 독립 채점,
  같은 입력 스크립트 3분. **검증된 승자 없음**, 다음 후보 C(낮은 확신), ITERATE, 소유자 승인 요청. `windup/design/TOURNAMENT.md`.
- Step 12 (#113, 0.12.1): 소유자가 C 승인 → 주소의 기본을 C로, C 데이터(첫 인형 40, 힘 ×1.0), 몫이 숫자에서 인형으로 흘러가게, 열쇠 밖 클릭 반응, 빛 일괄 그리기(렌더 호출 ≤146).
  블라인드 재검사(첫 인형 54–73 → 41–49초, '갑자기 줄었다' 3/3 → 0/3, '클릭해도 아무 일 없다'는 3/3 그대로), 10분 플레이, 데스크톱 창.
  후보 문서 `windup/design/RELEASE_CANDIDATE.md`, 확장 사다리 `EXPANSION_PROPOSAL.md`(승인 전 미구현).
