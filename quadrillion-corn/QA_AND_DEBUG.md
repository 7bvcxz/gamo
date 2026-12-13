## Step 25 — GridPack v03 도구 아이콘 통합 (v0.1.9)
- 출처: Drive `06_Gamo/01_QuadrillionCorn/QC_GridPack_v03.zip`(7,497,815 B), manifest v03 "normalized candidates; in-engine validation pending". rclone(`gdrive:`)으로 내려받음(공개 링크는 로그인 페이지만 반환).
- **채택**: `02_tool_icons.png`(512x384, 셀 128x128, 11개) → `assets/art/gridpack/` + 매니페스트 발췌 `tool_icons.json`(출처·해시·콘텐츠 사각형). Tools 탭 카드의 아이콘으로 사용(손 제외 10개; Hand는 카드가 없음). 도구 ID→아이콘 ID 매핑은 `Hud.ICON_ID`. 그려진 픽셀 영역(content_rect)만 비율 유지로 맞춰 그림(늘리지 않음), 128→약 44px 축소이므로 mipmaps + LINEAR_WITH_MIPMAPS(HUD 캔버스). 살 수 없는 도구는 투명도 55%.
- 검증: `tools/art/check_gridpack.gd` — 파일 SHA-256, 아틀라스 크기, 셀별 콘텐츠 경계=매니페스트(1~2px 허용; giant_bomb 1px 차이), 투명 여백 ≥ 7, 셀 밖으로 번짐 없음 → PASS(11/11).
- **미채택(보류) 및 이유**: `03_handheld_tools`/`04_large_tools`(월드 스프라이트) — 손 잡는 지점(grip)·방향·구운 효과 주석이 없고 Step 19 가슴 앵커와 맞춰야 하므로 이번에는 기존 절차적 손 그림/효과 유지(Step 23). `01_character_*`(포즈 후보, 바구니 구움·방향 미검증), `05_crop_states`(흙 구움), `11_projected_tiles_REFERENCE`(참고 전용), `12_robots`, `13~16`(공장/물류/건물/소품), `17_fx`, `06`~`10`, `07` — 이번 단계에서 통합·검증하지 않음(현재 더 나은/검증된 에셋 유지).
- 한계: 실기기 시험 없음. 월드 스케일(960x540 논리 해상도에서 카테고리별 크기) 검증은 아이콘(UI)에 한정. 팩 전체 통합은 미완.

## Step 24 — 밸런스·적대적 시험·성능 게이트 (v0.1.8)
- 처리량 곡선(`tools/throughput_curve.gd`, 농장 1 밀집 구역 60초, 업그레이드 레벨 0, 옥수수 $1, 순간이동 이동 시간은 청구하지 않음; 초안):

| harvest | collect | cut/min | ears/min | $/min (corn $1) | cost to reach (cents, cumulative) | payback of last purchase (min) |
|---|---|---|---|---|---|---|
| hand | hand | 20 | 20 | 20 | 0 | - |
| pitchfork | hand | 54 | 53 | 53 | 15000 | 4.5 |
| pitchfork | rake | 66 | 66 | 66 | 35000 | 15.4 |
| knife | rake | 122 | 122 | 122 | 95000 | 10.7 |
| boomerang | rake | 140 | 137 | 137 | 195000 | 66.7 |
| boomerang | vacuum | 379 | 379 | 379 | 445000 | 10.3 |
| grenade | vacuum | 600 | 584 | 584 | 1045000 | 29.3 |
| cannon | vacuum | 819 | 792 | 792 | 2545000 | 72.1 |
| laser | vacuum | 927 | 622 | 622 | 5045000 | - |
| airstrike | vacuum | 989 | 659 | 659 | 10045000 | 1351.4 |
| giant_bomb | vacuum | 1507 | 993 | 993 | 22045000 | 359.3 |

