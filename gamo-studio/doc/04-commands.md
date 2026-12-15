---
order: 40
label: CLI & commands
id: commands
generate: command-index
---
# CLI와 명령 레퍼런스

모든 Studio 기능은 레지스트리 명령이다. 아래 목록은 레지스트리가 생성하는 레퍼런스에서 **빌드할 때마다** 읽어 만든다 — 여기에 없는 명령은 존재하지 않는다.

## 쓰는 법

```
cd gamo-studio
bin/gstudio help                                  # 명령 목록
bin/gstudio help scenario.run                     # 한 명령의 입력·출력·예제
bin/gstudio daemon.start                          # 세션을 쓰는 명령은 데몬이 필요하다
bin/gstudio session.start --project gamo-studio-reference-sandbox --mode step --include-dirty
bin/gstudio scenario.run --project gamo-studio-reference-sandbox --id completion
bin/gstudio timescale.run --project gamo-studio-reference-sandbox --suite reference-matrix --allow fixture
```

- 출력은 항상 JSON 봉투 하나다(`--ndjson`이면 한 줄). 오류는 코드(`E_SCHEMA`, `E_PERMISSION` 등)와 함께 돌아온다.
- 권한은 명령마다 정해져 있다. 테스트 도움(픽스처)은 `--allow fixture`, 데이터 쓰기는 `--allow authoring`이 있어야 한다.
- 모든 호출은 로그로 남고 배치로 다시 실행할 수 있다(`gstudio batch`).

## 명령 목록 (생성됨)
