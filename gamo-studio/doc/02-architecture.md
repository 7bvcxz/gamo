---
order: 20
label: Architecture & ADRs
id: architecture
---
# 아키텍처와 결정 기록 (ADR)

## 구조

```
gstudio (CLI) ──────────┐                     ┌─ 세션 1: Godot (헤드리스 / Xvfb 렌더 / 웹 Chromium)
웹 에디터 (gstudio-editor) ─┼─ 명령 레지스트리 ─ 게이트웨이 ─┼─ 세션 2 ...
MCP (gstudio-mcp) ───────┘   (스키마·권한)    (데몬·잡)   └─ 각 세션: Studio runner(SDK) + 게임 어댑터 + 게임
```

- **레지스트리**: 모든 명령의 입력·출력 스키마, 부수효과(read / capture / input / control / authoring), 권한, 오류 코드, 예제. 문서([명령 레퍼런스](04-commands.md))는 레지스트리에서 생성된다.
- **게이트웨이**: 세션의 시작·정지, 직렬화된 요청, 임계 구간(커밋 지점), 픽스처 오염 추적, 홈 폴더 임대.
- **Runner(SDK)**: 게임 안에서 Studio 명령을 받는 GDScript. 시계·입력·캡처·체크포인트·리플레이 녹화를 담당한다.
- **어댑터**: 게임마다 하나. 상태 투영(어떤 값이 정본인지), 체크포인트 직렬화, 테스트 컨트롤을 선언한다(`studio.json`, `adapter.gd`).

## 결정 기록

| ADR | 주제 |
|---|---|
| [0001](../architecture/adr/0001-toolchain.md) | 툴체인 고정 |
| [0002](../architecture/adr/0002-attachment.md) | 게임에 붙는 방식 |
| [0003](../architecture/adr/0003-transport.md) | 전송 |
| [0004](../architecture/adr/0004-commands.md) | 명령 모델 |
| [0005](../architecture/adr/0005-clock.md) | 게임 시계 |
| [0006](../architecture/adr/0006-determinism.md) | 결정성 |
| [0007](../architecture/adr/0007-evidence.md) | 증거 |
| [0008](../architecture/adr/0008-isolation-security.md) | 격리와 보안 |
| [0009](../architecture/adr/0009-authoring.md) | 저작 |
| [0010](../architecture/adr/0010-versioning.md) | 버전 |
| [0011](../architecture/adr/0011-front-ends.md) | 프런트엔드 |
| [0012](../architecture/adr/0012-qa-independence.md) | QA 독립성 |
| [0013](../architecture/adr/0013-input.md) | 입력 |
| [0014](../architecture/adr/0014-migration.md) | 이관 |

전체 설계: [ARCHITECTURE.md](../architecture/ARCHITECTURE.md), 능력 표: [CAPABILITY_MATRIX.md](../architecture/CAPABILITY_MATRIX.md), 위협 모델: [THREAT_MODEL.md](../architecture/THREAT_MODEL.md).
