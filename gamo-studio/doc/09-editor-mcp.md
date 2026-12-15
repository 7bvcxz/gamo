---
order: 90
label: Editor & MCP (planned)
id: editor-mcp
---
# 에디터와 MCP — 계획

**아직 구현되지 않았다.** 이 페이지는 계획을 적는다. 상태는 각 이슈가 기준이다.

| Step | 내용 | 상태 |
|---|---|---|
| 23 · [#219](https://github.com/7bvcxz/gamo/issues/219) | 웹 에디터 셸 — CLI와 같은 명령(명령 동등성), 실제 런타임 미리보기 | 계획 |
| 24 · [#220](https://github.com/7bvcxz/gamo/issues/220) | 에디터 모듈 — 에셋, 애니메이션, 월드, 도구, 밸런스, 오디오, FX | 계획 |
| 25 · [#221](https://github.com/7bvcxz/gamo/issues/221) | MCP 어댑터, 자동화 계약, 에이전트 개발 경험 | 계획 |

## 이미 정해진 것

- 에디터와 MCP는 **새 기능을 갖지 않는다.** 레지스트리의 같은 명령을 부르는 또 하나의 프런트엔드다([ADR 0011](../architecture/adr/0011-front-ends.md)). 그래서 CLI로 지금 할 수 있는 것이 그대로 에디터·MCP의 범위가 된다 — [명령 레퍼런스](04-commands.md).
- 미리보기는 실제 게임 런타임이어야 한다(그림을 흉내 낸 화면이 아니다).
