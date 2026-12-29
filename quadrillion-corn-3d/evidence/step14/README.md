Step 14 (#247), 2026-12-29.

- `s23_two_thumbs.json`: 실제 Galaxy S23의 Chrome에서 두 엄지를 번갈아 움직였을 때 손가락마다 무엇이 왔는가. 엔진의 이동량 101개 가운데 98개가 그 손가락의 것이 아니었다(가장 큰 것 1,268 단위). 고친 빌드에서 시선은 맞다. 터치는 USB로 Chrome의 터치 입력에 넣은 것이고 사람의 엄지가 아니다.
- `browser_thumbs.json`: 데스크톱 Chromium의 폰 흉내(`tests/web.sh thumbs`)에서 장면마다의 기록. 고치기 전의 시선 오차 셋도 함께 적었다.
