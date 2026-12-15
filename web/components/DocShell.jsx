'use client';

import React, { useEffect, useRef, useState } from 'react';
import { site } from '../lib/links.js';

// The documentation layout, shared by every doc site in the repo: the top-level
// one and one per game. Each caller supplies its own nav, so the games get
// independent structures without three copies of a sidebar drifting apart.
//
// `nav` is a list of { group, items: [{ id, label, render }], links: [{ href, label }] }.

// Where a chosen page is: the top of the window beside the sidebar, or, on a phone where the sidebar stands above the
// article, the article itself (issue #229 review M1: a tap scrolled back to the sidebar's top and showed nothing new).
function toContent() {
  const main = document.querySelector('.main');
  if (main && main.getBoundingClientRect().top + window.scrollY > window.innerHeight / 2) main.scrollIntoView({ block: 'start' });
  else window.scrollTo({ top: 0 });
}

export function DocShell({ brand, subtitle, nav, home }) {
  const all = nav.flatMap((section) => section.items ?? []);
  // The first page, always, for the first render. Reading location.hash here is
  // what it used to do and it broke the static export outright -- an export
  // renders every page once on the server, where there is no window. The hash is
  // picked up immediately afterwards in an effect, so a shared link still opens
  // its own section; it just does so one paint later, which nobody can see.
  const [current, setCurrent] = useState(all[0]?.id);
  const items = useRef(all);
  items.current = all;
  useEffect(() => {
    const follow = () => {
      const wanted = window.location.hash.slice(1); const list = items.current;
      if (wanted && list.some((item) => item.id === wanted)) { setCurrent(wanted); toContent(); }
      else if (!wanted && list[0]) setCurrent(list[0].id);
    };
    follow();
    // Back and forward change the hash without a click: follow it, so every entry of the history is its own page
    // (issue #229). A link inside a page (`[see](#qa-time-scale)`) arrives the same way.
    window.addEventListener('hashchange', follow);
    return () => window.removeEventListener('hashchange', follow);
    // Once: the listener reads the latest nav through the ref.
  }, []);
  const page = all.find((item) => item.id === current) ?? all[0];

  const go = (id) => {
    setCurrent(id);
    window.location.hash = id;
    toContent();
  };

  return (
    <div className="shell">
      <nav className="sidebar">
        <p className="brand">
          <a href={home ?? site('/')}>{brand}</a> <span>{subtitle}</span>
        </p>
        {nav.map((section) => (
          <div className="group" key={section.group}>
            <p className="group-title">{section.group}</p>
            {(section.items ?? []).map((item) => (
              <button
                key={item.id}
                className="nav-item"
                aria-current={item.id === current}
                onClick={() => go(item.id)}
              >
                {item.label}
              </button>
            ))}
            {(section.links ?? []).map((link) => (
              <a className="nav-item" key={link.href} href={link.href}>
                {link.label}
              </a>
            ))}
          </div>
        ))}
      </nav>
      <main className="main">
        <article className="content">{page ? page.render() : null}</article>
      </main>
    </div>
  );
}
