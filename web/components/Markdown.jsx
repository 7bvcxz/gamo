'use client';

import React from 'react';
import { site } from '../lib/links.js';
import { diagramKey } from '../lib/diagram-key.mjs';
import diagrams from '../lib/generated/diagrams.json';

// A very small markdown renderer, for the design documents.
//
// Not a library: the site is a static export with no dependencies beyond Next
// itself, and what these documents use is a short list -- headings, paragraphs,
// lists, fenced code, tables, blockquotes, and inline bold and code. Pulling in
// a parser to render six files would be a larger commitment than writing the
// eighty lines that cover them.
//
// It renders what it understands and passes anything else through as text, so a
// document that starts using something new degrades to plain text rather than
// disappearing.
//
// Two additions for pictures (2026-09-29):
//   - an image alone on its line, `![caption](path)`, is a figure. A relative
//     path is a file next to the design documents (motorio/design/captures/...),
//     which design-to-json copies to /motorio/design/; `/...` is a site path.
//   - a ```mermaid block is shown as the picture scripts/mermaid-render.mjs drew
//     for it, found by `diagramKey` of its text. Not rendered yet (or changed
//     since), it shows its source -- visible, never missing.

function imageSrc(path) {
  if (/^https?:\/\//.test(path)) return path;
  if (path.startsWith('/')) return site(path);
  return site(`/motorio/design/${path.replace(/^\.\//, '')}`);
}

// A link's target, or null when it is not one this site follows: `#id` stays on the page (the doc shell follows the
// hash), `/path` is a site path, http(s) and mailto leave the site. Anything else (a relative file, a javascript:
// URL) is shown as text: the shared doc groups resolve their relative links at build time (scripts/doc-groups.mjs).
function linkTarget(href) {
  if (href.startsWith('#')) return { href, external: false };
  if (href.startsWith('/')) return { href: site(href), external: false };
  if (/^(https?:\/\/|mailto:)/.test(href)) return { href, external: true };
  return null;
}

function inline(text, keyBase) {
  // Bold, code, links and bare URLs, in one pass, so `**a `b` c**` does not need nesting rules this does not have.
  // Split keeps the delimiters, and the shape tells us which kind each fragment is.
  const parts = String(text).split(/(\*\*[^*]+\*\*|`[^`]+`|\[[^\]]+\]\([^)\s]+\)|https?:\/\/[^\s)<>]+[^\s)<>.,;:])/g);
  return parts.map((part, index) => {
    const key = `${keyBase}-${index}`;
    const link = part.match(/^\[([^\]]+)\]\(([^)\s]+)\)$/);
    if (link) {
      const t = linkTarget(link[2]);
      if (!t) return <React.Fragment key={key}>{link[1]}</React.Fragment>;
      return <a key={key} href={t.href} {...(t.external ? { target: '_blank', rel: 'noreferrer' } : {})}>{link[1]}</a>;
    }
    if (/^https?:\/\//.test(part)) return <a key={key} href={part} target="_blank" rel="noreferrer">{part}</a>;
    if (part.startsWith('**') && part.endsWith('**') && part.length > 4) {
      return <b key={key}>{part.slice(2, -2)}</b>;
    }
    if (part.startsWith('`') && part.endsWith('`') && part.length > 2) {
      return <code key={key}>{part.slice(1, -1)}</code>;
    }
    return <React.Fragment key={key}>{part}</React.Fragment>;
  });
}

function tableRow(line) {
  return line
    .replace(/^\||\|$/g, '')
    .split('|')
    .map((cell) => cell.trim());
}

export function Markdown({ body }) {
  const lines = String(body || '').split('\n');
  const out = [];
  let index = 0;
  let key = 0;

  while (index < lines.length) {
    const line = lines[index];

    // Fenced code. Taken verbatim, including the diagrams these documents lean
    // on -- they are drawn with box characters and any reflow destroys them.
    if (line.startsWith('```')) {
      const start = index + 1;
      let end = start;
      while (end < lines.length && !lines[end].startsWith('```')) end++;
      const code = lines.slice(start, end).join('\n');
      const picture = line.trim() === '```mermaid' ? (diagrams.diagrams || {})[diagramKey(code)] : null;
      if (picture) {
        out.push(
          <figure className="md-figure md-diagram" key={key++}>
            <a href={site(`/${picture}`)} target="_blank" rel="noreferrer">
              <img src={site(`/${picture}`)} alt={code.split('\n')[0]} loading="lazy" />
            </a>
          </figure>,
        );
      } else {
        out.push(<pre key={key++}><code>{code}</code></pre>);
      }
      index = end + 1;
      continue;
    }

    const image = line.match(/^\s*!\[([^\]]*)\]\(([^)\s]+)\)\s*$/);
    if (image) {
      out.push(
        <figure className="md-figure" key={key++}>
          <a href={imageSrc(image[2])} target="_blank" rel="noreferrer">
            <img src={imageSrc(image[2])} alt={image[1]} loading="lazy" />
          </a>
          {image[1] && <figcaption>{inline(image[1], key)}</figcaption>}
        </figure>,
      );
      index++;
      continue;
    }

    const heading = line.match(/^(#{1,4})\s+(.*)$/);
    if (heading) {
      const level = heading[1].length;
      const Tag = `h${Math.min(level + 1, 5)}`;
      out.push(<Tag key={key++}>{inline(heading[2], key)}</Tag>);
      index++;
      continue;
    }

    if (/^\s*---+\s*$/.test(line)) {
      out.push(<hr key={key++} />);
      index++;
      continue;
    }

    // Tables: a header row, a separator, then body rows.
    if (line.trim().startsWith('|') && (lines[index + 1] || '').includes('---')) {
      const header = tableRow(line);
      let cursor = index + 2;
      const rows = [];
      while (cursor < lines.length && lines[cursor].trim().startsWith('|')) {
        rows.push(tableRow(lines[cursor]));
        cursor++;
      }
      out.push(
        <div className="md-table" key={key++}>
          <table>
            <thead>
              <tr>{header.map((cell, i) => <th key={i}>{inline(cell, `h${i}`)}</th>)}</tr>
            </thead>
            <tbody>
              {rows.map((row, r) => (
                <tr key={r}>{row.map((cell, c) => <td key={c}>{inline(cell, `${r}-${c}`)}</td>)}</tr>
              ))}
            </tbody>
          </table>
        </div>,
      );
      index = cursor;
      continue;
    }

    if (/^\s*>\s?/.test(line)) {
      const quote = [];
      while (index < lines.length && /^\s*>\s?/.test(lines[index])) {
        quote.push(lines[index].replace(/^\s*>\s?/, ''));
        index++;
      }
      out.push(<blockquote key={key++}>{inline(quote.join(' '), key)}</blockquote>);
      continue;
    }

    if (/^\s*(?:[-*]|\d+\.)\s+/.test(line)) {
      const ordered = /^\s*\d+\./.test(line);
      const items = [];
      while (index < lines.length && /^\s*(?:[-*]|\d+\.)\s+/.test(lines[index])) {
        items.push(lines[index].replace(/^\s*(?:[-*]|\d+\.)\s+/, ''));
        index++;
      }
      const List = ordered ? 'ol' : 'ul';
      out.push(
        <List key={key++}>
          {items.map((item, i) => <li key={i}>{inline(item, `${key}-${i}`)}</li>)}
        </List>,
      );
      continue;
    }

    if (line.trim() === '') {
      index++;
      continue;
    }

    // A paragraph runs until a blank line or anything else that starts a block.
    const paragraph = [];
    while (
      index < lines.length &&
      lines[index].trim() !== '' &&
      !lines[index].startsWith('```') &&
      !/^#{1,4}\s/.test(lines[index]) &&
      !/^\s*>/.test(lines[index]) &&
      !/^\s*(?:[-*]|\d+\.)\s+/.test(lines[index]) &&
      !/^\s*---+\s*$/.test(lines[index]) &&
      !/^\s*!\[[^\]]*\]\([^)\s]+\)\s*$/.test(lines[index]) &&
      !lines[index].trim().startsWith('|')
    ) {
      paragraph.push(lines[index]);
      index++;
    }
    out.push(<p key={key++}>{inline(paragraph.join(' '), key)}</p>);
  }

  return <div className="md">{out}</div>;
}

export default Markdown;
