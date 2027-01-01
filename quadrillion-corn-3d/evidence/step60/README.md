# Step 60 (#293)

게임이 직접 그린 화면과 게임이 직접 낸 소리다. 손은 정해 둔 대로 움직인 것이고(scripted), 그리기는 K12의 소프트웨어 그리기다. 진짜 폰의 것이 아니다.

- `pure_corn.mp4`, `monochrome.mp4`, `tiny_clay_farm.mp4`: 앞의 테마들과 같은 손으로 찍은 49초. 한 프레임씩 그려 모은 것이라 매끄러움은 성능을 말하지 않는다.
- `pure_corn.jpg`, `monochrome.jpg`, `tiny_clay_farm.jpg`: 자리마다의 그림 열여섯.
- `cards.jpg`: 고르는 화면의 카드 그림 여덟 장(기본 테마의 것은 게임 안에 있다). Step 59의 검토 뒤에 모두 다시 찍었다.
- `heard.json`: 영상의 소리를 열두 부분으로 나눠 기본 테마와 견준 것. 잘리는 곳이 없고 어느 부분도 두 배로 크지 않다. 가장 큰 차이는 Pure Corn 3.3 dB, Monochrome 5.4 dB, Tiny Clay Farm 2.3 dB이고 셋 다 음악만 나는 지도 화면이다(기본 테마의 음악이 그때 조용하다). Monochrome의 것은 낮은 음이 많은 곡이라 수가 크다. **잰 것이지 들어 본 것이 아니다.**
- `evidence/step59/`의 그림 석 장도 같은 날 다시 찍었다(빛을 낮추고 QA가 찾은 것을 고친 뒤). 거기의 영상은 고치기 전의 것이다.

| `THEME=… tests/play.sh profile` (아홉 자리의 가장 큰 값) | 드로 콜 (한도 220) | 삼각형 (한도 200,000) | 묶음 (한도 5 MB) | 브라우저에서 처음 입기 |
|---|---|---|---|---|
| Pure Corn | 214 | 180,343 | 3.40 MB | 6.9초 |
| Monochrome | 216 | 192,439 | 4.26 MB | 6.7초 |
| Tiny Clay Farm | 212 | 188,251 | 3.94 MB | 5.9초 |

| 한 색이 끝까지 찬 점의 비율 (HUD 밖) | 마당 | 옥수수 |
|---|---|---|
| Golden Harvest | 1.9% | 1.4% |
| Corn Laboratory | 11.1% | 6.4% |
| Corn Odyssey | 20.9% | 5.2% |
| Corn Sketchbook | 11.9% | 4.8% |
| Pure Corn | 16.1% | 8.2% |
| Monochrome | 1.5% | 1.7% |
| Tiny Clay Farm | 19.4% | 6.7% |

밝은 테마의 남은 것은 해를 받는 가까운 잎이다. 처음에는 47%까지였다(Step 59의 검토).
