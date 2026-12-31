# Gamo 공동 작업 규칙

이 저장소는 여러 Godot 게임을 한곳에서 관리한다. 각 게임은 루트 바로 아래의 독립 폴더이며, `project.godot`와 Web export preset을 포함해야 한다.

이 파일이 공동 작업 규칙의 단일 원본이다. Codex는 이 파일을, Claude Code는 `CLAUDE.md`를 자동으로 읽으며 `CLAUDE.md`는 `@AGENTS.md` import로 이 내용을 그대로 가져온다. 규칙을 바꿀 때는 이 파일만 편집하고 `CLAUDE.md`에 본문을 복사하지 않는다.

## 작업 원칙

- **글로 설명하지 않는다.** 2026-08-19에 정한 방침이다. 목표는 문장을 읽지 않고도 직감으로 알 수 있게 만드는 것이고, 안내 문구는 그것이 실패했을 때의 대비책이지 기본값이 아니다. 새 기능을 만들 때 첫 질문은 "무슨 문구를 띄울까"가 아니라 "문구 없이 알 수 있게 하려면 무엇을 그려야 하나"다. 화면에 이미 그려진 것을 설명하는 줄(창 제목의 조작법, 가구 이름 캡션 같은)은 넣지 않는다.
- 그래도 막히는 사람은 있다. **20초 이상 헤매면 그때 추가 안내를 준다** — 시간이 지나야 나오고, 필요 없으면 끝까지 나오지 않는 것이 이 방침의 핵심이다. (현재 `KEY_PROMPTS`는 시간이 아니라 상태로 뜬다. 시간 기반으로 옮기는 것은 아직 하지 않았다.)

