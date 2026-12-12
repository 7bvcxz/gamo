# Step 18 증거 인덱스 (실제 실행 산출물, 생성 이미지 아님)

환경: AMD Ryzen 7 H 255 (16 스레드), 헤드리스 Chromium 소프트웨어 GL, 호스트는 다른 세션과 공유(load 10+). **실제 휴대폰 아님. 터치는 CDP 에뮬레이션.**

| 구간 | 증거 |
|---|---|
| 초반 (튜토리얼 100개·열쇠·문, 첫 판매) | `../step09/`, `../step10/` 스크린샷·report.json, `playability/play_tutorial.log` 21/21 |
| 초중반 (수확·줍기·업그레이드·장비) | `../step08/`, `../step11/`, `../step12/`, `playability/play_harvest.log` 40/40, `play_upgrades` 31/31, `play_equipment` 37/37 |
| 중반 (구역 선택·황금·팝콘·시즈닝) | `../step13/`–`../step15/`, `playability/play_progression` 20/20, `play_golden` 20/20, `play_processor` 19/19, `play_farm` 12/12 |
| 후반 (로봇·창고·Frontier·세계 완료) | `../step16/`, `../step17/`(스크린샷 80–84, `soak17.json`, `projection.json`), `playability/play_robots` 19/19, `play_frontier` 18/18 |
| 장시간 | `../step17/soak17.json`(30분 실시간), `stress18.json`(시뮬레이션 2시간, 벽시계 50초) |
| 게이트 | `playability/*.log`(Playability Gate), `foundation/`(Foundation Gate), 깨끗한 체크아웃 단위 30/30 |
