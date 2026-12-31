Step 50 (#283), 2026-12-31. Claude Code. 손은 모두 스크립트이고 사람이 듣고 판단한 것은 없다. 농장은 모두 고정 상황(FIXTURE)이다.

| 파일 | 무엇 | 어떻게 얻었나 |
|---|---|---|
| `robot_with_its_sound.mp4` | 21초, **소리 있음**: 가득 찬 로봇이 기계로 와서 붓고 가는 것, 밭에서 베는 것, 쉬라고 한 것과 다시 가는 것, 멈춘 화면 | `SIZE=960x540 tests/play.sh robot_sounds --movie`, 리눅스, 게임의 렌더러와 게임이 섞은 소리 그대로. 음악은 껐다 |
| `heard_in_the_film.json` | 조각마다 왼쪽·오른쪽의 크기와 꼭대기 | `tests/play/robot_heard.py`. `no_robot`부터 `left_40m`까지는 바람과 새와 기계를 뺐다 |
| `heard_in_the_browser.json` | 브라우저의 음성 스레드에서 잰 것과 새로 켜진 소리의 수 | `tests/web.sh workers`. 데스크톱 크로뮴, `right`는 **흉내 낸 터치**다. `peak`은 왼쪽 것이다 |
| `the_crate_goes_up.jpg` | 짐칸이 들려 기계 쪽으로 기우는 차례 | `tests/play.sh robot_frames`, 1280×720. 플레이어가 보는 눈이 아니라 옆에 둔 카메라 |
| `s23.json` | 실제 폰에서 로봇이 없을 때와 있을 때의 프레임 | Galaxy S23, Chrome, 릴리스 빌드. 폰은 소리를 줄여 두고 쟀다: 소리는 만들어지지만 귀로 듣지는 않았다 |
