'use client';

import React from 'react';
import { game, site } from '../../../lib/links.js';
import { DocShell } from '../../../components/DocShell.jsx';
import { QuadrillionCornFoundation } from '../../../components/content/QuadrillionCornFoundation.jsx';

const NAV = [
  {
    group: '기반',
    items: [{ id: 'poc', label: '기반의 현재 상태', render: () => <QuadrillionCornFoundation /> }],
  },
  {
    group: '링크',
    links: [
      { href: game('/quadrillion-corn/'), label: '플레이 →' },
      { href: site('/doc/'), label: '저장소 문서 →' },
      { href: site('/'), label: '게임 목록 →' },
    ],
  },
];

export default function Page() {
  return <DocShell brand="quadrillion corn" subtitle="Foundation" nav={NAV} home={game('/quadrillion-corn/')} />;
}
