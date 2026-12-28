# What is Gamo?

Gamo는 Godot으로 만든 게임들을 한 저장소에서 관리하고, 브라우저에서 바로 실행할 수 있게 배포하는 프로젝트입니다. 설치 없이 링크 하나로 플레이할 수 있는 것을 첫 목표로 잡습니다.

게임마다 독립된 Godot 프로젝트가 저장소 최상단 폴더로 존재하고, 하나의 스크립트가 전부를 웹으로 내보냅니다. 새 게임을 추가하는 일은 폴더 하나를 만들고 Web export 프리셋을 넣는 것으로 끝나며, 배포 주소는 폴더 이름에서 곧바로 결정됩니다.

## 지금 있는 게임

2026-12-27의 목록입니다. 그 뒤의 이름과 소개는 각 게임 폴더의 `game.toml`에 있고, HeyDive의 게임 화면이 그것을 읽습니다.

- [Motorio](https://7bvcxz.github.io/gamo/motorio/): 얼어붙은 고원에서 고양이 작업자와 공장을 세우는 탑다운 자동화 게임. 하루가 끝나면 그날 모은 열이 정산되고, 공장과 온기는 다음 날로 이어집니다.
- [Momonium](https://7bvcxz.github.io/gamo/momonium/): 바다 위 2×2 섬에서 시작하는 세로형 경영 게임. 30초짜리 하루마다 작물이 팔리고, 섬은 한 칸씩 넓어지며, 일을 배운 모모들이 손을 대신합니다.
- [Windup](https://7bvcxz.github.io/gamo/windup/): 태엽 공방. 행동 하나(감기)·통화 하나(태엽 힘)·자라는 것 하나(공방)로, 죽은 공방을 살려 내는 것 자체가 즐거운지 확인하는 게임입니다.
- [Popcorn & Glory](https://7bvcxz.github.io/gamo/popcorn-glory/#factory): 3층 팝콘 공장. 세 실험으로 고른 ‘금색에서 떼기’ 위에, 부엌·포장·가게 세 층을 지나 손님에게 가는 팝콘의 흐름을 키웁니다. 출시 후보 0.48.1이 소유자의 결정을 기다립니다.
- [Snowball Relay](https://7bvcxz.github.io/gamo/snowball-relay/): 눈덩이를 한 번 가볍게 밀면 굴러가는 동안 눈을 모읍니다. 적게 만지고도 계속 자라는 느낌이 재미있는지 확인하려고 만든 증분 게임 프로토타입입니다.
- [Bubble Wrap Empire](https://7bvcxz.github.io/gamo/bubble-wrap-empire/): 뽁뽁이를 한 번 가볍게 누르면 터짐이 연쇄로 번집니다. 적게 만지고도 큰 파도가 이어지는 느낌이 재미있는지 확인하려고 만든 증분 게임 프로토타입입니다(Snowball Relay와 짝).
- [quadrillion corn](https://7bvcxz.github.io/gamo/quadrillion-corn/): 가을 옥수수밭을 걸으며 총 1조 개의 옥수수를 거두는 가로 화면 증분 게임(작업명). 시작부터 1조의 끝까지 플레이할 수 있는 개발 빌드이고, 이름은 임시입니다.
- [Gunslinger](https://7bvcxz.github.io/gamo/gunslinger/): 서부 총잡이 1대1 한방 대결. “대기 → 신호 → 순간 반응”이 반복 플레이할 만큼 재미있는지 한 가지만 확인하려고 만든 프로토타입입니다.
- [looproom](https://7bvcxz.github.io/gamo/looproom/): 한 화면에 한 방. 발견하는 재미와 회귀당하는 긴장이 함께 있을 때 “한 번 더”가 나오는지 확인하려고 만든 프로토타입입니다.
- [Nowhere](https://7bvcxz.github.io/gamo/nowhere/): 방과 방을 오가는 실험용 프로토타입. 벽에 닿으면 반대편에서 새 방이 시작됩니다.

## 어떻게 동작하나

`deploy-web.sh`가 각 게임을 Godot의 Web(WebAssembly) 타깃으로 내보내 `docs/<게임명>/`에 넣고, GitHub Pages가 `main` 브랜치의 `docs/`를 그대로 서비스합니다. 게임은 로그인 없이 주소로 바로 열립니다. `main`에 올라온 게임은 HeyDive의 게임 목록(`https://www.heydive.in/game`)에 저절로 등록됩니다.

빌드 파일에는 내용 해시가 붙습니다. GitHub Pages의 CDN이 파일을 수 분간 캐시하기 때문에, 고정된 이름의 파일만 쓰면 갱신해도 예전 빌드가 계속 보입니다. 배포할 때 고정 주소의 로더에 지금 빌드의 이름을 적어 넣고, 로더가 해시가 붙은 그 파일을 내려받습니다. 캐시된 로더가 이미 치운 빌드를 가리키면 같은 폴더의 `version.json`에서 지금 빌드를 찾습니다. 주소창은 `/gamo/<게임명>/`로 유지됩니다.

| 경로 | 무엇이 있나 |
| --- | --- |
| `<게임>/` | 게임의 Godot 프로젝트 소스. 이름과 소개는 그 안의 `game.toml` |
| `docs/` | GitHub Pages가 서비스하는 웹 빌드 |
| `tools/pages/` | `docs/`의 게임이 모두 온전한지 보는 명령 |
| `AGENTS.md` | 공동 작업 규칙의 단일 원본. Codex와 Claude가 함께 읽습니다 |
| `lessons/` | 이 저장소가 겪은 실수와 예방책, 주제별 |
| `Progress.md` | 저장소의 지금 상태. 지난 기록은 각 게임 폴더에 있습니다 |

## 설계 문서와 결정

게임별 설계는 게임 옆의 마크다운이 원본입니다. HeyDive가 `main`에 올라온 것을 읽어 소유자에게만 보여 주므로 옮겨 적은 사본이 없습니다. 무엇이 정해졌고 무엇이 열려 있는지는 HeyDive의 결정 화면에 모읍니다.
