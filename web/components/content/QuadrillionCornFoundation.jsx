import React from 'react';

// What the game is now, what is only a decision, and what is still missing.
export function QuadrillionCornFoundation() {
  return (
    <article className="doc">
      <h1>quadrillion corn</h1>
      <p className="lede">
        가을 옥수수밭을 걸어 다니며 총 <b>1,000,000,000,000</b>개(1조)의 옥수수를 거두는 가로 화면 증분
        게임. <b>작업명</b>이며 이름은 임시입니다(영어 quadrillion은 10<sup>15</sup>라서 정확하지도 않습니다).
      </p>

      <h2>지금 무엇이 있나 (v0.1.14)</h2>
      <p>
        튜토리얼 → 첫 판매 · 업그레이드 → 도구 열 개 → 농장 네 곳 → 황금 옥수수 · 재능 → 팝콘 · 시즈닝 → 로봇 → 집계 Frontier까지,
        시작부터 10<sup>12</sup>의 끝까지 <b>플레이할 수 있습니다</b>. 조작은 오른쪽 아래 조이스틱 하나이고, 수확과 줍기는 가까이 가면
        저절로 됩니다.
      </p>

      <h2>도구</h2>
      <p>
        손 → 쇠스랑 → 갈퀴 → 칼 → 부메랑 → 진공청소기 → 유탄발사기 → 대포 → 레이저 대포 → 공습 → 대형 폭탄. 갈퀴와 진공은
        <b>줍기만</b>, 나머지는 <b>베기만</b> 합니다. 도구마다 움직임과 소리가 다르고, 날아가는 것은 옥수수가 베이는 순간에 닿습니다.
      </p>

      <h2>황금 옥수수</h2>
      <p>
        평생 열다섯 개뿐입니다. 심겨 있을 때는 보통 옥수수와 똑같이 보이고, 베어야 알 수 있습니다.
      </p>

      <h2>아트</h2>
      <p>
        제공된 시트(농부 · 옥수수 · 집 · 나무 · 길)와 두 개의 에셋 팩에서 고른 그림입니다. 무엇을 왜 골랐고 무엇을 버렸는지는
        저장소 <code>quadrillion-corn/tools/art/pack3_spec.py</code>에 원본 칸마다 적혀 있습니다. 농부의 바구니는 그림에 그려져 있어
        비어 있어도 차 보이고, 땅은 절차적으로 만든 타일입니다.
      </p>

      <h2>확인하지 못한 것</h2>
      <ul>
        <li>실제 휴대폰에서의 성능과 손맛. 측정은 헤드리스 브라우저(소프트웨어 렌더러)입니다.</li>
        <li>재미와 피로. 진행 속도는 규칙대로 플레이하는 봇으로 쟀고, 사람이 아닙니다.</li>
        <li>상용 출시 준비가 끝났다는 뜻이 아닙니다. 가격과 수치는 모두 <b>초안</b>입니다.</li>
      </ul>

      <h2>확정된 것 / 질문</h2>
      <ul>
        <li><b>확정</b>: 가로 모바일, 고정 쿼터뷰, 미리 렌더한 스프라이트, 총량 정확히 10<sup>12</sup>, 조이스틱 하나, 도구의 순서와 역할, 황금 옥수수 열다섯 개.</li>
        <li><b>질문</b>: 최종 이름, 마지막 농장이 끝난 뒤 Frontier를 기다리는 두 시간에 손으로 할 일을 둘지. 나머지는 설계 문서의 VISION에 있습니다.</li>
      </ul>

      <h2>설계 문서</h2>
      <p>
        저장소 <code>quadrillion-corn/design/</code>의 VISION · CORE_LOOP · ARCHITECTURE(Motorio 재사용 표) ·
        ART_DIRECTION · ART_PIPELINE · AUDIO_DIRECTION · PROGRESSION · CURRENT_STATE. 테스트 목록은{' '}
        <code>quadrillion-corn/TESTS.md</code>, 측정은 <code>quadrillion-corn/QA_AND_DEBUG.md</code>.
      </p>
    </article>
  );
}
