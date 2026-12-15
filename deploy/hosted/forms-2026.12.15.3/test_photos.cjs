// Offline test for the actual hosted service PDF, with no customer data.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { chromium } = require(process.env.PW_MODULE || 'playwright');
const [shell, bundle] = process.argv.slice(2);
const origin = 'https://teklif.gudeteknoloji.com';
const visit = {id:7, technician_user_id:1, customer_id:1, service_code:'QA-7', customer_company_name:'Test Firması',
  scheduled_date:'2026-12-15T09:00:00', created_at:'2026-12-15T09:00:00', pricing_version:2,
  items:[], status:'completed', charge_type:'paid', grand_total:350};
const photos = [1,2,3].map(id => ({id,visit_id:7,caption:'Deneme '+id,client_uid:'test'+id,
  content_type:'image/png',size_bytes:200,stored_path:'photo'+id+'.png',source:id===2?'gallery':'camera'}));
const images = ['iVBORw0KGgoAAAANSUhEUgAAAGQAAABGCAIAAAC15KY+AAAAqUlEQVR4nO3SsREAIAwDscD+O8MK+V6qXf35vGHrrpeIVXhWIFYgViBWIFYgViBWIFYgViBWIFYgViBWIFYgViBWIFYgViBWIFYgViBWIFYgViBWIFYgViBWIFYgViBWIFYgViBWIFYgViBWIFYgViBWIFYgViBWIFYgViBWIFYgViBWIFYgViBWIFYgViBWIFYgViBWIFYgViBWIFYgViBWIFYgViDW7H3UbQGLgqqASQAAAABJRU5ErkJggg==', 'iVBORw0KGgoAAAANSUhEUgAAADcAAABfCAIAAADDHsgmAAAAq0lEQVR4nNXOMQEAIAzAsK7+PYMFPtYoyMBhPSmQAimQAimQAimQAimQAimQAimQAimQAimQAimQAimQAimQAimQAimQAimQAimQAimQAimQAimQAimQAimQAimQAimQAimQAimQAimQAimQAimQAimQAimQAimQAimQAimQAimQAimQAimQAimQAimQAimQAimQAimQAimQAimQAimQAimQAimQAinwd+DJBXgVAb3EBTRuAAAAAElFTkSuQmCC', 'iVBORw0KGgoAAAANSUhEUgAAAGMAAAA3CAIAAACXRmMjAAAAiklEQVR4nO3SMREAIAADsYJypGPhBSRzp7+evVHctEKpzqcqpSqlKqUqpSqlKqUqpSqlKqUqpSqlKqUqpSqlKqUqpSqlKqUqpSqlKqUqpSqlKqUqpSqlKqUqpSqlKqUqpSqlKqUqpSqlKqUqpSqlKqUqpSqlKqUqpSqlKqUqpSqlKqUqpSqlKqUWfQYCAO6btEkgAAAAAElFTkSuQmCC'];
const mime = {'.js':'application/javascript','.wasm':'application/wasm','.json':'application/json',
  '.html':'text/html','.ttf':'font/ttf','.otf':'font/otf','.png':'image/png'};
