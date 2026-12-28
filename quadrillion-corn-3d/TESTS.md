# 시험

모두 임시 저장 폴더에서 돈다. 무거운 산출물의 자리는 `SCRATCH`로 정한다(큰 디스크에 둔다).

| 명령 | 무엇을 보나 |
|---|---|
| `tests/run.sh` | 헤드리스 시험 전부를 동시에: 모든 스크립트의 컴파일, 실제 장면 띄우기, 규칙. 엔진 오류가 한 줄이라도 있으면 실패 |
| `tests/play.sh first_sale` | 렌더된 화면에서 실제 입력 이벤트로 새 게임부터 첫 판매까지. `PLAY_FULL=1`이면 90초를 채운다 |
| `tests/play.sh frames` | 같은 네 장면의 프레임 시간, 드로 콜, 삼각형. 소프트웨어 GL이라 서로 비교할 때만 쓴다 |
| `tests/web.sh smoke` | Web 빌드를 실제 브라우저에서 키보드와 마우스로. `REBUILD=1`이면 새로 내보낸다 |
| `tools/conformance.sh [live]` | Studio 어댑터가 게임과 맞는가 |
| `tools/gate.sh [suite …]` | Studio 품질 게이트 |

게임의 함수를 더하거나 지우면 `python3 tools/studio_inventory.py`, 규칙이나 자리를 바꾸면 `tests/play/plan_keys.gd`로 시나리오를 다시 만든다.

자동 실행이 말해 주는 것은 "이렇게 할 수 있고 이만큼 걸린다"까지다. 재미와 이해는 사람이 해 봐야 안다.

## 성능 기준

이 기계의 시험은 그래픽카드 없이 CPU가 3D를 그린다(llvmpipe). 그래서 `cpu_cores`는 게임이 아니라 그리는 일의 비용이고, 템플릿의 2D 기준 2.5는 맞지 않는다. 프레임 시간(p50 45fps 이상, p95 50ms 이하)을 기준으로 삼고, 코어는 폭주만 잡도록 8로 두었다. `[초안]`
