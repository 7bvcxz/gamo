---
order: 100
label: Game integration
id: game-integration
---
# 게임 통합

Studio가 다루는 게임은 레퍼런스 샌드박스와 실제 게임 여덟이다: **Quadrillion Corn**(Step 27), **Motorio**(Step 29), 그리고 Step 30의 여섯. Corn을 뺀 일곱에는 Studio를 위한 코드가 없다. Motorio는 Studio가 찾은 느린 틱과 결함을 게임 쪽에서 고쳤다(1.0.46, 1.0.47). Corn은 게임 코드에 시계를 넘겨받는 자리(0.1.13, `Main.gd`의 `studio_seam`)를 하나 두었고, 플레이어의 빌드에서는 꺼져 있다. 게임은 하나씩 이관하며, 이관해도 게임의 단독 실행·Web export·플레이어 저장은 바뀌지 않아야 한다.

| Step | 내용 | 상태 |
|---|---|---|
| 27 · [#223](https://github.com/7bvcxz/gamo/issues/223) | Quadrillion Corn 파일럿 — 기준선, 어댑터, 명령 범위 | 닫힘 ([PILOT_CORN](../architecture/PILOT_CORN.md)) |
| 28 · [#224](https://github.com/7bvcxz/gamo/issues/224) | Quadrillion Corn 파일럿 — 게임 시계, 20배 플레이, 독립 QA | 닫힘. 독립 QA 일곱 역할이 다섯 번째 라운드에서 모두 통과했다 ([PILOT_CORN](../architecture/PILOT_CORN.md) §9) |
| 29 · [#225](https://github.com/7bvcxz/gamo/issues/225) | Motorio 파일럿 — 물리, 생존, 자동화, 게임 간 증명 | 닫힘 ([PILOT_MOTORIO](../architecture/PILOT_MOTORIO.md)) |
| 30 · [#226](https://github.com/7bvcxz/gamo/issues/226) | 나머지 게임 — 인벤토리 순서대로 이관 | 여섯을 붙이고 셋은 이유와 함께 붙이지 않음 ([ADOPTION](../architecture/ADOPTION.md)) |
| 31 · [#227](https://github.com/7bvcxz/gamo/issues/227) | 새 게임 템플릿, SDK 문서, 이관 절차 | 닫힘 ([새 게임 만들기](15-new-game.md)) |

## 게임 하나를 이관한다는 것

1. 그 게임의 기준선을 잰다(현재 테스트, 성능, 저장 형식).
2. 어댑터를 쓴다: 상태 투영, 체크포인트, 테스트 컨트롤, 데이터 스키마 — [런타임 SDK와 어댑터](06-sdk-adapters.md). 시작은 `gstudio game.scaffold`가 만든다. 게임의 파일에서 읽을 수 있는 것과 사람이 답할 여섯 질문이 `SCAFFOLD.md`에 적힌다.
3. 적합성 검사(`adapter.conform`)를 통과한다.
4. 그 게임의 시나리오와 시간 매트릭스를 만들고, 레퍼런스 게임에서 검증된 검사(방향·앵커, 배속 등가성, 저장)를 그 게임의 실제 그림과 규칙에 적용한다.
5. 독립 리뷰.

Quadrillion Corn은 이관 전에 그 게임의 열린 이슈(#188, #192, #193)를 다시 확인했다. 남은 항목은 그림과 밸런스이고 어댑터가 읽는 것과 무관하므로, 각 이슈에 그 사실을 적고 열어 두었다.

## Quadrillion Corn에서 지금 되는 것 (Step 27, 28)

- **발견**: `gstudio capabilities.get --json '{"game":"quadrillion-corn"}'` — 채택됨, 게임 명령 여덟 개, 되는 시계(실시간·고정 스텝·한 틱씩, 1·10·20배와 최대)와 플랫폼마다 안 되는 것과 그 이유.
- **시계**(Step 28): 한 틱씩, 1배, 10배, 20배의 판이 틱마다 같은 게임이다(돈, 난수, 이벤트, 상태). 체크포인트는 화면까지 되돌리고(Step 35), 기록한 입력은 같은 판으로 다시 돈다. 시나리오와 시간 매트릭스도 있다. 근거는 [PILOT_CORN.md](../architecture/PILOT_CORN.md) §9.
- **플레이·관찰·캡처**: 렌더 세션에서 게임 자신의 입력(`move_*`), 상태(지역·플레이어·경제·황금 옥수수·특성·로봇·프런티어), 게임 자신의 이벤트, 엔티티, 프레임(게임 시계 `game_clock` 포함).
- **게임 명령**: `game.quadrillion-corn.{buy_upgrade,tool,robot,frontier,talent,settings}` — 게임의 UI 처리기를 그대로 부른다. `load_save`와 `reset`은 격리 세션의 사용자 폴더에서만, `--allow fixture`로.
- **데이터 초안**: 아트 매니페스트(애니메이션 fps·loop, 스프라이트 rect·anchor)만 초안 대상이다. 초안은 자기 세션에서만 돌고, 적용과 되돌리기는 깨끗한 클론에서 같은 바이트로 돌아온다. 밸런스는 GDScript 상수라 읽기만 한다.
- **안 되는 것**: 화면을 그리는 세션은 1배만, 웹은 어떤 배속도 약속하지 않는다(상태는 네이티브와 같다). 손가락이나 마우스가 화면의 버튼을 누르고 있는 동안에는 체크포인트를 뜨지 않고 그렇다고 말한다. 밸런스는 명령으로 바꾸지 못한다.

## Motorio가 Corn과 다른 점 (Step 29)

Motorio는 일부러 고른 다른 모양의 게임이다. Corn에는 정수 틱과 `step()`이 있지만, Motorio는 몸이 `_physics_process(delta)`에서, 규칙이 `Main._process(delta)`에서 돌고, 화면은 전부 `_draw`로 그리며, 세계의 시드가 기계의 난수에서 온다. 그래서 Studio가 정말 게임을 가리지 않는지 여기서 드러난다.

- **드러난 것 하나**: 러너의 틱 경계가 `_process` 게임에서는 틱의 한가운데였다. 어댑터가 `tick_phase: "idle"`을 선언하면 경계가 마지막 노드의 `_process` 뒤로 간다. Corn과 레퍼런스는 기본값이라 바뀌지 않는다.
- **그리기**: 보이지 않는 프레임은 그리지 않는다(`draw_gate`). 그리는 코드가 규칙이 읽는 것을 쓰지 않을 때만 정직하므로, 그것을 검사한다.
- **난수**: 게임이 시계에서 얻던 시드를 어댑터가 밖에서 고정한다(`before_inputs`). 어떤 세계인지는 여전히 게임이 뽑는다.
- **배속은 더 많은 프레임이지 더 긴 프레임이 아니다.** 게임의 디버그 배속(F2, `Engine.time_scale`)은 프레임을 늘린다. 재 보면 분배기가 5분의 1 덜 보내고 20배에서는 벽을 뚫는다. 그래서 막고, 눌리면 시계가 멈추고 판정이 실패한다.
- **저장은 스냅샷이 아니다.** Motorio의 저장은 고양이가 들고 있던 것, 진행 중인 홀드, 밤의 단계를 뺀다. Studio 체크포인트는 그것까지 비트 단위로 되돌린다.

다음에 비슷한 게임을 붙일 때의 순서는 [PILOT_MOTORIO §6](../architecture/PILOT_MOTORIO.md)에 있다.

## 나머지 게임을 붙이며 (Step 30)

저장소의 게임을 다시 세어 여섯을 더 붙였다: Momonium, Momonium Fun Lab, Popcorn & Glory, Windup, Bubble Wrap Empire, Snowball Relay. **게임 코드는 한 줄도 바꾸지 않았다.** 게임마다 무엇이 되고 무엇이 안 되는지, 붙이지 않은 셋(Gunslinger, Looproom, Nowhere)의 이유는 [ADOPTION.md](../architecture/ADOPTION.md)가 원본이다.

- **속도는 정확함과 다른 약속이다.** 여섯 모두 어떤 속도에서도 틱마다 같은 게임이다. 그러나 20배를 실제로 내는 것은 넷이고, Momonium은 10배, Popcorn은 2배까지다. 한 프레임의 화면 계산이 무겁기 때문이다. Studio는 못 내는 속도를 낸다고 말하지 않고, 프레임을 늘려 맞추지도 않는다.
- **체크포인트가 없는 게임도 있다.** Fun Lab은 아무것도 저장하지 않는다. 억지로 만들지 않고 '없음'을 이유와 함께 선언했고, 기록한 입력을 처음부터 20배로 다시 돌려 같은 판을 얻는다.
- **게임 자신의 루프와 비교한다.** Studio 없이 엔진이 돌린 판과 세션의 판이 같은지를 게임마다 확인했다. 세션끼리만 비교할 때는 보이지 않던 결함 넷이 여기서 나왔다: 한 손가락이 두 번 눌리는 경로, 창 크기를 늦게 받은 화면, 사라진 조작 배치, 다시 세기 시작한 시계.
- **복원은 어색한 순간에 해 본다.** 손가락이 눌린 채, 패널이 열린 채, 섬을 판 직후. 주전자를 누른 채 복원하면 손을 떼도 끓던 결함과, 두 변수가 함께 쥔 목록이 둘로 갈라지던 결함이 그렇게 드러났다.
- **아무 손이나 시켜 본다.** 고른 순간에는 고른 사람이 떠올린 것만 있다. `tools/acceptance/random-hand.mjs`는 시드로 정해진 손이 규칙 안에서 아무렇게나 누르며 체크포인트를 뜨고, 되돌린 판이 이어 간 판과 같은 곳에서 끝나는지 본다. 리뷰어의 이런 손이 찾은 결함이 사람이 고른 상황보다 많았다. 되돌릴 수 없는 순간은 이유를 말하고 저장을 거절한다.

## 폰으로 띄우기 (Step 34)

폰에서만 달라지는 것(화면의 패드, 크기, 터치 뒤에 오는 마우스)은 데스크톱 세션으로는 볼 수 없다.

```bash
gstudio session.start --project motorio --mode step --device touch --viewport 844x390            # 네이티브: 게임은 터치스크린이 있다고 듣는다
gstudio session.start --project motorio --mode step --runtime web --device touch --device-scale 2 # Chromium이 흉내 내는 폰
gstudio entity.list <session> --kind pad                                                          # 엄지를 놓을 자리
```

- 손가락은 `input.gesture`의 `index`로 가른다. 조이스틱(0번)을 잡은 채 버튼(1번)을 누를 수 있다.
- 기록과 체크포인트는 찍은 장치로만 열린다. 다른 장치의 세션에 넣으면 이름을 대며 거절한다.
- 웹의 기록과 체크포인트를 열면 **네이티브** 터치 세션이 된다. 폰의 페이지, 픽셀 배율, 사용자 에이전트는 없다.
- Studio의 터치는 브라우저를 거치지 않고 엔진에 바로 들어간다. 그래서 브라우저가 터치 뒤에 만드는 마우스는 저절로 오지 않는다. 그 상황을 보려면 `device: mouse`를 직접 보낸다.
- 떼지 않은 손가락을 다시 누르거나 누른 적 없는 손가락을 떼면 `impossible_inputs`로 세고 판정이 실패한다.
- **흉내이지 폰이 아니다.** 실제 폰의 브라우저 막대, 손가락의 흔들림, 속도는 여기서 보이지 않는다.
