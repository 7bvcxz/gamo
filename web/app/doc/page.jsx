'use client';

import { site } from '../../lib/links.js';
import React from 'react';
import { DocShell } from '../../components/DocShell.jsx';
import { WhatIsGamo } from '../../components/content/WhatIsGamo.jsx';
import { SatisfactoryLevelDesign } from '../../components/content/SatisfactoryLevelDesign.jsx';
import { Markdown } from '../../components/Markdown.jsx';
import docGroups from '../../lib/generated/doc-groups.json';

// The shared groups (issue #229): QA and GAMO STUDIO, one page per Markdown file of qa-docs/ and gamo-studio/doc/.
// scripts/doc-groups.mjs builds them before every site build; nothing here names a page, so adding, renaming or
// removing one is a change to a Markdown file only. A group with no pages yet says where its pages go.
const SHARED = (docGroups.groups || []).map((g) => ({
  group: g.title,
  items: g.pages.map((p) => ({ id: p.id, label: p.label, render: () => <Markdown body={p.body} /> })),
  ...(g.pages.length ? {} : { links: [{ href: `https://github.com/7bvcxz/gamo/tree/main/${g.dir}`, label: `No pages yet: add Markdown to ${g.dir}/ →` }] }),
}));

// Repository-level documentation only. Each game's design docs now live under
// its own path -- /gamo/<game>/doc/ -- so a game can restructure its
// documentation without touching anyone else's, which is the whole point of
// splitting them.
const NAV = [
  {
    group: 'START',
    items: [{ id: 'what-is-gamo', label: 'What is Gamo?', render: () => <WhatIsGamo /> }],
  },
  {
    group: 'REFERENCE',
    items: [
      {
        id: 'satisfactory-level-design',
        label: 'Satisfactory 레벨 디자인',
        render: () => <SatisfactoryLevelDesign />,
      },
    ],
  },
  ...SHARED,
  {
    group: '게임별 문서',
    links: [
      { href: site('/motorio/doc/'), label: 'Motorio →' },
      { href: site('/momonium/doc/'), label: 'Momonium →' },
      { href: site('/windup/doc/'), label: 'Windup →' },
      { href: site('/popcorn-glory/doc/'), label: 'Popcorn & Glory →' },
      { href: site('/snowball-relay/doc/'), label: 'Snowball Relay →' },
      { href: site('/bubble-wrap-empire/doc/'), label: 'Bubble Wrap Empire →' },
      { href: site('/gunslinger/doc/'), label: 'Gunslinger →' },
      { href: site('/quadrillion-corn/doc/'), label: 'quadrillion corn →' },
      { href: site('/looproom/doc/'), label: 'looproom →' },
    ],
  },
  {
    group: 'LINKS',
    links: [
      { href: site('/'), label: '게임 목록 →' },
      { href: 'https://github.com/7bvcxz/gamo', label: 'GitHub →' },
    ],
  },
];


export default function Page() {
  return <DocShell brand="gamo" subtitle="docs" nav={NAV} />;
}