- 작업을 시작하기 전에 이 파일과 루트의 `Progress.md`(저장소의 지금 상태)를 확인하고, 만질 게임 폴더의 진행 기록을 읽는다.
- **`motorio`를 만지기 전에는 `motorio/AGENTS.md`를 읽는다.** 블록 특성, 격자, 설비 포트, 버전과 릴리스 노트의 규칙이 거기에 있다. Claude Code는 그 폴더의 파일을 열 때 저절로 읽지만 Codex는 루트에서 시작하면 읽지 않는다.
- **하려는 일에 맞는 `lessons/`의 파일을 먼저 훑는다.** 이 저장소가 이미 겪은 실수가 주제별로 있다(아래 "실수와 교훈").
- **저장소의 마크다운은 HeyDive에서 읽는다**(소유자만). `main`에 올라온 `.md`를 10분마다 읽어 가므로 따로 올리거나 빌드할 것이 없고, 파일을 추가하면 목록에 저절로 나타난다. 다른 곳에 옮겨 적지 않는다 — 옮겨 적은 사본은 반드시 낡는다. 소유자가 HeyDive에서 글을 고치면 그 글이 저장소의 것보다 먼저 보이므로, 설계 문서를 고치기 전에 `heydive docs --state edited`로 확인하고 `heydive doc gamo/<경로> > <경로>.md`로 가져온다.
- **의사결정은 HeyDive에 남긴다.** 무엇이 정해졌고 무엇이 열려 있는지, 거기까지 오간 의견이 모두 거기에 모인다. 이 저장소에서 `heydive` 명령으로 읽고 적는다: `heydive decisions --all --game motorio`(거르기 `--status` `--category` `--find`), `heydive decision gamo-18`, `heydive propose "정할 것" --proposal "권하는 방법" --why "배경" --game motorio --category ux`. AI는 권하고 의견을 달 뿐이고 **정하는 것은 소유자**다. 옛 번호 18은 `gamo-18`이다. 종료 코드 4면 아직 이어져 있지 않은 것이다: `heydive connect`가 내는 링크를 소유자에게 전한다. 허락할 때 "Gamo의 결정과 문서도 열어 주기"를 켜야 이 저장소의 결정이 보인다.
- 사용자와 결정이 오간 대화는 그때그때 해당 결정에 `heydive comment gamo-18 "…"`로 남긴다. 저장소에 결정의 사본(스냅샷)을 만들지 않는다.
- 설계 문서를 `docs/`에 두지 않는다. `docs/`는 GitHub Pages가 누구에게나 보여 주는 게임 빌드 자리다.
- 설계 문서의 각 항목은 `[확정]`·`[초안]`·`[질문]` 상태를 갖는다. `[질문]`으로 표시된 항목은 사용자 결정 없이 임의로 구현하지 않는다.
- 기능 작업이 끝날 때마다 완료 내용, 검증 방법, 다음 작업을 **그 게임 폴더의 기록**에 적는다(`PROGRESS.md`, Motorio는 `RELEASES.md`·`TODO.md`, Studio는 `gamo-studio/Progress.md`). 루트 `Progress.md`에는 저장소의 지금 상태만 짧게 두고, 상태가 바뀌면 그 줄을 고친다. 지난 기록을 쌓지 않는다.
- **Step 이슈의 보고에 걸린 시간을 적는다**(소유자, 2026-12-31). 이슈를 닫기 전에 `python3 -I tools/steps/took.py --since <시작한 때, UTC>`를 저장소 루트에서 돌리고, 나온 표(생각·쓰기, 규칙·화면·브라우저 시험, 관문, 기다리기 …)를 그 이슈의 보고에 "걸린 시간"으로 넣는다. 시작한 때는 앞 Step의 이슈를 닫은 때다. 다른 Step의 준비가 섞였으면 그렇다고 한 줄 적는다. Claude Code의 세션 기록을 읽는 도구라 Codex에서는 손으로 잰 시간을 적는다.
- 게임 문서는 그 게임 폴더의 마크다운이다. 저장소 수준의 글은 루트에 둔다.
- 작업 중 실제로 발생한 실수나 재발 가능성이 있는 함정을 발견하면 `lessons/`의 맞는 파일 맨 위에 원인과 예방책을 추가한다. 이 파일에는 적지 않는다.
- **게임을 가리지 않고 재사용할 결함·품질 개선이면 공유 QA에도 올린다.** 공유 QA 문서는 `qa-docs/`, GAMO Studio 문서는 `gamo-studio/doc/`의 Markdown이다. 절차(중복 확인, 결함 카탈로그 `gamo-studio/architecture/audit/defect-history.md`의 다음 H-번호, 되돌리면 실패하는 회귀 검사, 상태 표기)는 `qa-docs/02-lessons.md`에 있다. Studio의 명령이나 능력이 바뀌면 `gamo-studio/doc/`의 해당 페이지도 함께 고친다. 저장소가 공개이므로 로컬 경로·비밀·개인 저장 파일을 올리지 않는다.
- 기존 사용자의 변경은 덮어쓰거나 되돌리지 않는다.
- Godot 프로젝트는 가능하면 외부 에셋 없이도 처음 clone한 상태에서 실행되어야 한다.
- 완료 전 `godot --headless --path <게임 폴더> --editor --quit`로 로드 오류를 확인하고, 가능하면 Web export도 검증한다.
- Web 배포 로더나 runner를 변경하면 정적 검사만으로 완료하지 않는다. 실제 브라우저에서 공개 또는 로컬 HTTP URL을 열어 Godot 캔버스가 초기화되고 오류 화면이 없으며 게임 프레임이 실행되는지 자동 브라우저 테스트로 확인한다.
- 기능 작업은 관련 자동 테스트와 실제 실행 검증이 모두 통과하기 전에는 완료로 보고하거나 push하지 않는다. 실행 환경을 준비할 수 없다면 완료라고 하지 말고 차단 상태와 필요한 검증을 보고한다.
- 새 게임은 폴더를 손으로 만들지 않고 GAMO Studio의 템플릿으로 시작한다(`gstudio game.init`, 순서는 `gamo-studio/doc/15-new-game.md`). 소유자가 승인하기 전의 실험은 push하지 않는다. 아래의 '새 게임을 추가하면'은 승인된 게임을 `main`에 올리는 때를 말하고, 그때 넣을 `game.toml`과 `ABOUT.md`는 `gstudio game.register`가 만든다.
- **게임의 이름과 소개는 그 게임 폴더의 `game.toml`에 적는다.** 새 게임이면 같은 커밋에 넣는다. HeyDive의 게임 화면이 이것을 읽는다. 모르는 게임이 없게 하는 목록은 따로 없다 — `docs/<게임>/version.json`이 있으면 공개된 게임이다.

  ```toml
  name = "Paper Boat"
  blurb = "물을 누르면 배가 갑니다."      # 한두 문장
  open = "#factory"                     # 없어도 된다: 처음 여는 자리
  timeline = "design/VERTICAL_SLICE.md" # 없어도 된다: 시간표가 있는 문서

  [[pages]]                             # 없어도 된다: 게임 옆의 다른 화면. docs/<게임>/의 .html은 저절로 나온다
  href = "#stand"
  label = "가게부터"
  ```

