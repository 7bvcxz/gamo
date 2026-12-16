---
order: 100
label: Game integration
id: game-integration
---
# 게임 통합

Studio가 다루는 게임은 레퍼런스 샌드박스와, Step 27부터 **Quadrillion Corn**(어댑터만 붙인 파일럿)이다. 실제 게임은 아래 순서로 하나씩 이관하며, 이관해도 게임의 단독 실행·Web export·플레이어 저장은 바뀌지 않아야 한다.

| Step | 내용 | 상태 |
|---|---|---|
| 27 · [#223](https://github.com/7bvcxz/gamo/issues/223) | Quadrillion Corn 파일럿 — 기준선, 어댑터, 명령 범위 | 어댑터·명령·수락 완료, 독립 리뷰 대기 ([PILOT_CORN](../architecture/PILOT_CORN.md)) |
| 28 · [#224](https://github.com/7bvcxz/gamo/issues/224) | Quadrillion Corn 파일럿 — 게임 시계, 20배 플레이, 독립 QA | 계획 |
| 29 · [#225](https://github.com/7bvcxz/gamo/issues/225) | Motorio 파일럿 — 물리, 생존, 자동화, 게임 간 증명 | 계획 |
| 30 · [#226](https://github.com/7bvcxz/gamo/issues/226) | 나머지 게임 — 인벤토리 순서대로 이관 | 계획 |
| 31 · [#227](https://github.com/7bvcxz/gamo/issues/227) | 새 게임 템플릿, SDK 문서, 이관 절차 | 계획 |

## 게임 하나를 이관한다는 것

1. 그 게임의 기준선을 잰다(현재 테스트, 성능, 저장 형식).
2. 어댑터를 쓴다: 상태 투영, 체크포인트, 테스트 컨트롤, 데이터 스키마 — [런타임 SDK와 어댑터](06-sdk-adapters.md).
3. 적합성 검사(`adapter.conform`)를 통과한다.
4. 그 게임의 시나리오와 시간 매트릭스를 만들고, 레퍼런스 게임에서 검증된 검사(방향·앵커, 배속 등가성, 저장)를 그 게임의 실제 그림과 규칙에 적용한다.
5. 독립 리뷰.

Quadrillion Corn은 이관 전에 그 게임의 열린 이슈(#188, #192, #193)를 다시 확인했다. 남은 항목은 그림과 밸런스이고 어댑터가 읽는 것과 무관하므로, 각 이슈에 그 사실을 적고 열어 두었다.

## Quadrillion Corn에서 지금 되는 것 (Step 27)

- **발견**: `gstudio capabilities.get --json '{"game":"quadrillion-corn"}'` — 채택됨, 게임 명령 여덟 개, 아직 못 하는 시계(고정 스텝·정확 스텝·배속)와 그 이유.
- **플레이·관찰·캡처**: 렌더 세션에서 게임 자신의 입력(`move_*`), 상태(지역·플레이어·경제·황금 옥수수·특성·로봇·프런티어), 게임 자신의 이벤트, 엔티티, 프레임(게임 시계 `game_clock` 포함).
- **게임 명령**: `game.quadrillion-corn.{buy_upgrade,tool,robot,frontier,talent,settings}` — 게임의 UI 처리기를 그대로 부른다. `load_save`와 `reset`은 격리 세션의 사용자 폴더에서만, `--allow fixture`로.
- **데이터 초안**: 아트 매니페스트(애니메이션 fps·loop, 스프라이트 rect·anchor)만 초안 대상이다. 초안은 자기 세션에서만 돌고, 적용과 되돌리기는 깨끗한 클론에서 같은 바이트로 돌아온다. 밸런스는 GDScript 상수라 읽기만 한다.
- **아직 안 되는 것**: 스텝·고정 스텝·배속(20배), 스냅샷, 정확한 리플레이, 시나리오 — Step 28. 자세한 것은 [PILOT_CORN.md](../architecture/PILOT_CORN.md).
