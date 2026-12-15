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
async function run(browser, width, kind) {
  const sales = kind==='quotes'
  const id = sales?20:7
  const code = sales?'QA-10-R10':'SERVIS-7'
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
        if (endpoint==='/form-activity/'+kind+'/'+id) return route.fulfill({status:204});
        return route.fulfill({ status:405 });
      }
      reads.push(endpoint);
      let data = [];
      if (endpoint==='/form-activity/'+kind) data=[{id,code,title:'Deneme',count:12}];
      if (endpoint==='/visits'||endpoint==='/visits/7') {
        const v={id:7,customer_id:1,technician_user_id:1,service_code:'SERVIS-7',customer_company_name:'Test Firması',pricing_version:2,scheduled_date:'2026-12-15T09:00:00',created_at:'2026-12-15T09:00:00',items:[],status:'completed',charge_type:'paid'};
        data = endpoint==='/visits'?[v]:v;
      }
      if (endpoint === '/auth/me') data = {id:1,username:'qa',full_name:'QA',email:'qa@example.invalid',
        roles:['sales','service'],homes:['sales','service'],start_screen:sales?'sales':'service',company_name:'QA'};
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
    if (sales) await clickLabel(/2 Bekleyen teklif/);
    else await page.getByRole("button",{name:/Tümü/}).last().click()
    await seen(sales?'Teklifler (2)':'Servis Formları (1)');
    await clickLabel(/Sık düzenlenenler/)
    await page.locator('dialog#edit-ranking section button').filter({hasText:code}).click()
    await page.waitForURL('**/'+kind+'/'+id+'/edit')
    await page.waitForTimeout(700)
    assert.deepEqual(writes,['/form-activity/'+kind+'/'+id])
    assert.deepEqual(errors,[])
    console.log('PASS',width,kind,'ranking, edit, counted once')
  } catch (error) {
    console.error((await snapshot()).slice(0,1800),reads.slice(-10),errors);
    throw error;
  } finally { await context.close(); }
}
(async () => {
  const browser = await chromium.launch({executablePath:process.env.EDGE_PATH,headless:true,
    args:['--no-first-run','--disable-background-networking','--enable-unsafe-swiftshader','--host-resolver-rules=MAP * ~NOTFOUND']});
  try { for (const width of [1440,320]) for(const kind of ['quotes','visits']) await run(browser,width,kind); }
  finally { await browser.close(); }
})().catch(error=>{console.error(error);process.exitCode=1;});