- 게임마다 `ABOUT.md`를 둔다. 프로토타입이면 무엇을 확인하려는 게임인지와 그 답을 적는다.
- 배포를 push하면 HeyDive의 게임 목록에는 10분 안에 `Hold`(소유자만 보임)로 저절로 들어간다. 손으로 등록하지 않는다 — 같은 게임이 둘이 된다. 누구에게 보일지와 태그는 소유자가 HeyDive에서 정한다.
- 완료된 변경은 관련 파일만 커밋하고 `main` 브랜치를 원격에 push한다.
- minor 또는 major 버전은 사용자가 명시적으로 요청할 때만 올린다. 사용자 요청 없이 patch 증가를 minor/major 증가로 대체하지 않는다.

## 배포

- `./deploy-web.sh <게임명>`은 게임을 `docs/<게임명>/`에 Web export한다. 자기 `tools/deploy.sh`가 있는 게임은 그것을 쓴다. 이름 없이 부르면 모든 게임을 내보내므로 늘 이름을 붙인다.
- **배포한 뒤, 커밋하기 전에 `node tools/pages/check.mjs <게임명>`을 돌린다.** 공개된 모든 게임의 팩·엔진·페이지가 이름대로 있는지 보고, 이번에 배포한 게임 말고 다른 것이 바뀌거나 지워졌으면 실패한다. 게임을 삼킨 빌드가 두 번 조용히 커밋됐다.
- `docs/`에 남길 것을 손으로 적은 목록으로 두지 않는다. **저장소 루트에서 `project.godot`이 있는 디렉터리**로 유도한다(`tools/pages/kept-dirs.mjs`) — `deploy-web.sh`가 게임이라고 부르는 것과 같은 기준이라 둘이 어긋날 수 없다. 손으로 적던 시절 이 목록이 `sprite-ref`·`engine`·`gunslinger`를 차례로 삼켰다.
- **웹사이트와 서버를 이 저장소에 다시 만들지 않는다.** 옛 사이트(`web/`), 결정 서버(`server/`, 포트 8790), nginx 미러(`deploy/`)는 하던 일을 HeyDive로 옮기고 2026-12-28에 걷어냈다. 마지막 모습은 태그 `before-heydive-cutover`에 있다(`git archive before-heydive-cutover web server deploy | tar -x -C <빈 폴더>`). `lessons/`에서 그 폴더들을 부르는 줄은 그때의 기록이다.
- `web/vercel.json` 하나는 일부러 남겼다. 옛 Vercel 프로젝트가 push마다 없는 폴더를 빌드하다 실패하지 않게 건너뛰게 한다. 그 프로젝트를 지우면 함께 지운다.
- `docs/`에 남은 옛 사이트의 쪽(`docs/index.html`, `docs/doc/`, `docs/<게임>/doc/`, `docs/motorio/{decisions,graphic}/`, `docs/_next/`)은 마지막으로 구운 그대로다. 다시 굽는 도구는 없고, 고치지 않는다.
- 게임 폴더 안에 중첩된 Godot 프로젝트(`momonium/experiments/`, Fun Lab)는 그 게임의 곁가지이며 `docs/<게임>-<폴더>/`(`docs/momonium-experiments/`)에 자기 `tools/deploy.sh`로 배포한다. `deploy-web.sh`는 루트의 게임만 다루고, `tools/pages/`는 그 폴더도 게임으로 본다. Godot은 다른 `project.godot`이 있는 폴더를 건너뛰므로 게임 export에는 들어가지 않는다.
- GitHub Pages는 `main` 브랜치의 `docs/`를 서비스한다.
- 새 게임을 추가할 때 `export_presets.cfg`의 Web preset을 반드시 포함한다.
- **게임 파일은 GitHub Pages가 내주고, 게임을 여는 주소는 heydive.in에 등록된 것을 쓴다**(소유자, 2026-12-28). 게임의 자리는 `https://www.heydive.in/game/gamo/<게임명>`(소유자만 보임), 목록은 `https://www.heydive.in/game`(로그인)이며 push하면 저절로 등록된다. 소유자에게 보고할 때는 이 주소를 먼저 적는다.
- 등록된 주소가 여는 빌드는 `https://7bvcxz.github.io/gamo/<게임명>/`이고 로그인 없이 누구에게나 열린다. 이 주소는 옮기지 않는다. 플레이어의 저장이 `7bvcxz.github.io`에 묶여 있어 주소가 바뀌면 사라진다.
- Web export 후 `deploy-web.sh`가 엔진/PCK/게임 HTML에 내용 해시를 붙인다. 고정 `index.html`에는 배포 시점의 PCK 이름·크기가 직접 기록되고, 추가 요청 없이 즉시 runner로 넘긴다. runner는 PCK를 Pages → raw.githubusercontent → 같은 디렉터리의 `version.json` → 자기 빌드의 mainPack 순으로 해결한다. 생성된 해시 파일명, manifest, 로더, runner를 수동으로 되돌리지 않는다.
- **게임 로딩 경로에 `api.github.com`을 쓰지 않는다.** 비인증 GitHub API는 IP당 시간당 60회이고, 모바일 캐리어 NAT처럼 IP를 공유하면 쉽게 소진되며, 소진되면 403이라 게임이 아예 열리지 않는다. Pages CDN의 10분 캐시로 인한 지연은 플레이어에게 보이지 않지만, 열리지 않는 게임은 보인다. 최신 빌드를 즉시 확인해야 하면 API가 아니라 해시가 붙은 `game-*.html`을 직접 연다.
- runner는 쿼리스트링을 상수로 읽은 직후 `history.replaceState`로 주소를 게임 디렉터리(`/gamo/<게임명>/`)로 되돌린다. 플레이어와 HeyDive `embedUrl`이 항상 같은 주소를 쓰게 하기 위한 것이며, index와 runner가 같은 디렉터리에 있으므로 상대 경로 해석은 바뀌지 않는다. runner 위치를 다른 디렉터리로 옮기면 이 처리를 함께 재검토한다.

