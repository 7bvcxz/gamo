# Gamo 지금 상태

마지막 업데이트: 2026-12-31

저장소의 지금 상태만 짧게 둔다. 상태가 바뀌면 그 줄을 고치고, 무엇을 했고 어떻게 확인했는지는 각 폴더의 기록에 적는다.

## 게임

| 폴더 | 상태 | 기다리는 것 | 기록 |
|---|---|---|---|
| `motorio` | 개발 중. 공개 빌드는 1.0.45, 소스는 1.0.47(결함 수정, 배포 전) | 소유자의 결정 `gamo-33`(공개 페이지의 디버그 키)·`gamo-32`(옛 세이브의 옆·앞 먹이기). 정해졌는지는 HeyDive에서 본다 | `RELEASES.md`, `TODO.md`, `design/PROGRESS.md` |
| `quadrillion-corn` | 0.1.14 공개. 시작부터 끝까지 플레이할 수 있다 | 최종 이름, 실제 폰, 사람의 플레이 | `PROGRESS.md`, `ABOUT.md` |
| `quadrillion-corn-3d` | 0.1.19 공개(2027-01-02, Step 65의 프리뷰: 도구가 열 — 크레센트 사이드, 체인 스파크, 리터닝 디스크가 생겼다. 모든 도구의 화면은 Q. 묶음 관문이 초록인 것은 0.1.15의 커밋 `106ac32f`; 체험판: 도구는 그냥 집는다. 제목의 메뉴와 세이브 셋. 폰은 늘 가로). 1인칭 3D. Step 62(#295)까지: 떨어지고 줍는 옥수수, 손의 팝콘 셋, 로봇 둘, 먼 옥수수의 모양, 재질, 아홉 테마. **Step 66–76(#299–#306, #309–#311)이 남았고** 이제 Step마다 프리뷰를 올린다(#308, `tools/lane/preview.py`). 남은 것: 사람이 해 보고 들어 보기, 표지 올리기 | 결정 `gamo-44`–`gamo-49` | `PROGRESS.md`, `RELEASE.md` |
| `popcorn-glory` | 0.48.1 공개. 출시 후보 | 소유자의 Go/No-Go(`OWNER_REVIEW.md`) | `PROGRESS.md` |
| `windup` | 0.12.1 공개. 후보 C | 사람 플레이테스트, 확장 여부(`design/RELEASE_CANDIDATE.md`) | `PROGRESS.md` |
| `momonium` | 본 게임은 0.85.0에서 멈춤. Fun Lab(`experiments/`)의 C+·E+가 마지막 작업 | 소유자의 트랙 점수(`experiments/TRACKS.md`) | `PROGRESS.md` |
| `snowball-relay`, `bubble-wrap-empire` | 0.5.0 공개. 증분 POC | 사람의 점수(`incre-poc/SCORECARD.md`) | `incre-poc/` |
| `gunslinger`, `looproom`, `nowhere` | 멈춘 프로토타입 | 없음 | 폴더 안 |
| `motorio-twoshot` | 글만 있다 | 없음 | `GOAL.md` |

## 저장소

- **GAMO Studio**(`gamo-studio/`): 로드맵 Step 00–36을 2026-12-26에 모두 닫았다. Step 37(#307, 빠른 레인과 묶음 관문: `AGENTS.md`의 "검증의 박자", `tools/lane/`)을 닫았고 첫 묶음 관문은 Corn 3D Step 62였다. Step 38(#308, 닫음): 소유자가 승인한 게임은 Step마다 프리뷰를 올린다(`tools/lane/preview.py`). 기록은 `gamo-studio/Progress.md`, 게임별 적용은 `gamo-studio/architecture/ADOPTION.md`. 게임 폴더의 파일을 바꾸면(`game.toml`과 `ABOUT.md` 말고) 그 게임의 어댑터를 다시 확인해야 한다: 커밋한 뒤 `gstudio adapter.conformance`, `adapter.conform`.
- **글·결정·게임 정보**는 HeyDive에서 읽고 정한다(아래 두 절).
- **열린 GitHub 이슈**: `quadrillion-corn-3d`의 Step 66–76(#299–#306, #309–#311). 번호 차례로 하나씩 하고 닫는다.
- **남은 일**: 소유자가 정하면 `docs/`의 옛 사이트 쪽과 `web/vercel.json`을 지운다.

## 정리 (2026-12-28)

- `AGENTS.md`(258KB, 모든 세션이 통째로 읽던 파일)에서 교훈 313개를 `lessons/`로, Motorio 규칙을 `motorio/AGENTS.md`로 글자 그대로 옮겼다. 남은 것은 공통 규칙이다.
- 이 파일에 쌓였던 게임별 기록을 각 폴더로 옮겼다: `motorio/HISTORY.md`, `quadrillion-corn/PROGRESS.md`, `windup/PROGRESS.md`, `incre-poc/PROGRESS.md`. popcorn-glory와 GAMO Studio는 자기 기록에 더 자세한 원본이 있어 요약을 지웠다.
- 없어진 worktree에서 일하라는 안내와 끝난 'HeyDive 등록 대기'를 고쳤다.

## 문서·결정·게임 정보를 HeyDive로 (2026-12-27)

옛 사이트(`web/`)와 결정 서버(`server/`)가 하던 일을 HeyDive가 한다. 게임의 소스, 빌드, 공개 주소(`https://7bvcxz.github.io/gamo/<게임>/`)는 그대로다.

- **글**: 화면(JSX·HTML)에만 있던 글 19편이 마크다운이 됐다. 게임마다 `ABOUT.md`, Motorio는 `design/{IDENTITY,LEVEL_DESIGN,AUTOMATION,ECONOMY,GRAPHICS}.md`와 `RELEASES.md`·`TODO.md`·`DEBUG_TOOLS.md`. 옛 화면이 값 없이 "개", "칸당 1개"로 보이던 고양이 표 두 줄은 지금 게임에 있는 수치로 바꿨다.
- **게임 정보**: 공개된 게임 11개의 폴더에 `game.toml`(이름, 소개). 새 게임의 등록은 `gstudio game.register`가 이 파일과 `ABOUT.md`를 만드는 것으로 바뀌었다. 옛 사이트의 다섯 자리는 쓰지 않는다.
- **수치**: `dump_balance.gd` → `motorio/design/balance.json` → `balance_docs.py`가 문서의 52자리를 채운다.
- **그림판**: `motorio/graphic/`. 그림 도구 넷이 여기에 쓰고 `sheet.json`을 다시 묶는다. 원본 그림 둘(`cat_org_freeze`, `tile_heatstone_6`)은 옛 목록에도 없었다. `publish_art.py`를 돌리면 들어온다.
- **배포 확인**: `tools/pages/check.mjs <게임>`. 공개된 게임이 모두 온전하고 다른 게임이 바뀌지 않았는지 본다.
- **검증**: `web/`과 `server/`가 없는 사본에서 게임 11개를 처음부터 내보냈다. 새 파일은 어느 팩에도 들어가지 않는다(파일 목록과 내용이 같다). 7개는 팩이 바이트까지 같고, 4개(bubble-wrap-empire·nowhere·quadrillion-corn·snowball-relay)는 장면에 노드 번호가 저장돼 있지 않아 내보낼 때마다 해시가 다르다(전부터 그랬다). 11개와 옛 링크(지난 빌드, 이미 치운 빌드)를 Chromium에서 열어 게임까지 갔다. 게임은 하나도 다시 배포하지 않았다.

### 옛 사이트와 서버를 걷어냈다 (2026-12-28)

- **지운 것**: `web/`(Next.js 사이트와 도구), `server/`(결정 API), `deploy/`의 nginx 미러와 `publish.sh`, 옛 사이트를 보던 Studio의 `doc-groups-browser.cjs`. 도커 컨테이너 셋과 볼륨도 그날 치웠다. 결정 29건과 의견 73개는 HeyDive에 있다.
- **되찾는 법**: 태그 `before-heydive-cutover`(`80057024`). `git archive before-heydive-cutover web server deploy | tar -x -C <빈 폴더>`.
- **일부러 남긴 것**: `web/vercel.json`(옛 Vercel 프로젝트가 push마다 빌드하지 않게 한다. 그 프로젝트를 지우면 함께 지운다), `deploy/SELF_HOSTING.md`와 그림(읽을거리), `docs/`에 이미 구워진 옛 사이트의 쪽(공개 주소라 내릴지 소유자가 정한다).
- **검증**: 새로 받은 사본 셋(옛 폴더 없음)에서 게임 11개를 처음부터 내보냈다. 7개는 걷어내기 전에 만든 팩과 바이트까지 같고, 4개는 전처럼 노드 번호 때문에 해시만 다르다. 11개와 `popcorn-glory/#factory`를 Chromium에서 열어 게임까지 갔고 오류와 404가 없다. `tools/pages/check.mjs`는 11개가 온전하다고 한다. Studio 단위 시험 436개, `check.test.mjs` 13개, `balance_docs.py --check` 52자리 통과. 게임은 하나도 다시 배포하지 않았다
- **다음 작업**: 소유자가 정하면 `docs/`의 옛 사이트 쪽과 `web/vercel.json`을 지운다.
