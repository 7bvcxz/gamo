---
order: 60
label: Runtime SDK & adapters
id: sdk-adapters
---
# 런타임 SDK와 어댑터

게임이 Studio와 이야기하는 방법은 두 조각이다.

| 조각 | 어디 | 하는 일 |
|---|---|---|
| Runner (SDK) | `gamo-studio/sdk/godot/studio/runner.gd` | 게임 프로세스 안에서 Studio 명령을 받아 시계·입력·캡처·체크포인트·리플레이 녹화를 수행. 모든 게임이 같은 코드를 쓴다 |
| 어댑터 | 게임마다: `studio.json`(선언) + `adapter.gd`(코드) | 상태 투영(정본/표현/벽시계/진단 필드), 엔티티, 이벤트, 체크포인트 직렬화, 테스트 컨트롤, 데이터 파일 스키마, 시나리오·시간 매트릭스 폴더 |

- **적합성 검사**: `adapter.conformance`(정적: 선언과 코드가 맞는지, 이음새 목록)와 `adapter.conform`(실제 세션까지)을 통과해야 그 게임을 Studio로 다룰 수 있다.
- **단독 실행 보존**: 어댑터와 runner는 Studio가 띄운 세션에서만 붙는다. 게임의 일반 export와 플레이어 저장은 바뀌지 않는다.
- **게임의 모양은 어댑터가 말한다**: 규칙이 `_physics_process`에서 도는 게임은 기본값 그대로, `_process(delta)`에서 도는 게임은 `tick_phase: "idle"`을 선언한다. 러너가 짐작하지 않는다. 어느 모양이 무엇을 선언해야 하는지는 [SDK README](../sdk/README.md)의 표에 있다.
- **레퍼런스 게임**: `gamo-studio/reference/sandbox` — 두 레벨, 코인·출구·대시·총알·자동 저장·난수 이벤트를 가진 작은 게임으로, 모든 Studio 기능을 실제 런타임에서 검증하는 데 쓴다.

원본: [ADAPTER_CONTRACT.md](../architecture/ADAPTER_CONTRACT.md). 실제 게임(Quadrillion Corn, Motorio 등)의 어댑터는 이관 단계(Step 27–30)에서 만든다 — [게임 통합](10-game-integration.md).