- 재가격(초안, 센트): pitchfork 15000, rake 20000, knife 60000, boomerang 100000, vacuum 250000, grenade 600000, cannon 1.5M, laser 2.5M, airstrike 5M, giant bomb 12M. Step 23 대비: 초반 회수를 5~15분대로 낮췄고 후반 도구 위력(반경·수량·속도)을 올렸다. Vacuum은 줍기 병목을 줄이도록 +8개·+1.5/s. 옛 도구 ID는 도구를 그대로 가진 채 이관(옛 가격이 더 비쌌음).
- 한계(정직): 후반(laser 이후) 도구의 회수 시간은 업그레이드 0 기준으로 여전히 수백 분이다(Corn Price 레벨·로봇·Frontier가 곱해지는 것을 이 표는 포함하지 않는다). 줍기 병목 때문에 도구를 올려도 ears/min이 선형으로 늘지 않는다.
- 실제 새 플레이(play_farm): 튜토리얼 106초, 첫 판매 139초, 농장 10분 동안 $160(손만) → 첫 업그레이드(~$12)는 약 3분, 피치포크($150)는 손만으로 약 9~10분 지점. 황금 첫 발견 시간은 이번에 측정하지 않았다.
- 적대적 시험 `tests/unit/test_tool_adversarial.gd`(35): 청크 경계를 가로지르는 대형 공격(중복 대상 없음·상한 48), 플레이어+수확 로봇+수집 로봇+Chain+폭탄 동시, 마지막 작물, 가득 찬 바구니(드롭 유지·여유가 생기면 수거), 스윙 중간 저장→로드, 동일 설정 두 번 실행 시 같은 상태 해시, 폭탄 1분 이동 중 틱당 이벤트 상한.
- 미구현: 선택적 카메라 흔들림/모션 감소, 도구별 전용 효과음(기존 소리 재사용), 황금 발견 전용 VFX 재검토, 실기기 시험.

## Step 23 — 수확 도구 사다리 (v0.1.7)
- 순서(확정): Hand → Pitchfork → Rake → Knife → Boomerang → Vacuum Cleaner → Grenade Launcher → Cannon → Laser Cannon → Airstrike → Giant Bomb. 역할(확정): **Rake·Vacuum = 수집 전용**(slot pickup, 베지 않음), **나머지 8개 = 수확 전용**(slot harvest, 줍지 않음), Hand = 두 슬롯 모두(기본 스케줄러 둘). 새로 산 도구는 자기 슬롯만 자동 장착.
- 가격 [초안] 40k/70k/150k/300k/500k/900k/1.8M/4M/9M/25M cents. 옛 ID 매핑(`Defs.LEGACY_TOOLS`): sickle→pitchfork, power_cutter→knife, corn_vacuum→vacuum, combine→grenade — **가격이 같아** 보유 가치가 그대로(재구매·환불 없음). 스키마 12가 저장의 보유/장착 ID를 매핑한다.
- 발자국(`pattern`, `Sim._choose_plants`): poke/arc = 가장 가까운 N그루, boomerang = 같은 대상에 되돌아오는 2차 타격(`boomerang_back`), burst = 첫 대상 주변 원(grenade 1.3, cannon 1.6), line = 플레이어에서 대상 방향 폭 0.5 띠, strike = 5개 원(십자), wave = 반경 3.0. 모두 실제 서 있는 식물만, 안정 순서, `harvest_amount`와 `PATTERN_MAX_TARGETS`(48)로 제한. 타격은 기존 HP/컷/드롭 원장 그대로, 판매에 직접 영향 없음.
- 표시: Tools 탭이 HARVEST(2열)와 COLLECT(1열)로 나뉘고 "ACTIVE NOW"가 두 슬롯의 활성 도구와 대상 수를 보여 준다. 손에 든 그림 8종 + 효과(부메랑 곡선·유탄/대포 궤적과 지면 원·레이저 빔·공습 그림자와 원 5개·대형폭탄 씨앗과 확장 파동)는 절차적 임시 아트(완성 아트 아님). 시뮬레이션은 타격을 `HARVEST_HIT_DELAY`에 한 번에 적용하고, 파동의 확장은 표시만 한다.
- 증거 도구: `tests/e2e/capture_fx_demo.mjs`(**fixture `fx_demo`** 로 모양을 재생, 시뮬레이션 변경 없음, 18프레임 연속), `capture_tool_fx.mjs`.
- 테스트: `tests/unit/test_tool_ladder.gd`(110), `test_equipment.gd`(137), `tests/e2e/play_tools.mjs`(62), `play_equipment.mjs`(37).
- 한계: Boomerang 되돌림은 2차 타격만(화면의 곡선은 표시), 효과음 재사용, 드라이브 에셋 팩은 Step 25에서 통합, 도구별 속도·가격은 초안(측정 표는 보고서).

