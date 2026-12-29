# 공개

**0.1.0을 2026-12-29에 공개했다.** 소유자가 승인한 곳: <https://github.com/7bvcxz/gamo/issues/246#issuecomment-8179762993>. 게임은 <https://7bvcxz.github.io/gamo/quadrillion-corn-3d/>에서 로그인 없이 열리고, HeyDive의 자리는 <https://www.heydive.in/game/gamo/quadrillion-corn-3d>(소유자만)이다.

## 등록한 것

| 칸 | 값 |
|---|---|
| 폴더, 주소, Studio id | `quadrillion-corn-3d` |
| 이름 (저장 폴더의 이름이기도 하다) | `Quadrillion Corn (3D)` |
| 소개 | 옥수수밭 한가운데서 손으로 길을 내고, 팝콘을 팔아 밭을 통째로 베는 1인칭 게임입니다. |
| 확인하려는 것 | 눈앞을 막은 옥수수를 베어 길을 여는 일이, 도구가 커지는 동안 계속 하고 싶은가 |
| 저장 | 브라우저 `user://quadrillion-corn-3d_save.json`. 2D 게임 `quadrillion-corn`과 이름도 자리도 다르다 |

이름을 바꾸면 저장 폴더도 바뀐다. 공개했으므로 바꾸지 않는다: 플레이어의 저장이 사라진다.

## 올린 순서

승인이 적힌 곳(이슈 댓글의 주소나 결정 번호)이 `<승인>`이다.

```bash
cd gamo-studio
node bin/gstudio game.register --game quadrillion-corn-3d --name "Quadrillion Corn (3D)" --blurb "<소개>" --question "<확인하려는 것>" \
     --approved "<승인>" --expected-revision <64개의 0> --allow authoring --dry-run     # 나온 revision으로 --dry-run 없이 한 번 더
cd .. && ./deploy-web.sh quadrillion-corn-3d
node tools/pages/check.mjs quadrillion-corn-3d
git switch main && git merge quadrillion-corn-3d && git push origin main                # docs/quadrillion-corn-3d, 게임 폴더, 어댑터
```

다음 판부터는 `game.register`를 빼고 `./deploy-web.sh`부터 한다.

그다음 공개 주소에서 게임이 켜지는지 실제 브라우저로 보고, 10분 뒤 HeyDive의 목록에 `Hold`로 나타나는지 본다. 손으로 등록하지 않는다.

## 알고 있는 것

- **사람이 해 보지 않았다.** 모든 시간과 수는 자동 손의 기록이다. `PLAYTEST.md`가 첫 순서다.
- 정해지지 않은 셋(`design/DESIGN.md`의 `[질문]`): 팝콘 총은 옥수수를 베지 않는다. 값 +0.3% 밭은 안에 있는 동안 쓸 곳이 없다. 다 산 뒤에는 남은 밭과 +0.3%뿐이다.
- 해 본 기기는 리눅스(그래픽카드 없이 CPU로 그림), 헤드리스 Chromium, Galaxy S23(Chrome과 디버그 앱)이다. **아이폰, Safari, Firefox, 그래픽카드가 있는 PC의 브라우저, 게임패드는 해 보지 않았다.**
- 업그레이드 화면의 드로 콜이 229까지로 초안 기준 200을 넘는다. S23의 Chrome에서는 다 산 나무를 띄운 채 60 fps다(가장 긴 프레임 25–50 ms).
- 안드로이드 앱은 디버그 빌드뿐이다. 출시용 서명 키와 스토어 계정은 소유자의 것이다. 앱의 이름표 `com.heydive.quadrillioncorn3d`는 `[초안]`이고, 스토어에 올린 뒤에는 바꿀 수 없다.
- 소리는 수로 만든 14개다. 음악은 없다.
