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
