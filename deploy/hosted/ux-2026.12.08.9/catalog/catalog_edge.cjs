// Run the real compiled app with isolated synthetic HTTP responses.
const path = require('node:path'), os = require('node:os'), fs = require('node:fs');
const assert = require('node:assert/strict');
const { chromium } = require(process.env.PLAYWRIGHT_MODULE || 'playwright');
const root = process.env.CATALOG_WEB_ROOT || path.join(os.tmpdir(), 'teklifpro-archive-web-qa-20261208');
const bundle = process.argv[2] || path.join(__dirname, 'main.dart.js');
const actor = {id:8,email:'qa@example.invalid',full_name:'Katalog QA',username:'qa',roles:['admin'],homes:['sales'],start_screen:'sales',company_name:'QA',can_manage_companies:true};
const products = [
 {id:2,list_price:120.5,service_price_usd:12.25,site_price_usd:1234.50,name:'Ortak A',model_code:'MODEL-A',sku:'QA-2',display_name:'Ortak A',category:'Kamera',sub_category:'IP',device_type:'Bullet',product_type:'inventory'},
 {id:1,name:'Ortak B',model_code:'MODEL-B',sku:'QA-1',display_name:'Ortak B',category:'Bakım',product_type:'service'},
 {id:3,name:'Kapalı ürün',model_code:'PASSIVE-ONLY',sku:'QA-3',display_name:'Kapalı ürün',category:'Depo',is_active:false},
].map(row=>({created_at:'2026-12-08T10:00:00',price_currency:'USD',service_price_usd:1,site_price_usd:2,is_active:true, ...row}));
const mime={'.js':'application/javascript','.wasm':'application/wasm','.html':'text/html','.json':'application/json','.ttf':'font/ttf','.otf':'font/otf','.png':'image/png'};
(async()=>{
  const browser=await chromium.launch({executablePath:process.env.EDGE_PATH || 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe',headless:true,args:['--no-first-run','--disable-background-networking','--enable-unsafe-swiftshader','--host-resolver-rules=MAP * ~NOTFOUND']});
  try {
    for(const width of [390,320,1440]){
      const ctx=await browser.newContext({viewport:{width,height:850},locale:'tr-TR',serviceWorkers:'block'});
      const seen=[],errors=[];
      await ctx.addInitScript(()=>sessionStorage.setItem('gude_session_token','qa-session'));
      await ctx.route('**/*',async r=>{
        const url=new URL(r.request().url()),p=decodeURIComponent(url.pathname);
        if(p.startsWith('/api/')){
          seen.push(url.search);
          const data=p.endsWith('/auth/me')?actor:p.includes('/products')?products.filter(p=>url.searchParams.get('include_inactive')==='true'||p.is_active):p.includes('company-profile')?{display_name:'QA',revision:0,scope:'company'}:[];
          return r.fulfill({json:data});
        }
        let rel=p.slice(1)||'index.html';
        if(url.hostname==='www.gstatic.com'&&p.includes('canvaskit/'))rel='canvaskit/'+(p.includes('/chromium/')?'chromium/':'')+p.split('/').pop();
        const file=rel==='main.dart.js'?bundle:path.join(root,rel);
        if(!fs.existsSync(file)||!fs.statSync(file).isFile())return r.abort();
        return r.fulfill({path:file,contentType:mime[path.extname(file)]||'application/octet-stream',headers:{'Access-Control-Allow-Origin':'*'}});
      });
      await ctx.setOffline(true);
      const page=await ctx.newPage();page.on('pageerror',e=>errors.push(String(e)));
      page.on('console',e=>{if(e.type()==='error' && /Exception|overflowed|TypeError|ErrorWidget/i.test(e.text()))errors.push(e.text())});
      const controls=name=>page.getByRole('button',{name,exact:true});
      try {
        await page.goto('https://teklif.gudeteknoloji.com/#/products',{waitUntil:'domcontentloaded'});
        const ph=page.locator('flt-semantics-placeholder');await ph.waitFor({state:'attached',timeout:30000});await ph.evaluate(e=>e.click());
        await page.getByRole('button',{name:/Yeni Teklif Firma/}).waitFor({timeout:15000});await page.evaluate(()=>location.hash='/products');await controls('Filtreler').waitFor({timeout:8000});
        if(width===1440){
          const first=page.getByRole('group',{name:/MODEL-A Ortak A/}).last();
          const labels=await first.getAttribute('aria-label')||await first.innerText();
          assert(/Servis: 12,25 USD/.test(labels)&&/Site: 1.234,50 USD/.test(labels)&&/Liste: 120,50 USD/.test(labels));
          if(process.env.CATALOG_SCREENSHOT)await page.screenshot({path:process.env.CATALOG_SCREENSHOT});
        }
        const open=controls('Ürün işlemleri').first(); const actionBox=await open.boundingBox();
        assert(actionBox.y<500 && actionBox.x>=0 && actionBox.x+actionBox.width<=width);
        await controls('Filtreler').click();
        if(process.env.CATALOG_DUMP)console.log('OPEN',await page.locator('body').ariaSnapshot());
        const category=page.getByRole('button',{name:/Kategori.*Tümü|Tümü.*Kategori/i}).first();
        await category.click({timeout:2500});
        await page.getByRole('menuitem',{name:'Kamera',exact:true}).click({timeout:4000});
        await controls('Filtreler (1)').waitFor();
        await controls('Filtreler (1)').click();
        const field=page.getByRole('textbox').first();await field.fill('MODEL-A');
        await controls('Aramayı temizle').click();
        assert(await controls('Kategori: Kamera').count()===1);
        await controls('Kategori: Kamera').click();
        await controls('Filtreler').waitFor();
        assert(await controls('Ürün işlemleri').count()===2);
        await controls('Filtreler').click();
        await controls('Durum Tüm durumlar').click();await page.getByRole('menuitem',{name:'Sadece pasif',exact:true}).click();
        await page.getByRole('group',{name:/PASSIVE-ONLY/}).first().waitFor();
        await controls('Filtreler (1)').click();
        await field.click({position:{x:20,y:14}});await page.keyboard.insertText('PASSIVE');await controls('Aramayı temizle').waitFor({timeout:4000});
        await page.waitForFunction(()=>document.querySelector('input')?.value==='PASSIVE',{},{timeout:3000}).catch(()=>{});
        await page.waitForTimeout(500);
        await controls('Filtreleri Temizle').click();
        await controls('Aramayı temizle').waitFor({timeout:3000});
        await controls('Aramayı temizle').click();
        await controls('Ürün işlemleri').first().waitFor();
        assert(await page.getByRole('group',{name:/PASSIVE-ONLY/}).count()===0);
        assert(seen.some(term=>term.includes('include_inactive=true')&&term.includes('search=PASSIVE')));
        if(width<=390){assert(await controls('Profilim').count()===1);assert(await controls('Satış').count()===1);}
        await controls('Katalog İşlemleri').click();
        assert((await page.locator('body').ariaSnapshot()).includes('Excel'));
        if(width===390){await page.mouse.click(6,600);await controls('Filtreler').waitFor({timeout:3000});}
        if(width===390){
          await controls('Filtreler').click();
          await controls('Durum Tüm durumlar').click();await page.getByRole('menuitem',{name:'Sadece pasif',exact:true}).click();
          await page.getByRole('group',{name:/PASSIVE-ONLY/}).first().waitFor();
          await controls('Filtreler (1)').click();await controls('Ürün işlemleri').first().click();
          await page.getByRole('menuitem',{name:'Ürünü Göster',exact:true}).click();
          await page.getByRole('heading',{name:/PASSIVE-ONLY/}).waitFor({timeout:5000});
          await controls('Ürün işlemleri').click();await page.getByRole('menuitem',{name:'Düzenle',exact:true}).click();
          await page.getByRole('heading',{name:/Ürünü Düzenle/}).waitFor({timeout:5000});
          const edit=await page.locator('body').ariaSnapshot();
          if(process.env.CATALOG_DUMP)console.log('EDIT',edit);
          assert(edit.includes('Kapalı ürün')||edit.includes('PASSIVE-ONLY'));
        }
        const beforeQuote=seen.length;
        await page.evaluate(()=>location.hash='/quotes/new');
        await page.waitForTimeout(800);

        const picker=page.getByRole('textbox',{name:'Ürün ara',exact:true});await picker.click();await page.keyboard.insertText('PASSIVE-ONLY');await page.waitForTimeout(500);let matches=await page.locator('body').ariaSnapshot();
        assert(!matches.includes('Kapalı ürün'));
        await picker.press('Control+a');await page.keyboard.insertText('MODEL-A');await page.waitForTimeout(350);
        matches=await page.locator('body').ariaSnapshot();
        if(process.env.CATALOG_DUMP)console.log('PICKER',matches);
        if(width<=390)await page.getByRole('button',{name:/MODEL-A Ortak A/}).waitFor({timeout:5000});
        assert(!seen.slice(beforeQuote).some(t=>t.includes('include_inactive')));
        assert.deepEqual(errors,[]);
        console.log(JSON.stringify({width,firstAction:actionBox,filters:true,clearSearch:true,excel:true}));
      } catch(e) {console.log(await page.locator('body').ariaSnapshot());console.log(errors);throw e}
      finally {await ctx.close();}
    }
  } finally {await browser.close();}
})().catch(e=>{console.error(e);process.exitCode=1});
