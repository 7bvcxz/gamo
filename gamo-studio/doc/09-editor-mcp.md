---
order: 90
label: Editor & MCP
id: editor-mcp
---
# 에디터와 MCP

웹 에디터 셸은 Step 23에서 만들었다(아래). 모듈(Step 24)과 MCP(Step 25)는 계획이다. 상태는 각 이슈가 기준이다.

| Step | 내용 | 상태 |
|---|---|---|
| 23 · [#219](https://github.com/7bvcxz/gamo/issues/219) | 웹 에디터 셸 — CLI와 같은 명령(명령 동등성), 실제 런타임 미리보기 | 구현 ([EDITOR.md](../architecture/EDITOR.md)) |
| 24 · [#220](https://github.com/7bvcxz/gamo/issues/220) | 에디터 모듈 — 에셋, 애니메이션, 월드, 도구, 밸런스, 오디오, FX | 계획 |
| 25 · [#221](https://github.com/7bvcxz/gamo/issues/221) | MCP 어댑터, 자동화 계약, 에이전트 개발 경험 | 계획 |

## 이미 정해진 것

- 에디터와 MCP는 **새 기능을 갖지 않는다.** 레지스트리의 같은 명령을 부르는 또 하나의 프런트엔드다([ADR 0011](../architecture/adr/0011-front-ends.md)). 그래서 CLI로 지금 할 수 있는 것이 그대로 에디터·MCP의 범위가 된다 — [명령 레퍼런스](04-commands.md).
- 미리보기는 실제 게임 런타임이어야 한다(그림을 흉내 낸 화면이 아니다).

## 웹 에디터 셸 (Step 23)

- 시작: `gstudio daemon.start` 다음 `gstudio-editor` (쓰기는 `--write`, 그 밖의 권한은 `--allow`). 출력된 URL을 연다.
- **자기 기능이 없다**: 모든 버튼은 레지스트리 명령이고, 답마다 같은 일을 하는 CLI 호출이 붙는다. 미리보기는 런타임이 그린 실제 프레임이다.
- **신뢰 규칙**: 127.0.0.1만, 자기 Host·Origin만, 시작 때 찍힌 토큰이 있어야 한다. 기본은 읽기 전용. 이 에디터가 시작했거나 일부러 연결한 세션에만 쓸 수 있다. 모든 호출은 CLI와 같은 명령 로그에 `via: editor`로 남는다.
- 수락 E2E 28/28: 실제 레퍼런스 런타임, GUI로 10틱 진행 → CLI가 같은 틱·같은 상태를 읽음, CLI 진행 → GUI가 봄, 한 명령 로그, 남의 세션 쓰기 거부, 데몬 정지·재시작에서 배너와 자동 복구, 콘솔 오류 없음.
