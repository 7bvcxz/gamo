
## Step 21 — 전설 황금 옥수수 (v0.1.5)
- 평생 15개(`Defs.GOLDEN.cap`). [초안] 분배: tutorial 0 / farm_1 3 / farm_2 2 / farm_3 2 / farm_4 3 / Frontier 5. 농장 슬롯 k는 식물 id를 n등분한 k번째 구간의 해시 위치(`AreaGen.golden_ids`), Frontier 슬롯 k는 카탈로그 옥수수를 5등분한 k번째 구간의 고정 번호(`Frontier.golden_index`)를 집계 수확이 넘을 때 지급.
- 출처 ID: `plant:<uid>`(카탈로그 식물) / `frontier:<k>`만 유효, 그 외·16번째는 `_grant_golden`이 거부. 마일스톤·영역 보상·Frontier 영역 보상 제거(farm_4 보상은 corn_price +5 초안).
- 심기 단계는 일반 옥수수와 동일(색조·별 없음). 베면 일반 이삭 + 황금 이삭, 로봇이 베면 즉시 수거 + 알림 1회(`golden_found_by_robot`).
- 저장 스키마 10: 구 잔액을 최대 15, 카탈로그 슬롯에 결정적 매핑(`Sim.cap_golden`), 초과 재능 환불(Factory Key 유지), `.legacy.bak` 보관. Debug에서만 `golden.area_sources`, `migration`.
- 테스트: `tests/unit/test_golden.gd`(81), `tests/e2e/play_golden.mjs`(23), 게이트 전체. 한계: 구 저장 파일 실제 로드 시험 없음(함수 단위만), 효과음 재사용, 연속 프레임은 접근 구간.
