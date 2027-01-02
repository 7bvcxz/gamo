---
order: 150
label: New Game
id: new-game
---
# 새 게임 시작하기

새 게임은 템플릿에서 시작한다. 폴더를 손으로 만들지 않는다. 템플릿이 주는 것은 장르가 아니라 **규칙과 화면이 갈라진 뼈대**와, 처음부터 붙어 있는 시계·체크포인트·검사다.

> 이 페이지는 순서만 적는다. 명령의 정확한 입력은 [명령 레퍼런스](04-commands.md)가, 저장소의 공동 규칙은 루트 `AGENTS.md`가 원본이다.

## 1. 만들기

```bash
cd gamo-studio
./bootstrap.sh                                   # 처음 한 번: 도구를 갖추고 이 컴퓨터를 점검한다
node bin/gstudio daemon.start                    # 세션은 데몬 안에서 산다
node bin/gstudio workspace.inventory             # 맨 끝의 inventory_sha256이 다음 줄의 revision이다
node bin/gstudio game.init --id paper-boat --name "Paper Boat" --blurb "물을 누르면 배가 간다." \
     --expected-revision <sha256> --allow authoring --dry-run      # 무엇을 쓸지 먼저 본다. --dry-run을 떼면 쓴다
```

- 게임은 `paper-boat/`에, 어댑터는 `gamo-studio/adapters/paper-boat/`에 생긴다. 다른 곳에는 아무것도 쓰지 않는다. 커밋·배포·등록도 하지 않는다.
- 이미 있는 폴더, 지운 게임의 배포(`docs/<id>`), 같은 이름의 게임이 있으면 거절한다. 이름이 같은 두 게임은 플레이어의 저장 폴더를 함께 쓰게 되기 때문이다.

커밋한 다음 살아 있는 세션으로 한 번 확인한다. **세션은 커밋된 것으로 시작한다** — 커밋하지 않은 변경은 세션에 없다(보려면 `session.start --include-dirty`).

```bash
godot --headless --path ../paper-boat --import                     # 엔진의 캐시를 만든다. .godot/은 커밋되지 않는다
git add ../paper-boat adapters/paper-boat && git commit -m "paper-boat: 템플릿에서"
node bin/gstudio adapter.conformance --project paper-boat          # 정적 검사. manifest_sha256을 적어 둔다
node bin/gstudio adapter.conform --project paper-boat --expected-revision <manifest_sha256> --allow authoring
git commit adapters/paper-boat -m "paper-boat: 살아 있는 세션을 봤다"   # 확인한 게임이 studio.json에 적힌다
node bin/gstudio game.doctor --game paper-boat                     # 갖춘 것과 빠진 것
```

### 돌려 보기

```bash
godot --path ../paper-boat                                          # 플레이어처럼 해 본다. 저장은 진짜 저장 폴더에 남는다
node bin/gstudio session.start --project paper-boat --mode step     # Studio의 세션. 아래 <session>이 여기서 나온다
node bin/gstudio time.advance <session> --ticks 60                  # 1초. 틱은 정확히 그만큼만 간다
node bin/gstudio input.gesture <session> --device touch --x 360 --y 640
node bin/gstudio time.advance <session> --ticks 30
node bin/gstudio state.get <session> --select points                # 무엇이 바뀌었나
node bin/gstudio entity.list <session>                              # 만질 수 있는 것과 그 자리
node bin/gstudio snapshot.save <session> --name here
node bin/gstudio session.stop <session>
node bin/gstudio snapshot.restore --project paper-boat --name here  # 새 세션이 그 자리에서 이어진다
```

- **그림을 보려면** `session.start`에 `--runtime native-rendered`를 붙이고 `capture.frame <session>`을 부른다.
- **기록하고 다시 돌리기**: 새 세션에서 `replay.record.start <session> --name first`, 플레이, `replay.record.stop <session>`. 그다음 `replay.play --project paper-boat --name first --speed 20`이 같은 결과인지 말해 준다.
- **눈으로 보며 하려면** `node bin/gstudio-editor`가 출력하는 주소를 연다. 버튼은 같은 명령을 부른다. → [에디터](09-editor-mcp.md)

## 2. 재미부터

`paper-boat/FUN_FIRST.md`의 세 문장을 채운다. 비어 있으면 `game.doctor`가 계속 `unfinished`라고 말한다. 순서는 이렇다.

