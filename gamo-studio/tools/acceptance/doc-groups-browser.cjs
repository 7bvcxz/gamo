// Browser checks of the /doc/ page's shared groups, QA and GAMO STUDIO (issue #229), against a built site served over HTTP.
// Usage: node gamo-studio/tools/acceptance/doc-groups-browser.cjs <base url ending in /> <out dir>   (Playwright from gamo-studio/node_modules)
const { createRequire } = require('module');
const req = createRequire(require('path').join(__dirname, '..', '..', 'package.json'));
const { chromium } = req('playwright');
const fs = require('fs'); const path = require('path');
const [base, out] = process.argv.slice(2); fs.mkdirSync(out, { recursive: true });
const res = { base, checks: [], errors: [] };
const check = (name, ok, detail) => { res.checks.push({ name, ok: !!ok, detail }); };
(async () => {
  const browser = await chromium.launch();
  for (const [vp, size] of [['desktop', { width: 1280, height: 860 }], ['mobile', { width: 390, height: 844 }]]) {
    const ctx = await browser.newContext({ viewport: size, ...(vp === 'mobile' ? { isMobile: true, hasTouch: true } : {}) });
    const page = await ctx.newPage(); const errs = [];
    page.on('pageerror', (e) => errs.push(`pageerror: ${e.message}`)); page.on('console', (m) => { if (m.type() === 'error') errs.push(`console: ${m.text()}`); });
    page.on('requestfailed', (r) => errs.push(`requestfailed: ${r.url()} ${r.failure()?.errorText}`));
    await page.goto(`${base}doc/`, { waitUntil: 'networkidle' });
    const groups = await page.$$eval('.group-title', (n) => n.map((x) => x.textContent.trim()));
    check(`${vp}: the groups, in order`, JSON.stringify(groups) === JSON.stringify(['START', 'REFERENCE', 'QA', 'GAMO STUDIO', '게임별 문서', 'LINKS']), groups);
    const count = async (title) => page.$$eval('.group', (gs, t) => { const g = gs.find((x) => x.querySelector('.group-title')?.textContent.trim() === t); return g ? g.querySelectorAll('.nav-item').length : -1; }, title);
    check(`${vp}: QA has 7 pages, GAMO STUDIO 10`, (await count('QA')) === 7 && (await count('GAMO STUDIO')) === 10, [await count('QA'), await count('GAMO STUDIO')]);
    check(`${vp}: the existing game links are all there`, (await count('게임별 문서')) === 9, await count('게임별 문서'));
    await page.getByRole('button', { name: '시간 배속 QA' }).click();
    await page.waitForFunction(() => location.hash === '#qa-time-scale');
    const h1 = await page.$eval('.content h2', (n) => n.textContent);
    const txt = await page.$eval('.content', (n) => n.innerText);
    check(`${vp}: click opens #qa-time-scale with its Korean text`, h1 === '시간 배속 QA' && txt.includes('같은 게임이어야 한다'), h1);
    await page.screenshot({ path: path.join(out, `${vp}-qa-time-scale.png`), fullPage: false });
    await page.getByRole('button', { name: 'CLI & commands' }).click(); await page.waitForFunction(() => location.hash === '#studio-commands');
    const cmdRows = await page.$$eval('.content table tr', (r) => r.length);
    check(`${vp}: the command index is a table of the registry's commands`, cmdRows > 100, cmdRows);
    await page.goBack(); await page.waitForFunction(() => location.hash === '#qa-time-scale');
    check(`${vp}: back returns to the previous page's content`, (await page.$eval('.content h2', (n) => n.textContent)) === '시간 배속 QA');
    await page.goForward(); await page.waitForFunction(() => location.hash === '#studio-commands');
    check(`${vp}: forward goes to it again`, (await page.$eval('.content h2', (n) => n.textContent)).includes('CLI'));
    await page.goto(`${base}doc/#qa-lessons`, { waitUntil: 'networkidle' }); await page.reload({ waitUntil: 'networkidle' });
    await page.waitForFunction(() => document.querySelector('.content h2')?.textContent === '교훈과 흔한 실수');
    const hRows = await page.$$eval('.content table tr', (r) => r.length);
    check(`${vp}: a reloaded deep link opens its page (the lessons index: 70 cases)`, hRows >= 71, hRows);
    await page.goto(`${base}doc/#studio-asset-animation`, { waitUntil: 'networkidle' });
    await page.waitForFunction(() => document.querySelector('.content h2')?.textContent.includes('에셋'));
    await page.click('.content a[href="#qa-lessons"]'); await page.waitForFunction(() => location.hash === '#qa-lessons' && document.querySelector('.content h2')?.textContent === '교훈과 흔한 실수');
    check(`${vp}: a link from a GAMO STUDIO page to a QA page stays in the site`, true);
    const gh = await page.$$eval('.content a[href^="https://github.com/7bvcxz/gamo/blob/main/"]', (a) => a.length);
    check(`${vp}: sources link to the repository`, gh >= 1, gh);
    await page.screenshot({ path: path.join(out, `${vp}-qa-lessons.png`) });
    await page.goto(`${base}doc/`, { waitUntil: 'networkidle' });
    const motorio = await page.$eval('a.nav-item[href*="/motorio/doc/"]', (a) => a.getAttribute('href'));
    await page.goto(new URL(motorio, base).href, { waitUntil: 'networkidle' });
    check(`${vp}: Motorio's own documentation still opens`, (await page.$$('.sidebar .nav-item')).length > 3, motorio);
    await page.goto(`${base}doc/`, { waitUntil: 'networkidle' });
    const all = [];
    for (const id of ['qa-01-overview', 'qa-lessons', 'studio-roadmap', 'studio-commands']) { await page.evaluate((h) => { location.hash = h; }, id); await page.waitForTimeout(150); all.push(await page.$eval('.content', (n) => n.innerText)); }
    check(`${vp}: no local path or e-mail in the rendered pages`, !all.some((t) => /\/home\/[a-z]|~\/Workspace|@gmail\.com/.test(t)));
    if (vp === 'mobile') {
      const sb = await page.$eval('.sidebar', (n) => { const r = n.getBoundingClientRect(); return { w: r.width, h: r.height }; });
      check('mobile: the sidebar fits the screen width', sb.w <= 390, sb);
      await page.screenshot({ path: path.join(out, 'mobile-doc.png'), fullPage: true });
    }
    check(`${vp}: no console error, page error or failed request`, errs.length === 0, errs.slice(0, 5));
    res.errors.push(...errs.map((e) => `${vp}: ${e}`));
    await ctx.close();
  }
  await browser.close();
  res.pass = res.checks.every((c) => c.ok);
  fs.writeFileSync(path.join(out, 'checks.json'), JSON.stringify(res, null, 2));
  for (const c of res.checks) console.log(`${c.ok ? 'PASS' : 'FAIL'} ${c.name} ${c.ok ? '' : JSON.stringify(c.detail).slice(0, 300)}`);
  console.log(res.pass ? 'ALL PASS' : 'SOME FAIL');
})().catch((e) => { console.error('CRASH', e.message); process.exit(2); });
