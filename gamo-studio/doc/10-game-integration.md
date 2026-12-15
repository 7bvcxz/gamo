---
order: 100
label: Game integration (planned)
id: game-integration
---
# 게임 통합 — 계획

지금 Studio가 다루는 게임은 **레퍼런스 샌드박스 하나**다. 실제 게임은 아래 순서로 하나씩 이관하며, 이관해도 게임의 단독 실행·Web export·플레이어 저장은 바뀌지 않아야 한다.

| Step | 내용 | 상태 |
|---|---|---|
| 27 · [#223](https://github.com/7bvcxz/gamo/issues/223) | Quadrillion Corn 파일럿 — 기준선, 어댑터, 명령 범위 | 계획 |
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

Quadrillion Corn은 이관 전에 그 게임의 열린 이슈(#188, #192, #193)를 다시 확인한다.