1. **한 문장.** 하는 일, 일어나는 일, 다시 하고 싶은 이유.
2. **30초 시제품.** 첫 입력에서 1초 안에 반응하고, 거절도 그림으로 보이고, 열한 번째가 열 번째와 다르다.
3. **사람이 해 본다.** 자동 실행은 재미를 재지 않는다. 해 본 사람의 기록만 표에 적는다.
4. **하나만 바꾼다.** 세 번 바꿔도 스스로 계속하지 않으면 닫고 배운 것을 남긴다.

### 최소 기능 점검표

기능을 더하기 전에 이것이 먼저 된다. 템플릿은 전부 된 채로 시작하므로, 깨뜨리지 않는 것이 일이다.

| 되어야 하는 것 | 어떻게 확인하나 |
|---|---|
| 손가락·마우스·키가 같은 일을 하고, 한 번 누르면 한 번 일어난다 | `scenario.run --project <id> --id first-minute` |
| 규칙이 시간을 틱으로만 센다 | `adapter.conformance` |
| 같은 입력이면 어떤 속도에서도 같은 게임이다 | `timescale.run --project <id> --suite <id>-matrix --allow fixture` |
| 저장하고 다시 열면, 멈춘 곳에서 이어진다 | `tests/test_rules.gd`, `snapshot.save`와 `snapshot.restore` |
| 플레이어가 보는 화면이 1280×720과 720×1280에서 다 보인다 | `capture.frame` |
| 빌드가 혼자 선다 | `build.export`, `build.verify` |

## 3. 늘리기: 데이터가 먼저, 코드는 나중

만질 수 있는 것은 `data/rules.json`의 한 줄이다. 줄을 하나 더하면 새 것이 생기고, 어댑터는 고칠 것이 없다(엔티티·상태·이벤트가 데이터에서 나온다).

```bash
node bin/gstudio content.get --project paper-boat --file rules                      # 지금의 데이터와 revision
node bin/gstudio content.plan --project paper-boat --json '{"changes":[{"file":"rules","path":"/things/-","op":"add","value":{"id":"bell","x":360,"y":1000,"radius":80,"rest_ticks":60,"gives":10,"every":3,"bonus":20,"opens_at":4}}]}'
                                                                                    # 바뀌는 것과 검사 결과. 쓰지 않는다
node bin/gstudio content.apply --project paper-boat --expected-revision <revision> --reason "두 번째 것" --allow authoring --json '{"changes":[…]}'
                                                                                    # 쓰고, 되돌릴 수 있게 남긴다(content.revert)
```

규칙 자체가 새로우면 `src/rules.gd`에 변수와 줄을 더한다. 그때 함께 하는 일:

- **저장에 넣는다.** `rules.gd`의 `SAVED`에 변수 이름을 더한다. 그것으로 저장도 읽기도 되고, 그 변수가 없던 옛 저장은 새 게임의 값으로 시작한다. 빠뜨리면 `tests/test_rules.gd`가 그 이름을 댄다. 수·글·목록·표·벡터·색 모두 그대로 돌아온다. 데이터의 물건마다 한 줄씩 있는 표라면 `DATA_ROWS`에도 적는다. 그래야 데이터에 새로 생긴 물건의 줄이 옛 저장에도 생긴다. 적지 않은 표는 저장된 그대로 돌아온다. `save.gd`의 `SCHEMA`는 **옛 값의 뜻이 달라질 때만** 올린다. 올리면 플레이어의 옛 저장은 옆에 남고 새 게임이 시작된다.
- **씬 밖에 두지 않는다.** 오토로드, `static var`, 플레이 중에 바뀌는 `.tres`(Resource)는 체크포인트가 보지 못한다. 꼭 필요하면 어댑터의 `_state()`에 그 노드를 더하고(`studio.json`의 `seams`에 `node:/root/<이름>`도), 어떻게 했는지 또는 왜 괜찮은지를 `persistence.outside`에 적는다. 적기 전에는 `adapter.conformance`가 이름을 대며 실패한다. **플레이어의 저장에도 있는지는 따로 묻는다** — 이 검사는 체크포인트만 본다. 플레이 중에 `.new()`로 만들어 규칙의 변수에 담은 Resource는 체크포인트에 함께 들어간다. 그때는 `how`를 `scene`이라고 적는다.
- **어댑터에 이름을 준다.** 시험이 물을 값이면 `adapter.gd`의 `project()`와 `studio.json`의 `projection.fields`에 **함께** 넣는다. 한쪽만 넣으면 `state.get`이 거절한다. 넣지 않아도 `rest`의 요약에는 들어 있어 달라지면 드러난다.
- **함수를 분류한다.** 새 함수는 `studio.json`의 `frame_loop_inventory`에 한 줄. 빠지면 `adapter.conformance`가 이름을 댄다.
- **요구를 먼저 적는다.** `qa/requirements.json`에 한 줄, 그것을 확인하는 검사 하나.
- **커밋하고 다시 확인한다.** 데이터든 코드든 바뀐 게임은 커밋한 뒤 `adapter.conform`을 다시 한다. 그전까지 세션의 판정은 `NOT-MEASURED`다.

