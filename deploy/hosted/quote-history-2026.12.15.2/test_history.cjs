// Run the hosted bundle in an offline browser with a synthetic, interleaved history.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { chromium } = require(process.env.PW_MODULE || 'playwright');
const [shell, bundle] = process.argv.slice(2);
const origin = 'https://teklif.gudeteknoloji.com';
function row(id, revision, title, root = null, status = 'draft') {
  return {
    id, title, status, customer_id: 1, customer_company_name: 'QA Firma',
    quote_code: 'QA-' + (root || id) + '-R' + revision,
    root_quote_id: root, revision_number: revision, is_active: true,
    subtotal_usd: id, total_amount_usd: id, total_amount: id * 40,
    show_vat: false, exchange_rate: 40, created_at: '2026-12-15T09:00:00',
    items: [{ id, product_code: 'QA', description: 'Kalem ' + id, quantity: 1, unit: 'Adet',
              unit_price_usd: id, total_price_usd: id, price_currency: 'USD', vat_rate: 0 }]
  };
}
const original = row(10, 0, 'Depo ilk');
const prior = row(11, 1, 'Eski depo', 10, 'sent');
const current = row(20, 10, 'Depo son', 10);
const other = row(30, 0, 'Depo son');
const archived = { ...row(21, 11, 'Arşivlendi', 10), is_active: false };
const mime = {'.js':'application/javascript','.wasm':'application/wasm','.json':'application/json',
  '.html':'text/html','.ttf':'font/ttf','.otf':'font/otf','.png':'image/png'};
async function run(browser, width) {
  const context = await browser.newContext({viewport:{width, height:920}, offline:true,
    serviceWorkers:'block', locale:'tr-TR'});
  const errors = [], writes = [], reads = [];
  await context.addInitScript(() => sessionStorage.setItem('gude_session_token','fixture'));
  await context.route('**/*', async route => {
    const req = route.request();
    const url = new URL(req.url());
    const name = decodeURIComponent(url.pathname);
    if (name.startsWith('/api/')) {
      const endpoint = name.replace(/^\/api\/v1/, '').replace(/\/$/, '');
      if (req.method() !== 'GET') {
        writes.push(endpoint);
        return route.fulfill({ status:405 });
      }
      reads.push(endpoint);
      let data = [];
      if (endpoint === '/auth/me') data = {id:1,username:'qa',full_name:'QA',email:'qa@example.invalid',
        roles:['sales','service'],homes:['sales','service'],start_screen:'sales',company_name:'QA'};
      if (endpoint === '/customers') data = [{id:1,full_name:'QA Firma'}];
      if (endpoint === '/quotes') data = [prior,current,original,other];
      if (/^\/quotes\/\d+\/revisions$/.test(endpoint)) data = [original,prior,current,archived];
      if (endpoint.includes('company-profile')) data = {display_name:'QA',revision:0,scope:'company'};
      if (endpoint.includes('exchange-rate')) data = {rate:40,rate_date:'2026-12-15',source:'QA'};
      return route.fulfill({ json:data });
    }
    let rel = name.slice(1) || 'index.html';
    if (url.hostname === 'www.gstatic.com' && name.includes('canvaskit/')) {
      rel = 'canvaskit/' + (name.includes('/chromium/') ? 'chromium/' : '') + path.basename(name);
    } else if (url.origin !== origin) return route.abort();
    const file = rel === 'main.dart.js' ? bundle : path.join(shell,rel);
    if (!fs.existsSync(file) || !fs.statSync(file).isFile()) return route.abort();
    return route.fulfill({path:file,contentType:mime[path.extname(file)] || 'application/octet-stream',
      headers:{'Access-Control-Allow-Origin':'*'}});
  });
  const page = await context.newPage();
  page.setDefaultTimeout(6500);
  page.on('pageerror', error => errors.push(error.message));
  page.on('console', m => { if (/overflowed|EXCEPTION CAUGHT/.test(m.text())) errors.push(m.text()); });
  const snapshot = () => page.locator('body').ariaSnapshot();
  const seen = value => page.waitForFunction(v => document.body.innerText.includes(v) ||
    [...document.querySelectorAll('[aria-label]')].some(e => e.getAttribute('aria-label').includes(v)),value);
  async function clickLabel(value) {
    const button = page.getByRole('button',{name:value}).first();
    await button.waitFor({state:'attached'});
    for (let i=0; i<10; i++) {
      const rect = await button.boundingBox();
      if (rect && rect.y>38 && rect.y+rect.height<900) break;
      await page.mouse.move(width/2,620);
      await page.mouse.wheel(0,rect && rect.y < 38 ? -230 : 230);
      await page.waitForTimeout(120);
    }
    await button.click();
  }
  try {
    await page.goto(origin,{waitUntil:'domcontentloaded'});
    await page.locator('flt-semantics-placeholder').evaluate(e => e.click());
    await clickLabel(/2 Bekleyen teklif/);
    await seen('Teklifler (2)');
    await seen('toplam 2 teklif');
    let screen = await snapshot();
    assert.ok(screen.includes('QA-10-R10') && !screen.includes('Eski depo') && !screen.includes('Depo ilk'),screen);
    if (width === 1440) {
      assert.ok(screen.includes('QA-30-R0'));
      await clickLabel(/^Gönderildi/);
      await seen('Teklifler (0)');
      await clickLabel(/^Tümü/);
    }
    await page.getByRole('group',{name:/QA-10-R10/}).first().click();
    await seen('R10 (Güncel)');
    await seen('Revizyon Geçmişi (4)');
    await clickLabel(/^R1\b/);
    await seen('R1 (Geçmiş)');
    await seen('Eski depo');
    assert.ok(!page.url().includes('edit'));
    await clickLabel(/^R10\b/);
    await seen('R10 (Güncel)');
    assert.deepEqual(writes,[]);
    assert.deepEqual(errors,[]);
    console.log('PASS',width,'list, active revision, history, no writes');
  } catch (error) {
    console.error((await snapshot()).slice(0,1800),reads.slice(-10),errors);
    throw error;
  } finally { await context.close(); }
}
(async () => {
  const browser = await chromium.launch({executablePath:process.env.EDGE_PATH,headless:true,
    args:['--no-first-run','--disable-background-networking','--enable-unsafe-swiftshader','--host-resolver-rules=MAP * ~NOTFOUND']});
  try { for (const width of [1440,390,320]) await run(browser,width); }
  finally { await browser.close(); }
})().catch(error=>{console.error(error);process.exitCode=1;});