async function run(browser, width) {
  const context = await browser.newContext({viewport:{width, height:920}, offline:true,
    serviceWorkers:'block', locale:'tr-TR'});
  const errors = [], writes = [], reads = [];
  let preview = false, failed = false;
  await context.addInitScript(() => {
    sessionStorage.setItem('gude_session_token','fixture');
    const read=window.fetch;
    window.fetch=(input,init)=>{
      if(init && init.cache==='no-store' && String(input).includes('/visits/7/photos')) {
        init.headers['x-fixture-preview']='true';
      }
      return read(input,init);
    };
    const create=URL.createObjectURL.bind(URL);
    window.pdfBlobs=new Map();
    URL.createObjectURL=blob=>{const u=create(blob); if (blob.type==='application/pdf') window.pdfBlobs.set(u,blob);return u};
  });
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
        roles:['sales','service'],homes:['sales','service'],start_screen:'service',company_name:'QA'};
      if (endpoint === '/customers') data = [{id:1,full_name:'QA Firma'}];
      if (endpoint === '/visits') data=[visit];
      if (endpoint === '/visits/7') data=visit;
      if (preview && req.headers()['x-fixture-preview']==='true') {
        if(req.headers().authorization !== 'Bearer fixture') errors.push('Missing authorization');
        if (!failed && ((width===390 && endpoint==='/visits/7/photos') ||
            (width===320 && endpoint==='/visits/7/photos/2/content'))) {
          failed=true;
          return route.fulfill({status:503,json:{}});
        }
      }
      if (endpoint === '/visits/7/photos') data=photos;
      const content=endpoint.match(/^\/visits\/7\/photos\/(\d+)\/content$/);
      if (content) return route.fulfill({body:Buffer.from(images[Number(content[1])-1],'base64'),contentType:'image/png'});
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
    await clickLabel(/Test Firması|QA-7/);
    preview=true;
    await clickLabel(/^Yazdır/);
    if(width!==1440){
      await seen('Servis PDF onizlemesi acilamadi');
      assert.equal(failed,true);
      await clickLabel(/^Fotoğraflar/);
      await page.getByRole('button',{name:'Tekrar dene'}).click();
    }
    const viewer=page.locator('iframe[title="QA-7.pdf"]');
    await viewer.waitFor({state:'attached',timeout:9000});
    const readPdf = async frame => {
      const src = await frame.getAttribute('src');
      return Buffer.from(await page.evaluate(async url => {
        return Array.from(new Uint8Array(await window.pdfBlobs.get(url).arrayBuffer()));
      },src));
    };
    const widths = bytes => [...bytes.toString('latin1').matchAll(/\/Width\s*(\d+)\b/g)]
      .map(m=>Number(m[1])).sort((a,b)=>a-b);
    const all=await readPdf(viewer);
    assert.deepEqual(widths(all),[55,99,100]);
    const initialUrl=await viewer.getAttribute('src');
    await clickLabel(/^Fotoğraflar/);
    const boxes=page.locator('dialog input[type=checkbox]');
    assert.equal(await boxes.count(),3);
    for(let i=0;i<3;i++) assert(await boxes.nth(i).isChecked());
    await boxes.nth(1).uncheck();
    await page.getByRole('button',{name:'Uygula'}).click();
    await seen('Fotoğraflar (2/3)');
    await viewer.waitFor({state:'attached'});
    assert.notEqual(await viewer.getAttribute('src'),initialUrl);
    const selected=await readPdf(viewer);
    assert.deepEqual(widths(selected),[99,100]);
    const event=page.waitForEvent('download');
    await clickLabel(/^İndir/);
    const download=await event;
    assert.equal(download.suggestedFilename(),'QA-7.pdf');
    assert.ok(fs.readFileSync(await download.path()).equals(selected));
    await clickLabel(/^Fotoğraflar/);
    assert.equal(await boxes.nth(1).isChecked(),false);
    await boxes.first().uncheck();
    await page.getByRole('button',{name:'Vazgeç'}).click();
    await clickLabel(/^Fotoğraflar/);
    assert(await boxes.first().isChecked());
    await boxes.first().uncheck();
    await boxes.last().uncheck();
    await page.getByRole('button',{name:'Uygula'}).click();
    await seen('Fotoğraflar (0/3)');
    await viewer.waitFor({state:'attached'});
    assert.deepEqual(widths(await readPdf(viewer)),[]);
    await clickLabel(/^Fotoğraflar/);
    await boxes.nth(1).check();
    await page.getByRole('button',{name:'Uygula'}).click();
    await seen('Fotoğraflar (1/3)');
    await viewer.waitFor({state:'attached'});
    const finalPdf=await readPdf(viewer);
    assert.deepEqual(widths(finalPdf),[55]);
    await clickLabel(/^Yazdır/);
    const printFrame=page.locator('iframe#__net_nfet_printing__');
    await printFrame.waitFor({state:'attached'});
    assert.ok((await readPdf(printFrame)).equals(finalPdf));
    assert.deepEqual(writes,[]);
    assert.deepEqual(errors,[]);
    console.log('PASS',width,'visit, photos, no writes');
  } catch (error) {
    console.error((await snapshot()).slice(0,3200),reads.slice(-10),errors);
    throw error;
  } finally { await context.close(); }
}
(async () => {
  const browser = await chromium.launch({executablePath:process.env.EDGE_PATH,headless:true,
    args:['--no-first-run','--disable-background-networking','--enable-unsafe-swiftshader','--host-resolver-rules=MAP * ~NOTFOUND']});
  try { for (const width of [1440,390,320]) await run(browser,width); }
  finally { await browser.close(); }
})().catch(error=>{console.error(error);process.exitCode=1;});
