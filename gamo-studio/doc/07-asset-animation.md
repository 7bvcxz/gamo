---
order: 70
label: Asset & animation
id: asset-animation
---
# 에셋과 애니메이션 스튜디오

## Asset Studio (Step 15)

- 고정 격자 스프라이트 시트, 아틀라스, 셀 해시(`slice_sha256`)로 슬라이스가 원본과 맞는지 확인하고, 오래된 아틀라스를 표시한다.
- 임포트는 저장소 안의 경로로만, 출처·라이선스·버전을 기록한다. 헤일로(가장자리 잔여 색)와 발 기준점을 검사한다.
- 원본: [ASSETS.md](../architecture/ASSETS.md)

## Animation Studio (Step 16)

- 클립을 정의하고(`animation.define`: 방향, 프레임, 앵커, 그립, 허용 오차, 크기가 있는 예외), 게임이 **실제로 그린** 스프라이트를 틱마다 관찰한다(`animation.observe`).
- 미러는 앵커 기준으로 배치됐는지(셀 안에서 뒤집은 미러는 실패), region으로 애니메이션하는 스프라이트는 그리는 region으로 프레임을 읽는다.
- 예외는 크기를 가진다: 2 px 기울임을 허용한 예외가 30 px 점프를 덮지 못한다. flicker 예외의 크기는 픽셀 비율(0–1)이다.
- 원본: [ANIMATION.md](../architecture/ANIMATION.md). 이 기능이 생긴 이유인 실제 결함(Quadrillion Corn H-001)은 QA 묶음의 [교훈](../../qa-docs/02-lessons.md)에 있다.

## 실제 게임과 에디터

게임마다 그림을 어디까지 검사했는지는 [게임 통합](10-game-integration.md)과 그 원본에 있다. 같은 명령을 부르는 화면은 [웹 에디터와 MCP](09-editor-mcp.md)에 있다.