### 다른 장르라면

템플릿의 규칙은 '누르고 기다리는' 예시일 뿐이다. 남겨 둘 것은 갈라진 모양(`rules.gd`의 `begin`·`step`·`act`·`SAVED`, 화면은 그리기만)이고, 바꿀 것은 이 순서로 바꾼다.

1. `src/rules.gd`: 변수와 `step()`, `act()`. `data/rules.json`: 새 규칙의 수치.
2. `adapters/<id>/content.schema.json`: 그 데이터의 모양. `content.validate`가 통과할 때까지.
3. `tests/test_rules.gd`: 규칙이 말하는 것. 저장 시험은 그대로 둔다(변수를 스스로 찾는다).
4. `src/main.gd`: 입력을 `act()`로, 상태를 그림으로.
5. `adapter.gd`의 `project()`·`entities()`·`command()`와 `studio.json`의 같은 자리.
6. `scenarios/first-minute.json`과 `timescale/`: 새 게임의 첫 30초. `qa/requirements.json`: 새 게임이 지켜야 하는 것.

규칙에서 하지 않는 것: 실제 시각을 묻기, 프레임 길이로 계산하기, `randi()`(규칙의 난수는 `rules.luck`이고, 새 게임마다 다른 씨앗은 `main.gd`가 한 번 준다. Studio에서는 언제나 같은 씨앗이다), `Engine.time_scale`. 20배속은 더 긴 프레임이 아니라 더 많은 틱이다.

그림은 `tools/make_spark.gd`처럼 **어디서 왔는지 남는 방법**으로 넣는다. 받은 그림은 `asset.import`로 넣고, 움직임은 `animation.define`으로 프레임과 기준점을 적는다. → [에셋과 애니메이션](07-asset-animation.md)

## 4. 확인하고 내보내기

기능을 하나 더할 때마다 아래를 다 돌리지는 않는다. 템플릿은 어댑터에 `qa/lane.json`도 쓴다: 바뀐 것에 어느 검사가 붙고 묶음 관문이 무엇을 돌리는지 적는 파일이다. `tests/test_*.gd`는 바뀐 이름으로 저절로 걸리고, 어떤 파일이 바뀔 때 반드시 돌아야 하는 검사와 렌더·브라우저 검사는 여기에 더한다. 언제 어느 쪽을 돌리는지는 루트 [AGENTS.md](../../AGENTS.md)의 "검증의 박자"가, 쓰는 법은 [tools/lane](../../tools/lane/README.md)이 말한다.

```bash
python3 -I ../tools/lane/lane.py check paper-boat --step 1 --dry             # 지금의 변경에 무엇이 걸리나. --dry를 떼면 돌린다
```

묶음 관문과 정식 릴리스 전에는 전부 돌린다. 소유자가 **Step별 데모 프리뷰**를 승인한 게임은 Step마다 개발과 독립 QA의 레인이 통과한 판을 바로 올린다(`python3 -I ../tools/lane/preview.py <게임> --step N --issue M`, 규칙은 루트 `AGENTS.md`의 "배포", 쓰는 법은 `tools/lane/README.md`). 새 게임은 그 승인이 없는 채로 시작한다: 승인이 있기 전에는 이 명령을 쓰지 않는다. 프리뷰를 올리려면 게임에 배포된 빌드를 여는 검사(`tests/e2e/live.mjs`)가 있어야 한다.

```bash
node bin/gstudio qa.run --project paper-boat --allow capture,input,control   # 단위·기능·시간·저장·성능·내보내기
node bin/gstudio build.export --project paper-boat                           # 깨끗한 커밋에서, Studio의 폴더로
node bin/gstudio build.verify --project paper-boat --build <build>           # Studio가 섞이지 않았고 브라우저에서 켜지는지
```

