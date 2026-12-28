# quadrillion corn (작업명)

가을 옥수수밭을 걸어 다니며 총 1,000,000,000,000개의 옥수수를 거두는 가로 화면 증분 게임. 튜토리얼부터 1조의 끝까지 플레이할 수 있는 개발 빌드다(지금 무엇이 있는지는 [ABOUT.md](ABOUT.md)).

- 설계: `design/` (확정/초안/질문 태그) · 테스트: `TESTS.md` · 구조: `design/ARCHITECTURE.md`
- 엔진: Godot 4.7, GL Compatibility, 단일 스레드 Web. 뷰포트 960×540 가로, `expand`.
- 구조: `scripts/Main.gd`(얇은 조율) · `scripts/Sim.gd`(권위 상태, 고정 스텝) · `scripts/Defs.gd`(모든 수치·이름)
- 실행: `godot --path quadrillion-corn`. 웹: 저장소 루트에서 `./deploy-web.sh quadrillion-corn` → `docs/quadrillion-corn/`.
- Motorio 코드는 런타임에 import하지 않는다. 가져온 패턴은 파일 머리에 출처를 적는다.
- 아트: `design/ART_PIPELINE.md` (제공 시트 → `assets/art/`, 단일 원본 `tools/art/spec.json`)
- 상태·저장: `design/SAVE_AND_STATE.md` · 오디오·피드백: `design/AUDIO_AND_FEEDBACK.md` · HUD·입력: `design/HUD_AND_INPUT.md` · 월드: `design/WORLD_RENDERING.md`
- Foundation Gate: `tests/foundation_gate.sh` (결과 `design/FOUNDATION_GATE.md`), 성능 예산 `perf/budgets.json`
