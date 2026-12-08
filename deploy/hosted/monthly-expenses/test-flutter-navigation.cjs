'use strict';

const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const [bundle, baseline, browserBin, playwrightPackage] = process.argv.slice(2);
assert(bundle && baseline && browserBin && playwrightPackage,
  'Usage: node test-flutter-navigation.cjs updated-main.dart.js flutter-assets chromium playwright-module');
const { chromium } = require(playwrightPackage);
const origin = 'https://teklif.gudeteknoloji.com';
const types = {
  '.js': 'application/javascript', '.wasm': 'application/wasm',
  '.html': 'text/html; charset=utf-8', '.json': 'application/json',
  '.ttf': 'font/ttf', '.otf': 'font/otf', '.css': 'text/css',
};
const report = {
  totals: [{currency: 'TRY', document_total: '125.50', advance_issued: '0.00', advance_settled: '0.00', advance_balance: '0.00'}],
  documents: [{id: 5, date: '2026-12-01', supplier: 'Örnek Tedarikçi', number: 'QA-041', currency: 'TRY', amount: '125.50', open_amount: '125.50'}],
  advances: [],
};

async function check(browser, remembered) {
  const context = await browser.newContext({serviceWorkers: 'block', locale: 'tr-TR', viewport: {width: 1280, height: 1100}});
  const requests = [];
  const errors = [];
  let page;
  try {
    await context.addInitScript(remembered => {
      if (remembered) {
        localStorage.setItem('flutter.remember_login', 'true');
        localStorage.setItem('flutter.auth_token', JSON.stringify('qa-remembered'));
      } else {
        sessionStorage.setItem('gude_session_token', 'qa-tab-only');
        localStorage.setItem('flutter.auth_token', JSON.stringify('unused-stale-token'));
      }
    }, remembered);
    await context.route('**/*', async route => {
      const url = new URL(route.request().url());
      const name = decodeURIComponent(url.pathname).slice(1) || 'index.html';
      if (url.origin === origin && name.startsWith('api/')) {
        const auth = route.request().headers().authorization;
        if (auth !== 'Bearer ' + (remembered ? 'qa-remembered' : 'qa-tab-only')) {
          return route.fulfill({status: 401, json: {detail: 'Unexpected test token'}});
        }
        const method = route.request().method();
        requests.push({name, method, search: url.search, ...(method === 'POST' && {body: route.request().postDataJSON()})});
        let response = [];
        if (name.endsWith('/auth/me')) {
          response = {id: 1, username: 'qa', email: 'qa@example.invalid', full_name: 'QA', roles: ['accounting'], homes: ['accounting'], start_screen: 'accounting'};
        } else if (name.endsWith('/monthly-expenses')) response = report;
        else if (name.endsWith('/cash-advances')) response = {id: 15};
        return route.fulfill({json: response});
      }
      if (url.origin !== origin && url.hostname !== 'www.gstatic.com') return route.abort();
      const relative = url.hostname === 'www.gstatic.com' && name.includes('canvaskit')
        ? 'canvaskit/' + (name.includes('/chromium/') ? 'chromium/' : '') + path.basename(name) : name;
      const file = name === 'main.dart.js' ? bundle
        : /^giderler\.(html|css|js)$/.test(name) ? path.join(__dirname, name) : path.join(baseline, relative);
      if (!fs.existsSync(file) || !fs.statSync(file).isFile()) return route.abort();
      return route.fulfill({path: file, contentType: types[path.extname(file)] || 'application/octet-stream', headers: {'Access-Control-Allow-Origin': '*'}});
    });
    await context.setOffline(true);
    page = await context.newPage();
    page.setDefaultTimeout(7500);
    page.on('pageerror', error => errors.push(String(error)));
    await page.goto(origin + '/#/accounting', {waitUntil: 'domcontentloaded'});
    const semantics = page.locator('flt-semantics-placeholder');
    await semantics.waitFor({state: 'attached'});
    await semantics.evaluate(element => element.click());
    await page.waitForTimeout(850);
    if (!page.url().endsWith('/accounting')) await page.evaluate(() => { location.hash = '/accounting'; });
    await page.getByRole('tab', {name: 'Gelen Faturalar'}).click({force: true});
    await page.getByRole('button', {name: 'Aylık Giderler'}).click({force: true});
    await page.waitForURL('**/giderler.html');
    await page.getByText('Örnek Tedarikçi', {exact: true}).waitFor();
    assert(requests.some(request => request.name.endsWith('/monthly-expenses')));
    if (!remembered) {
      await page.getByText('Verilen avansı kaydet', {exact: true}).click();
      await page.getByLabel('Avans verilen kişi').fill('Yerel deneme');
      await page.locator('#advance [name=amount]').fill('25,50');
      await page.locator('#advance [name=date]').fill('2026-11-11');
      const refreshed = page.waitForResponse(response => response.url().endsWith('monthly-expenses?month=2026-11'));
      await page.getByRole('button', {name: 'Avansı kaydet'}).click();
      await page.getByText('Avans kaydedildi.', {exact: true}).waitFor();
      await refreshed;
      const writes = requests.filter(request => request.name.endsWith('/cash-advances'));
      assert.equal(writes.length, 1);
      assert.match(writes[0].body.idempotency_key, /^[0-9a-f-]{36}$/);
      const {idempotency_key, ...data} = writes[0].body;
      assert.deepEqual(data, {recipient: 'Yerel deneme', currency: 'TRY', date: '2026-11-11', amount: '25.50'});
    }
    assert.deepEqual(errors, []);
    console.log('PASS: Flutter accounting → native monthly expenses, ' + (remembered ? 'remembered session' : 'tab session and one advance POST'));
  } catch (error) {
    if (page) console.error({url: page.url(), requests, errors, semantics: (await page.locator('body').ariaSnapshot()).slice(0, 9000)});
    throw error;
  } finally {
    await context.close();
  }
}

(async () => {
  const browser = await chromium.launch({
    executablePath: browserBin, headless: true,
    args: ['--no-first-run', '--disable-background-networking', '--enable-unsafe-swiftshader', '--host-resolver-rules=MAP * ~NOTFOUND'],
  });
  try {
    await check(browser, false);
    await check(browser, true);
  } finally {
    await browser.close();
  }
})().catch(error => { console.error(error); process.exitCode = 1; });