여기까지는 아무 데도 공개되지 않는다. 공개되는 것은 둘이다.

- **push.** 저장소가 공개라 폴더를 push하면 그것으로 공개다. 승인되지 않은 실험은 push하지 않는다.
- **`./deploy-web.sh`를 이름 없이 부르는 것.** 저장소의 모든 게임을 내보내므로 승인되지 않은 게임도 함께 나간다. 배포는 늘 이름을 붙여 한다: `./deploy-web.sh <게임>`.

## 5. 등록하기: 소유자가 승인한 게임만

Studio는 게임을 승인하지 않고, 승인이 정말 있는지 확인하지도 못한다. 소유자의 승인이 적힌 곳의 주소나 번호(`https://…`, `#230`, `Decision #33`)를 `--approved`에 적어야 등록 명령이 돌고, 그 값은 게임의 `ABOUT.md`에 남는다.

```bash
node bin/gstudio game.register --game paper-boat --name "Paper Boat" --blurb "…" --question "…" --approved "Decision #33" \
     --expected-revision <64개의 0> --allow authoring --dry-run            # 두 파일에 무엇이 들어가나, 그리고 revision
```

게임 폴더에 두 파일을 한 번에 만든다. `game.toml`은 이름과 한 문장 소개이고, `ABOUT.md`는 무엇을 확인하려는 게임인지 적는 글이다. 둘 중 하나라도 쓸 수 없으면 아무것도 만들지 않는다. revision은 쓸 글까지 포함하므로, 미리 본 것과 다른 글로는 쓸 수 없다. 두 파일은 게임이 읽는 것이 아니라서 등록해도 `adapter.conform`을 다시 하지 않는다.

`main`에 push하면 HeyDive가 10분 안에 읽어 이름과 소개를 바꾼다. 이 파일이 없는 게임도 HeyDive에는 폴더 이름으로, 보류 상태로 보인다. 배포는 루트 `AGENTS.md`의 절차대로 사람이, 또는 그 권한을 받은 세션이 한다: `./deploy-web.sh <게임>`, 그다음 `node tools/pages/check.mjs <게임>`.

## 6. 버리기

```bash
node bin/gstudio game.remove --game paper-boat --confirm paper-boat --allow destructive --dry-run
```

지우지 않고 Studio 홈의 `removed-games/`로 옮긴다. 배포했거나(`docs/<id>`), 등록했거나(`game.toml`), 폴더 중 하나라도 이 체크아웃이 아는 원격 브랜치의 역사에 있었던 게임은 거절한다. 주소로 직접 push해서 이 체크아웃에 흔적이 없는 것은 알 수 없다.

## 7. 템플릿과 SDK가 바뀌면

- 게임은 복사본이다. 템플릿이 새 버전이 되어도 이미 만든 게임은 바뀌지 않는다. 무엇이 달라졌는지는 `gamo-studio/templates/template.json`의 `changes`에 있다.
- 어댑터는 쓸 수 있는 SDK의 범위를 적어 둔다(`sdk_range`). Studio가 그 밖으로 가면 세션은 `E_VERSION`으로 거절하고 `game.doctor`가 `sdk`를 `broken`이라고 말한다. 조용히 다르게 돌지 않는다.
- 게임이나 어댑터나 SDK가 바뀌면 `adapter.conform`을 다시 한다. 하지 않은 세션의 판정은 `NOT-MEASURED`이고, 무엇이 바뀌었는지는 세션의 `drift`가 말한다. 그 상태로 돌린 품질 게이트는 통과해도 릴리스에 쓸 수 없다(`release_eligible: false`).

## 8. 이미 있는 게임이라면

템플릿을 덮어쓰지 않는다. 어댑터의 시작만 만든다. 게임 폴더는 건드리지 않는다.

```bash
node bin/gstudio game.scaffold --game gunslinger --expected-revision <inventory_sha256> --allow authoring --dry-run
```

`adapters/<id>/SCAFFOLD.md`에 게임의 파일에서 읽은 것(프레임 함수, 다른 시계, 난수, 입력, 저장 파일)과 **사람이 답할 여섯 질문**이 생긴다. 만들어진 어댑터는 지켜보기만 하고 아무것도 약속하지 않는다. 모든 함수를 분류하기 전에는 `adapter.conformance`가 이름을 대며 실패한다. 그다음 순서는 → [게임 이관](10-game-integration.md)
