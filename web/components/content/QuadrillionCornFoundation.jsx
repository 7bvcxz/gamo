import React from 'react';

// The foundation phase is documented as one: what exists, what is only a
// decision, and what is still missing. No gameplay is claimed.
export function QuadrillionCornFoundation() {
  return (
    <article className="doc">
      <h1>quadrillion corn</h1>
      <p className="lede">
        가을 옥수수밭을 걸어 다니며 총 <b>1,000,000,000,000</b>개(1조)의 옥수수를 거두는 가로 화면 증분
        게임. <b>작업명</b>이며 이름은 임시입니다(영어 quadrillion은 10<sup>15</sup>라서 정확하지도 않습니다).
      </p>

      <h2>지금 무엇이 있나</h2>
      <p>
        <b>기반 공사 단계(개발 빌드)입니다. 게임플레이는 아직 없습니다.</b> 플레이 링크를 열면 개발 빌드
        표시와 이동하는 점 하나, 입력·시계·터치 경로를 확인하는 셸이 보입니다. 사용자의 검토와 승인을 받기
        전에는 게임플레이로 넘어가지 않습니다.
      </p>

      <h2>기반 관문(Foundation Gate)</h2>
      <p>
        Step 01~07의 기반 공사가 끝나 <b>관문을 통과했습니다</b>(단위 테스트 16개, 실제 브라우저 스위트 9개:
        터치·오디오 출력 신호·저장·손상 복구·3,000주 렌더·150초 soak 포함). 다만 측정은 이 개발 머신의 헤드리스
        브라우저이고 <b>실제 폰은 아직 확인하지 못했습니다.</b> 사용자의 기반 검토와 명시적 승인 전에는 게임플레이
        (수확·줍기·판매·튜토리얼)를 만들지 않습니다.
      </p>

      <h2>아트 (Step 03)</h2>
      <p>
        제공된 스프라이트 시트(농부 · 옥수수 · 집/상자/나무/길 타일)를 <b>측정해서</b> 게임용으로 처리했습니다.
        시트 두 장은 RGBA인데 실제 투명이 없어 색으로 배경을 걷어냈고, 이어지지 않던 길 타일은 출구를 맞췄습니다.
        풀·흙 타일은 제공 시트에 없어 <b>임시(placeholder)</b>이며, 캐릭터는 <b>한 방향</b>뿐입니다. 울타리 ·
        문 · 열쇠 · 도구 · 팝콘 기계 에셋은 아직 없습니다. 카메라는 레퍼런스에 맞춰 고도 30°/요 40°로 잡았고,
        이슈의 &lsquo;더 가파른&rsquo; 표현과 달라 사용자 결정을 기다립니다.
      </p>

      <h2>현재 상태 (Step 18 핸드오프)</h2>
      <p>
        튜토리얼 → 첫 판매 · 업그레이드 → 장비 → 구역 선택 진행 → 황금 옥수수 · 재능 → 팝콘 · 시즈닝 → 수확 · 수집 · 운반 로봇
        → 집계 Frontier(10<sup>12</sup> 정확 완료 1회)까지 <b>플레이할 수 있습니다</b>. 모든 수치는 <b>초안</b>이며,
        <b>실제 휴대폰은 측정하지 않았고</b>(헤드리스 소프트웨어 GL 측정) 재미 · 피로 같은 주관 평가도 하지 않았습니다.
        아트는 폴리곤 플레이스홀더입니다. 이것은 개발 핸드오프이며 상용 출시 준비 완료가 아닙니다. 증거와 한계, 다음 우선순위는
        저장소 <code>quadrillion-corn/design/HANDOFF.md</code>.
      </p>

      <h2>확정된 것 / 초안 / 질문</h2>
      <ul>
        <li><b>확정</b>: 가로 모바일, 고정 쿼터뷰, 미리 렌더한 스프라이트, 총량 정확히 10<sup>12</sup>, 오른쪽 아래 조이스틱 하나(버튼 없음), 수확·줍기는 근접 자동.</li>
        <li><b>초안</b>: 튜토리얼 한정 자동 입금과 HP 1(소프트락 해결안), 업그레이드 곡선, 구역 해금.</li>
        <li><b>질문</b>: 최종 이름, 콤바인의 역할, 되돌릴 수 없는 재능 등. 설계 문서의 VISION에 모아 두었습니다.</li>
      </ul>

      <h2>설계 문서</h2>
      <p>
        저장소 <code>quadrillion-corn/design/</code>의 VISION · CORE_LOOP · ARCHITECTURE(Motorio 재사용 표) ·
        ART_DIRECTION · AUDIO_DIRECTION · PROGRESSION · CURRENT_STATE. 테스트 목록은{' '}
        <code>quadrillion-corn/TESTS.md</code>.
      </p>
    </article>
  );
}
