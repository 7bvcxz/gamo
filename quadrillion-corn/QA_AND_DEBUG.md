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