## 실수와 교훈

2026-07-20부터 적어 온 교훈 전부가 `lessons/`에 주제별로 있다. 코드와 문서의 "AGENTS.md 2026-08-09 교훈" 같은 말은 이제 그 파일들을 가리킨다. 날짜로 찾는다: `grep -rn "2026-08-09" lessons/`.

| 하려는 일 | 읽을 파일 |
|---|---|
| 테스트, 브라우저 하네스, 캡처, 봇, 성능 측정 | `lessons/testing.md` |
| GDScript, 그리기, 셰이더, 입력, 물리, 글꼴, UI 배치 | `lessons/godot.md` |
| Web export, 로더, Pages, 캐시, 브라우저의 소리와 메모리 | `lessons/web.md` |
| 시뮬레이션, 저장, 해금, 밸런스, 창과 조작의 규칙 | `lessons/gameplay.md` |
| 스프라이트, 타일, 이미지와 영상 생성, 색 | `lessons/art.md` |
| 셸, 프로세스, git, 일괄 치환, 보고 | `lessons/workflow.md` |

적어 두고도 되풀이한 것들이다. 어떤 일을 하든 지킨다.

- **프로세스는 PID로 끈다.** `pkill -f '패턴'`은 자기 셸을 네 번 죽였다. `pgrep`로 읽는 호출과 `kill <pid>`를 하는 호출을 나누고, 남의 프로세스가 아닌지 작업 폴더를 본다.
- **경로는 저장소 루트 기준 절대 경로로 쓴다.** `cd`는 다음 호출까지 남는다.
- **게임을 띄우는 모든 명령에 임시 `XDG_DATA_HOME`을 준다**(`--import`와 테스트도). 안 주면 실제 저장 폴더를 건드린다. `XDG_CACHE_HOME`까지 돌리면 `PLAYWRIGHT_BROWSERS_PATH`를 실제 캐시로 준다.
- **PASS여도 출력에 `SCRIPT ERROR`가 있으면 실패다.** Godot은 스크립트 오류에도 종료 코드 0을 낸다.
- **새 검사는 고장 난 빌드에서 실패하는 것을 먼저 본다.** 측정과 검토를 말하는 문장은 그 결과가 생긴 뒤에 쓴다.
- **그림, 셰이더, 화면을 바꿨으면 렌더된 화면을 눈으로 본다.** 헤드리스는 그리지 않는다.
- **게임 폴더 안에 게임이 쓰지 않는 파일 묶음을 두면 `.gdignore`를 함께 둔다.** 안 두면 팩에 들어간다.
- **`load(...).instantiate()`와 동적 값은 타입을 적는다.** `:=`는 파싱에 실패한다.
- **`set_process(false)`는 `add_child` 뒤에 부른다.** 먼저 부르면 Godot이 다시 켠다.
- **치환 스크립트는 `assert s.count(old) == 1`부터 쓴다.** 매치가 없어도 조용히 성공한다.
- **세계 생성을 바꾸면 `SAVE_SCHEMA`를 올린다.** 저장된 땅이 바뀐다.
