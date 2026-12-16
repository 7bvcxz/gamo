---
order: 140
label: Build & Release
id: build-release
---
# 빌드와 릴리스 게이트

규범 문서는 [RELEASE.md](../architecture/RELEASE.md)다. **Studio는 배포하지 않는다.**

## 배포 흐름

Studio는 빌드를 만들고, 검증하고, 게이트를 확인하고, 배포된 결과를 다시 확인한다. 배포 자체는 루트 규칙대로 사람이나
오너가 허락한 세션이 직접 한다.

1. 패치 버전을 올리고 커밋한다.
2. 그 커밋으로 빌드하고, 브라우저로 검증하고, QA를 돌리고, 롤백을 연습한 뒤 `release.verify`를 통과시킨다.
3. `./deploy-web.sh <게임>`을 실행한다.
4. `release.check-deployed`로 배포된 파일이 검증한 빌드와 같은지 확인한다.
5. 게임과 `docs/` 경로를 커밋하고 `main`에 push한다.
6. 공개 URL이 열리는지 확인한다.

`deploy-web.sh`는 게임 폴더에서 다시 export하므로, 배포된 팩은 검증한 빌드와 **다른 파일**이다. 그래서 배포 전과 후에
두 번 검증한다.

## 명령

- `build.export`: 깨끗한 커밋의 세션 사본으로 Studio 홈 안에 빌드를 만든다. 기본값은 작업 트리의 미커밋 변경을 무시한다.
  `include_dirty`로 변경을 복사하면 빌드는 **dirty**로 기록되고 릴리스될 수 없다. 매니페스트는 봉인되며 다음을 담는다.
  - 입력: 커밋, dirty 여부와 그 내용, 소스 트리, 엔진·템플릿 해시, 프리셋, 게임 버전
  - 출력 파일의 해시, 팩(읽혔는지, 금지 경로), 브리지
- `build.verify`: 다음을 확인하고 기록을 봉인한다.
  - 해시
  - 팩이 읽히고 Studio·테스트·어댑터가 없는지(팩 경로에는 `res://`가 없다)
  - QA·픽스처·개발 브리지가 모두 막혀 있는지, 게임이 스스로 정한 릴리스 규칙(Corn의 `DEV_BRIDGE`)을 지키는지
  - 로컬 HTTP의 Chromium(데스크톱과 모바일 에뮬레이션)에서 엔진이 시작되고, 캔버스가 그려지고, 첫 화면 뒤 8초 동안
    프레임이 계속 돌고, 그 사이 콘솔·페이지 오류가 없는지
  - `browser: false`로 검증한 기록은 릴리스에 세지 않는다.
- `release.verify`: 출력 해시, 봉인된 마지막 검증(브라우저 포함), 깨끗한 팩, 막힌 브리지, 같은 깨끗한 커밋과 같은
  소스 트리의 QA 게이트, 배포된 버전 +0.0.1, 통과한 롤백 연습을 확인한다. 하나라도 실패하면 `E_CHECK_FAILED`로 막힌다.
- `release.plan`: 버전 정책(패치 +0.0.1, minor·major는 오너가 요청한 곳을 `owner_request`로 남길 때만)과 배포 절차,
  그리고 그 게임에 QA 게이트가 있는지를 보여 준다. `0.1.12-rc`처럼 형식이 다른 버전은 추측하지 않는다.
- `release.rehearse`: 지금 배포된 것을 롤백 산출물로 저장하고, 후보를 넣었다가, 산출물로 되돌려 바이트 단위로 같은지
  확인한다. 기록은 봉인된다. `deploy-web.sh` 자체를 연습하는 것은 아니다.
- `release.check-deployed`: `deploy-web.sh`가 쓴 팩이 검증한 빌드의 파일을 바이트 단위로 같은 순서로 담는지, 버전이 같은지,
  배포된 `game-<해시>.html`이 Chromium에서 도는지 확인한다.

## 게임별 브리지 (2026-12-16)

| 게임 | 찾은 것 | 판정 |
|---|---|---|
| Quadrillion Corn | `?qa=fixture`가 `DEV_BRIDGE`(true) 뒤에 있다. Defs.gd가 스스로 "릴리스에서는 false"라고 정했다 | `DEV_BRIDGE`가 false가 될 때까지 실패 |
| Popcorn Glory | `?dev=1`이 아무 조건 없이 dev 훅을 연다 | 실패 |
| Windup | `?dev=1`이 아무 조건 없이 dev 훅을 연다 | 실패 |
| Momonium | `window.MOMONIUM_E2E`: 페이지 스크립트만 열 수 있다 | 통과 |
| Motorio | `debug_unlock` 등 디버그 키를 누구나 누를 수 있다 | 실패 |

Studio는 게임을 고치지 않는다. 브리지를 막는 일은 각 게임의 몫이다. 공개 게임에는 아직 QA 게이트가 없어서
`release.verify`는 모든 실제 게임을 `qa-gate`에서 막는다.

## 공개 여부

Studio의 레퍼런스와 중첩 프로젝트는 공개 게임이 아니다. 게임 목록에 들어가지 않는다. 중첩 프로젝트(momonium Fun Lab)는
자기 `tools/deploy.sh`로 `docs/<게임>-<폴더>/`에 배포된다.

## 검증 결과

깨끗한 클론에서 돌린 수락 검사의 결과와 증거는 `Progress.md`와 `~/Workspace/gamo-studio-artifacts/step26fix/`에 있다.

- 같은 커밋을 두 번 빌드하면 바이트가 같다.
- 결함을 심은 커밋은 QA 게이트가 실패하고 릴리스가 막힌다. dirty 빌드와 브라우저 없이 검증한 빌드도 막힌다.
- `_ready`에서 종료하는 게임과 시작 3초 뒤 오류를 내는 게임은 브라우저 검사에서 실패한다.
- Corn은 자기 규칙대로 판정된다. `DEV_BRIDGE`를 뒤집으면 판정도 뒤집힌다.
- 스크래치 클론에서 `deploy-web.sh windup`을 돌린 결과가 검증한 빌드와 같았고, 바뀐 폴더로 배포하면 그 파일을 짚어 실패했다.
- Studio 없이 순수 엔진으로 만든 빌드는 팩 안의 파일이 Studio 빌드와 바이트 단위로 같다. export 제외 파일을 빼면 팩 전체가 같다.
- `deploy-web.sh`와 사이트의 게임 탐색은 바뀌지 않았다.

## CI

`tools/ci/ci.sh`는 로컬과 `.github/workflows/gamo-studio.yml`에서 같은 단계를 돌린다. 워크플로는 Studio를 건드린 PR과
수동 실행에서만 돌고, 권한은 읽기뿐이다. Godot은 CI 홈 안의 XDG 폴더만 쓴다. GitHub에서는 아직 한 번도 돌지 않았다.