## Step 22 — 재능 트리 (v0.1.6)
- 노드 10개, 비용 1–4, 총 26 > 평생 15점 [초안 전부]. 열: 물류(Corn Magnet 2 → Deep Basket 3), 경제(Critical Sale 2 → Pop Mastery 3 → Parallel Pans 3), 수동(Overkill 1 → Chain Harvest 2 → Shockwave 3), 자동화(Overclock 3; Grand Finale 4는 Shockwave + Overclock 필요). `Defs.TALENTS`의 `req`가 선행 조건, 순서는 선행 먼저.
- 효과(모두 실제 식물에만, 1단계만, 스윙당 상한): Chain = 컷 뒤 1그루 추가 타격, Shockwave = 8번째 스윙마다 사거리 내 최대 8그루, Finale = 20번째 스윙마다 1.5배 사거리 최대 12그루 2배 피해(같은 스윙이면 Finale만), Deep Basket = 용량 +60, Pop Mastery = 팝콘/시즈닝 가격 ×130%(옥수수는 안 만듦), Parallel Pans = 가공 단계 ×60% 시간, Overclock = 로봇 move/speed/loading ×125%(수확량·가격은 그대로). 황금 옥수수를 늘리는 효과는 없다.
- Factory Key / Seasoning은 재능이 아니다: 첫 농장을 떠나면 팝콘 기계, 두 번째를 떠나면 시즈닝(`Sim.processor_active/seasoning_on`). 스키마 11: 구 저장의 두 재능은 `unlocks`로 바뀌어 기계가 유지되고 점수가 환불된다(`legacy_converted`, 실제 스키마 10 파일 로드 시험 있음).
- 되돌리기: 카드 탭으로 환불(다른 재능이 필요로 하면 거부), 무료 Respec 버튼은 지불한 점수를 정확히 돌려준다(보유 + 사용 = 획득 불변). 바구니가 작아질 용량보다 많이 들어 있으면 Deep Basket 해제/Respec은 거부되어 아무것도 잃지 않는다.
- 탭에서 평생 수집 `Found x/15`와 미사용 `Unspent`가 따로 보인다. Debug `golden.tree`, `total_tree_cost`, `capacity`, `legacy_converted`.
- 3개 15점 빌드 비교(`tools/talent_builds.gd`, 같은 60초 수동 플레이): manual 690 vs 없음 450 plants, economy 팝콘 195c·단계 27틱, automation 로봇 ×1.25 + 540 plants. 수치는 초안. 미구현: Boomerang, Remote Sale, Bottomless 외 후보 노드.
- 테스트: `tests/unit/test_talent_tree.gd`(184), `tests/e2e/play_talents.mjs`(31, 데스크톱 1280x720 + 작은 가로 844x390), 게이트 전체.


## Step 21 — 전설 황금 옥수수 (v0.1.5)
- 평생 15개(`Defs.GOLDEN.cap`). [초안] 분배: tutorial 0 / farm_1 3 / farm_2 2 / farm_3 2 / farm_4 3 / Frontier 5. 농장 슬롯 k는 식물 id를 n등분한 k번째 구간의 해시 위치(`AreaGen.golden_ids`), Frontier 슬롯 k는 카탈로그 옥수수를 5등분한 k번째 구간의 고정 번호(`Frontier.golden_index`)를 집계 수확이 넘을 때 지급.
- 출처 ID: `plant:<uid>`(카탈로그 식물) / `frontier:<k>`만 유효, 그 외·16번째는 `_grant_golden`이 거부. 마일스톤·영역 보상·Frontier 영역 보상 제거(farm_4 보상은 corn_price +5 초안).
- 심기 단계는 일반 옥수수와 동일(색조·별 없음). 베면 일반 이삭 + 황금 이삭, 로봇이 베면 즉시 수거 + 알림 1회(`golden_found_by_robot`).
- 저장 스키마 10: 구 잔액을 최대 15, 카탈로그 슬롯에 결정적 매핑(`Sim.cap_golden`), 초과 재능 환불(Factory Key 유지), `.legacy.bak` 보관. Debug에서만 `golden.area_sources`, `migration`.
- 테스트: `tests/unit/test_golden.gd`(81), `tests/e2e/play_golden.mjs`(23), 게이트 전체. 한계: 구 저장 파일 실제 로드 시험 없음(함수 단위만), 효과음 재사용, 연속 프레임은 접근 구간.
