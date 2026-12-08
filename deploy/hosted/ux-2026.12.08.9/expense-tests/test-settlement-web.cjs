'use strict';

// node test-settlement-web.cjs <Chromium binary> <Playwright package>
const assert = require('node:assert/strict');
const path = require('node:path');
const [executablePath, playwright] = process.argv.slice(2);
const { chromium } = require(playwright || 'playwright');
const origin = 'https://expenses.test';
const longSupplier = 'Uzun tedarikçi ' + 'A'.repeat(120);
const docs = [
  { id: 21, number: 'F-1', supplier: longSupplier, currency: 'TRY', open_amount: '9.1234', date: '2026-01-01' },
  { id: 23, number: 'F-3', supplier: 'Euro Firma', currency: 'EUR', open_amount: '90', date: '2026-02-02' },
];
const advances = [
  { id: 31, recipient: 'Ali', balance: '15', currency: 'TRY', date: '2026-01-03' },
  { id: 32, recipient: 'Ayşe', balance: '5', currency: 'EUR', date: '2026-02-04' },
];
const totals = ['EUR', 'TRY'].map(currency => ({ currency, document_total: '6', advance_issued: '8',
  advance_settled: '2', advance_balance: '6' }));

async function run(browser, width) {
  const context = await browser.newContext({ viewport: { width, height: 800 }, locale: 'tr-TR', serviceWorkers: 'block' });
  try {
    const page = await context.newPage();
    page.setDefaultTimeout(6000);
    const errors = [], writes = [], created = [], optionsDates = [];
    let saved = false;
    page.on('pageerror', err => errors.push(err.message));
    await page.addInitScript(() => sessionStorage.setItem('gude_session_token', 'synthetic'));
    await page.route('**/*', async route => {
      const url = new URL(route.request().url());
      assert.equal(url.origin, origin);
      if (/^\/giderler\.(html|css|js)$/.test(url.pathname)) {
        return route.fulfill({ path: path.join(__dirname, '..', 'expenses', url.pathname.slice(1)) });
      }
      if (!url.pathname.startsWith('/api/')) return route.abort();
      assert.equal(route.request().headers().authorization, 'Bearer synthetic');
      if (url.pathname.endsWith('/auth/me')) return route.fulfill({ json: { roles: ['accounting'] } });
      if (url.pathname.endsWith('/monthly-expenses')) return route.fulfill({ json: {
        month: url.searchParams.get('month'), totals, advances: advances.map(row => ({...row, amount:'20', settled: '5'})),
        documents: [{...docs[0], amount:'10', entry_type:'purchase'}],
      } });
      if (url.pathname.endsWith('/settlement-options')) {
        const on = url.searchParams.get('on');
        optionsDates.push(on);
        return route.fulfill({ json: { on, advances: advances.filter(row => row.date <= on),
          documents: docs.filter(row => row.date <= on && !(saved && row.id === 21)) } });
      }
      if (url.pathname.endsWith('/advance-settlements')) {
        writes.push(route.request().postDataJSON());
        if (writes.length === 1) return route.fulfill({ status: 503, json: { detail: 'Tekrar deneyin.' } });
        saved = true;
        return route.fulfill({ status: 201, json: {id: 1} });
      }
      if (url.pathname.endsWith('/cash-advances')) {
        created.push(route.request().postDataJSON());
        return route.fulfill({status:201, json:{id:33}});
      }
      throw new Error('Unexpected route ' + url.pathname);
    });
    await page.goto(origin + '/giderler.html');
    assert.equal(await page.getByRole('link', {name:'Fiş / fatura yükle'}).getAttribute('href'), '/#/documents');
    await page.getByRole('button', {name:'21 numaralı kaydı mahsup için seç'}).click();
    assert.equal(await page.locator('#totals dl > div').count(), 8);
    assert.equal(await page.getByText('Ay sonu açık avans', {exact:true}).count(), 2);
    const adv = page.getByLabel('Açık avans', {exact:true});
    const doc = page.getByLabel('Açık fiş veya fatura');
    const day = page.getByLabel('Mahsup tarihi');
    const amt = page.getByLabel('Mahsup tutarı');
    const submit = page.getByRole('button', {name:'Mahsup et', exact:true});
    assert.equal(await doc.inputValue(), '21');
    assert.deepEqual(await adv.locator('option').evaluateAll(rows => rows.map(row => row.value)), ['', '31']);
    await doc.selectOption('');
    await adv.selectOption('32');
    await doc.selectOption('23');
    await page.getByRole('button', {name:'En fazla 5,00 EUR'}).click();
    assert.equal(await amt.inputValue(), '5');
    const today = await day.inputValue();
    await day.fill('2026-01-02');
    await page.getByText('Bu seçim için açık avans bulunamadı.').waitFor();
    assert(await submit.isDisabled());
    await page.getByRole('button', {name:'Bugün'}).click();
    await adv.selectOption('31');
    await doc.selectOption('21');
    assert.match(await page.locator('#options-status').innerText(), /Ali.*9,1234 TRY/);
    await page.getByRole('button', {name:'En fazla 9,1234 TRY'}).click();
    assert.equal(await amt.inputValue(), '9,1234');
    await amt.fill('9,1235');
    await submit.click();
    await page.getByText(/seçilen avans veya belgenin açık tutarını aşıyor/).waitFor();
    assert.equal(writes.length, 0);
    await page.locator('#limit').click();
    await submit.click();
    await page.getByText('Tekrar deneyin.', {exact:true}).waitFor();
    await submit.click();
    await page.getByText('Avans mahsup edildi.', {exact:true}).waitFor();
    await page.waitForFunction(() => document.querySelector('[name=document_id] option[value="23"]') &&
      !document.querySelector('[name=document_id] option[value="21"]'));
    assert.deepEqual(writes[0], writes[1]);
    const {idempotency_key, ...body} = writes[0];
    assert.match(idempotency_key, /^[0-9a-f-]{36}$/);
    assert.deepEqual(body, {advance_id:31, document_id:21, date:today, amount:'9.1234'});
    assert(optionsDates.includes('2026-01-02') && optionsDates.at(-1) === today);
    await page.getByText('Verilen avansı kaydet', {exact:true}).click();
    await page.getByLabel('Avans verilen kişi').fill('Örnek kişi');
    await page.locator('#advance [name=date]').fill('2026-01-05');
    await page.locator('#advance [name=amount]').fill('22,50');
    const reloaded = page.waitForResponse(response => response.url().endsWith('/monthly-expenses?month=2026-01'));
    await page.getByRole('button', {name:'Avansı kaydet', exact:true}).click();
    await page.getByText('Avans kaydedildi.', {exact:true}).waitFor();
    await reloaded;
    assert.equal(created.length, 1);
    assert.match(created[0].idempotency_key, /^[0-9a-f-]{36}$/);
    assert.equal(created[0].amount, '22.50');
    assert.deepEqual(errors, []);
    assert(await page.evaluate(() => document.documentElement.scrollWidth === document.documentElement.clientWidth));
    console.log('PASS ' + width + 'px, scope, currency selection, date, cap, idempotent retry, creation and refresh');
  } finally {
    await context.close();
  }
}

(async () => {
  const browser = await chromium.launch({executablePath, headless:true, args:['--no-first-run','--disable-background-networking']});
  try {
    for (const width of [320, 390, 1440]) await run(browser, width);
  } finally {
    await browser.close();
  }
})().catch(error => { console.error(error); process.exitCode = 1; });
