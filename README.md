# Gamo

Godot으로 만든 게임들을 한 저장소에서 관리하고 브라우저에서 바로 열 수 있게 내보낸다.

- **게임**: 목록은 [HeyDive](https://www.heydive.in/game)(로그인), 빌드는 `https://7bvcxz.github.io/gamo/<게임>/`(로그인 없음). 무엇이 있는지는 [WHAT_IS_GAMO.md](WHAT_IS_GAMO.md)
- **작업 규칙**: [AGENTS.md](AGENTS.md). 일을 시작하기 전에 읽는다
- **지금 상태**: [Progress.md](Progress.md)
- **겪은 실수**: [lessons/](lessons/README.md)
- **공유 QA**: [qa-docs/](qa-docs/01-overview.md), **개발·검증 플랫폼**: [gamo-studio/](gamo-studio/README.md)

```bash
godot --path <게임>            # 실행
./deploy-web.sh <게임>         # docs/<게임>/ 에 Web 빌드
node tools/pages/check.mjs <게임>   # 공개된 게임이 모두 온전한지
```

자기 `tools/deploy.sh`가 있는 게임은 그것으로 배포한다.
