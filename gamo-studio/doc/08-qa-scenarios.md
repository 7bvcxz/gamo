---
order: 80
label: QA & Scenario Lab
id: qa-scenarios
---
# QA와 시나리오 랩

## 시나리오 랩 (Step 18)

- 시나리오 = 시작(새 게임 또는 QA 체크포인트) + 전제 조건 + 픽스처 + 틱에 맞춘 합법 입력 + 끝(조건·틱 상한·실제 시간 마감·정지 감시) + 단언 + 증거 정책. 형식: [scenario.schema.json](../architecture/contracts/scenario.schema.json)
- 모든 실행에 표시가 붙는다: `natural` / `accelerated-natural` / `headless-simulation` / `fixture-assisted` / `synthetic-unit`. **합법 플레이만 earned**이며, 픽스처의 오염은 체크포인트·리플레이를 거쳐도 따라간다.
- 실패한 실행은 패키지(시나리오, 보고서, 리플레이, 시작 체크포인트, 실패 체크포인트, 해시가 붙은 목록)를 남기고 `scenario.reproduce`가 다시 재생한다.
- 원본: [SCENARIOS.md](../architecture/SCENARIOS.md)

## 증거 (Step 14)

- 틱·프레임 ID가 붙은 연속 렌더 프레임, 스크린샷, 비디오, 오디오, 트레이스, 컨택트 시트. 실행마다 예산과 해시가 있다.
- 원본: [EVIDENCE.md](../architecture/EVIDENCE.md)

## 시간 배속 매트릭스 (Step 19)

- [게임 시계와 리플레이](05-clock-replay.md)의 배속 등가성 절과 [TIME_EQUIVALENCE.md](../architecture/TIME_EQUIVALENCE.md).

## 독립 QA

각 Step은 만든 에이전트와 다른 리뷰어가 실제로 실행해 판정하고(met / met after listed corrections / not met), 그 보고서를 원문 그대로 저장소에 붙인다(`architecture/REVIEW_STEP*.md`). 게임 변경에 대한 역할·꾸러미·리뷰·게이트는 [AI 개발 팀과 독립 QA](11-team.md)에 있다(Step 20). 공유 QA 지식은 [QA 묶음](../../qa-docs/01-overview.md)에 쌓는다.

## 품질 게이트 (Step 21)

- 열 가지 스위트, 다섯 가지 상태, 격리, 성능·오디오 측정, 결함 수명 주기: [품질 게이트](12-qa-gates.md)

## 자율 플레이·밸런스 (Step 22)

합법한 입력만으로 노는 플레이어와 밸런스 측정은 [게임플레이 QA](13-gameplay-qa.md)에 있다.
