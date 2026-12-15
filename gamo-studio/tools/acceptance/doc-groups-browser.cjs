// Browser checks of the /doc/ page's shared groups, QA and GAMO STUDIO (issue #229), against a built site served over HTTP.
// Usage: node gamo-studio/tools/acceptance/doc-groups-browser.cjs <base url ending in /> <out dir>   (Playwright from gamo-studio/node_modules)
// Every check is recorded, a failed or timed-out one included, and the run goes on: the summary and checks.json list all
// of them (review L9: the first timeout used to end the run with nothing but "CRASH").
const { createRequire } = require('module');
const req = createRequire(require('path').join(__dirname, '..', '..', 'package.json'));
const { chromium } = req('playwright');
const fs = require('fs'); const path = require('path');
const [base, out] = process.argv.slice(2); fs.mkdirSync(out, { recursive: true });
const res = { base, checks: [], errors: [] };
const LOCAL = /\/home\/[a-z]|~\/Workspace|\/Users\/[A-Za-z]|@gmail\.com/;
(async () => {
  const browser = await chromium.launch();
  for (const [vp, size] of [['desktop', { width: 1280, height: 860 }], ['mobile', { width: 390, height: 844 }]]) {
    const ctx = await browser.newContext({ viewport: size, ...(vp === 'mobile' ? { isMobile: true, hasTouch: true } : {}) });
    const page = await ctx.newPage(); const errs = [];
    page.on('pageerror', (e) => errs.push(`pageerror: ${e.message}`)); page.on('console', (m) => { if (m.type() === 'error') errs.push(`console: ${m.text()}`); });
    page.on('requestfailed', (r) => errs.push(`requestfailed: ${r.url()} ${r.failure()?.errorText}`));
    const check = async (name, fn) => {
      try { const r = await fn(); res.checks.push({ name: `${vp}: ${name}`, ok: r === undefined ? true : !!(r.ok ?? r), detail: r?.detail ?? null }); }
      catch (e) { res.checks.push({ name: `${vp}: ${name}`, ok: false, detail: `threw: ${e.message.split('\n')[0]}` }); }
    };
    const title = () => page.$eval('.content h2', (n) => n.textContent);
    const open = async (hash) => { await page.goto(`${base}doc/${hash ? `#${hash}` : ''}`, { waitUntil: 'networkidle', timeout: 30000 }); };
    await check('the page opens', async () => { await open(); return true; });
    const groups = await page.$$eval('.group-title', (n) => n.map((x) => x.textContent.trim())).catch(() => []);
    await check('the groups, in order', async () => ({ ok: JSON.stringify(groups) === JSON.stringify(['START', 'REFERENCE', 'QA', 'GAMO STUDIO', '게임별 문서', 'LINKS']), detail: groups }));
    const count = (t) => page.$$eval('.group', (gs, tt) => { const g = gs.find((x) => x.querySelector('.group-title')?.textContent.trim() === tt); return g ? g.querySelectorAll('.nav-item').length : -1; }, t);
    await check('QA has 7 pages, GAMO STUDIO 10, and the 9 game links', async () => { const c = [await count('QA'), await count('GAMO STUDIO'), await count('게임별 문서')]; return { ok: c[0] === 7 && c[1] === 10 && c[2] === 9, detail: c }; });
    await check('a click opens #qa-time-scale with its Korean text, on screen', async () => {
      await page.getByRole('button', { name: '시간 배속 QA' }).click({ timeout: 10000 });
      await page.waitForFunction(() => location.hash === '#qa-time-scale', null, { timeout: 10000 });
      const h = await title(); const txt = await page.$eval('.content', (n) => n.innerText);
      // on a phone the sidebar stands above the article: the chosen page must be what the reader sees (review M1)
      const top = await page.$eval('.content h2', (n) => n.getBoundingClientRect().top);
      await page.screenshot({ path: path.join(out, `${vp}-qa-time-scale.png`) });
      return { ok: h === '시간 배속 QA' && txt.includes('같은 게임이어야 한다') && top >= 0 && top < size.height, detail: { h, top } };
    });
    await check('the command index is a table of the registry\'s commands', async () => {
      await page.getByRole('button', { name: 'CLI & commands' }).click({ timeout: 10000 }); await page.waitForFunction(() => location.hash === '#studio-commands', null, { timeout: 10000 });
      const rows = await page.$$eval('.content table tr', (r) => r.length); return { ok: rows > 100, detail: rows };
    });
    await check('back returns to the previous page, forward to the next', async () => {
      await page.goBack(); await page.waitForFunction(() => location.hash === '#qa-time-scale', null, { timeout: 10000 }); const a = await title();
      await page.goForward(); await page.waitForFunction(() => location.hash === '#studio-commands', null, { timeout: 10000 }); const b = await title();
      return { ok: a === '시간 배속 QA' && b.includes('CLI'), detail: [a, b] };
    });
    await check('a reloaded deep link opens its page (the lessons index: 70 cases, 13 counter-examples)', async () => {
      await open('qa-lessons'); await page.reload({ waitUntil: 'networkidle' });
      await page.waitForFunction(() => document.querySelector('.content h2')?.textContent === '교훈과 흔한 실수', null, { timeout: 10000 });
      const t = await page.$eval('.content', (n) => n.innerText); const h = (t.match(/\bH-\d{3}\b/g) ?? []).length; const d = new Set(t.match(/\bD-\d+\b/g) ?? []).size;
      await page.screenshot({ path: path.join(out, `${vp}-qa-lessons.png`) });
      return { ok: h >= 70 && d >= 13, detail: { h, d } };
    });
    await check('a link from a GAMO STUDIO page to a QA page stays in the site', async () => {
      await open('studio-asset-animation'); await page.waitForFunction(() => document.querySelector('.content h2')?.textContent.includes('에셋'), null, { timeout: 10000 });
      await page.click('.content a[href="#qa-lessons"]', { timeout: 10000 });
      await page.waitForFunction(() => location.hash === '#qa-lessons' && document.querySelector('.content h2')?.textContent === '교훈과 흔한 실수', null, { timeout: 10000 });
      return true;
    });
    await check('sources link to the repository', async () => { const n = await page.$$eval('.content a[href^="https://github.com/7bvcxz/gamo/blob/main/"]', (a) => a.length); return { ok: n >= 1, detail: n }; });
    // every page of both groups: no local path or e-mail, and (on a phone) no sideways scroll
    await check('no page shows a local path or an e-mail; no page scrolls sideways', async () => {
      await open(); const ids = await page.$$eval('.group', (gs) => gs.filter((g) => ['QA', 'GAMO STUDIO'].includes(g.querySelector('.group-title')?.textContent.trim())).flatMap((g) => [...g.querySelectorAll('button.nav-item')].map((b) => b.textContent)));
      const bad = []; const wide = [];
      for (const label of ids) {
        await page.getByRole('button', { name: label, exact: true }).click({ timeout: 10000 }); await page.waitForTimeout(120);
        const t = await page.$eval('.content', (n) => n.innerText); if (LOCAL.test(t)) bad.push(label);
        const [w, iw] = await page.evaluate(() => [document.documentElement.scrollWidth, window.innerWidth]); if (w > iw + 1) wide.push(`${label} ${w}`);
      }
      return { ok: ids.length === 17 && !bad.length && !wide.length, detail: { pages: ids.length, local: bad, wide } };
    });
    if (vp === 'mobile') await check('the sidebar fits the screen width', async () => { await open(); const w = await page.$eval('.sidebar', (n) => n.getBoundingClientRect().width); await page.screenshot({ path: path.join(out, 'mobile-doc.png'), fullPage: true }); return { ok: w <= size.width, detail: w }; });
    // every game's own documentation, which shares the doc shell, still opens, switches and comes back
    await check('all nine game doc sites still open, switch a section and go back', async () => {
      await open(); const links = await page.$$eval('.group', (gs) => { const g = gs.find((x) => x.querySelector('.group-title')?.textContent.trim() === '게임별 문서'); return g ? [...g.querySelectorAll('a.nav-item')].map((a) => a.getAttribute('href')) : []; });
      const broken = [];
      for (const href of links) {
        await page.goto(new URL(href, base).href, { waitUntil: 'networkidle', timeout: 30000 });
        const items = await page.$$('.sidebar button.nav-item');
        if (items.length < 1) { broken.push(`${href}: no sections`); continue; }
        if (items.length > 1) { const before = await page.evaluate(() => location.hash); await items[1].click(); await page.waitForTimeout(150); const after = await page.evaluate(() => location.hash); if (after === before) broken.push(`${href}: the section did not change`); else { await page.goBack(); await page.waitForTimeout(150); if ((await page.evaluate(() => location.hash)) !== before) broken.push(`${href}: back did not return`); } }
      }
      return { ok: links.length === 9 && !broken.length, detail: { sites: links.length, broken } };
    });
    await check('no console error, page error or failed request', async () => ({ ok: errs.length === 0, detail: errs.slice(0, 5) }));
    res.errors.push(...errs.map((e) => `${vp}: ${e}`));
    await ctx.close();
  }
  await browser.close();
  res.pass = res.checks.every((c) => c.ok);
  fs.writeFileSync(path.join(out, 'checks.json'), JSON.stringify(res, null, 2));
  for (const c of res.checks) console.log(`${c.ok ? 'PASS' : 'FAIL'} ${c.name} ${c.ok ? '' : JSON.stringify(c.detail).slice(0, 300)}`);
  console.log(`${res.checks.filter((c) => c.ok).length}/${res.checks.length} ${res.pass ? 'ALL PASS' : 'SOME FAIL'}`);
  process.exit(res.pass ? 0 : 1);
})().catch((e) => { console.error('CRASH', e.message); process.exit(2); });
