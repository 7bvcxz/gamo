---
order: 50
label: Game clock & replay
id: clock-replay
---
# 게임 시계, 체크포인트, 리플레이

## 게임 시계 (Step 08–09)

- Studio가 게임 시간을 틱 단위로 소유한다. 모드: `realtime`(게임 자신의 진행, 세션의 기본), `engine-fixed-step`(엔진이 고정 fps로, Studio가 속도와 정지를 조절), `step`(명시한 만큼만). 속도는 1배·10배·20배 같은 배율이나 `max`(엔진이 낼 수 있는 만큼)다.
- **아무것도 조용히 버리지 않는다**: 부하가 걸리면 `degrade`(달성 가능한 속도로 계속, 보고)나 `fail`(경계에서 멈춤)을 고르고, 틱을 건너뛰지 않는다.
- 시간은 세 영역(게임·표현·벽시계)으로 나뉘고, 게임 상태에는 게임 시간만 들어간다.
- 원본: [CLOCK_CONTRACT.md](../architecture/CLOCK_CONTRACT.md), [TIME_DOMAINS.md](../architecture/TIME_DOMAINS.md), [SCHEDULER.md](../architecture/SCHEDULER.md)

## 체크포인트 (Step 12)

- `snapshot.save/load/restore`: 같은 틱의 전체 상태(투영 해시가 덮지 않는 난수 상태·이벤트 링 포함)와 게임 자신의 저장 파일까지. 복원은 전체 상태로 확인하고, 실패하면 원래대로 되돌린다.
- 원본: [SNAPSHOTS.md](../architecture/SNAPSHOTS.md)

## 리플레이 (Step 13)

- `replay.record.start` / `replay.record.stop`, `replay.play`, `replay.seek`: 틱에 붙은 입력을 기록하고, 다른 속도·런타임에서 다시 재생해 틱마다 비교한다. 다르면 첫 분기 틱과 필드를 알려 준다.
- 원본: [REPLAY.md](../architecture/REPLAY.md)

## 배속 등가성 (Step 19)

- `timescale.run`: 하나의 합법 경로를 16개 칸(헤드리스·렌더·웹, step·1·10·20배·최대, 속도 변경·멈춤·과부하·느린 CPU·저장 후 재개)에서 다시 재생해 틱·이벤트·전체 상태·표현으로 비교한다. 벽시계 결함과 건너뛴 틱은 반드시 실패해야 하고, 속도 주장은 잰 값으로만 한다.
- 원본: [TIME_EQUIVALENCE.md](../architecture/TIME_EQUIVALENCE.md). 측정값 요약은 QA 묶음의 [시간 배속 QA](../../qa-docs/05-time-scale.md)에 있다.
