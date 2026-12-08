'use strict';
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const {chromium}=require('playwright');
const [bundle,baseline]=process.argv.slice(2);
const root='https://teklif.gudeteknoloji.com',mime={'.js':'application/javascript','.wasm':'application/wasm','.html':'text/html','.json':'application/json','.ttf':'font/ttf','.otf':'font/otf'};
const product={id:500,sku:'QA-M1',name:'Örnek Ürün',model_code:'M1',product_type:'inventory',price_currency:'TRY',list_price:1500,unit:'Adet',vat_rate:20,is_active:true,created_at:'2026-12-08T00:00:00Z'};
const current={id:43,kind:'purchase',product_id:500,product_name:'Örnek Ürün',quantity:2,unit_cost:'810.0',currency:'TRY',incoming_invoice_id:20,invoice_number:'TEST-0043',invoice_date:'2026-12-01',supplier:'Örnek Tedarikçi',net_unit_cost:'801.0',unit_cost_usd:'20.025',invoice_usd_rate:'40',rate_source:'invoice',rate_date:'2026-12-01'};
const older={id:41,kind:'purchase_reversal',quantity:-2,unit_cost:'782.5',currency:'TRY',incoming_invoice_id:16};
const draft=(editable,currency)=>({id:501,status:editable?'draft':'confirmed',source_kind:'ubl_xml',content_type:'application/xml',original_name:'örnek.xml',fields:{currency,invoice_number:'TEST-0043',invoice_date:'2026-12-01',invoice_usd_rate:40,invoice_eur_rate:52.75,supplier:'Örnek Tedarikçi',expense_description:'Örnek ürün alımı',amount:1602,lines:[]},extracted_fields:{},flags:{},incoming_invoice_id:editable?null:20,created_at:'2026-12-01T00:00:00Z'});
(async()=>{
 const browser=await chromium.launch({executablePath:process.env.PLAYWRIGHT_EXECUTABLE_PATH,headless:true,args:['--no-first-run','--disable-background-networking','--enable-unsafe-swiftshader','--host-resolver-rules=MAP * ~NOTFOUND']});
 try {for(const [role,screen,editable,currency] of [['admin','/products/500'],['accounting','/products/500'],['sales','/products/500'],['admin','/documents/501',false,'TRY'],['accounting','/documents/501',true,'EUR'],['accounting','/documents/501',true,'TRY']]){
 if(process.env.RECEIPT_QA_EDIT_ONLY && !editable)continue;
 const space=await browser.newContext({serviceWorkers:'block',locale:'tr-TR',viewport:{width:1280,height:1800}});
 const user={id:1,username:'qa',full_name:'QA',roles:[role],homes:[role==='accounting'?'accounting':'sales'],start_screen:role==='accounting'?'accounting':'sales'};
 const requests=[],errors=[],writes=[];let page;
 try{
 await space.addInitScript(()=>sessionStorage.setItem('gude_session_token','qa-only-session'));
 await space.route('**/*',async route=>{
 const u=new URL(route.request().url()),rel=decodeURIComponent(u.pathname).slice(1)||'index.html';let response=[];
 if(rel.startsWith('api/')){
 requests.push(rel+u.search);
 if(route.request().method()==='PATCH')writes.push(route.request().postDataJSON());
 if(rel.endsWith('auth/me'))response=user;
 else if(/^api\/v1\/products\/?$/.test(rel))response=[product];
 else if(rel.endsWith('products/500/purchases'))response=u.searchParams.has('before_id')?{movements:[older],next_before_id:null}:{movements:[current],next_before_id:42};
 else if(rel.endsWith('products/500'))response=product;
 else if(rel.endsWith('drafts/501'))response=draft(editable,currency);
 else if(rel.endsWith('drafts/501/ledger'))response={draft:draft(editable,currency),invoices:[{id:20,is_active:true,invoice_number:'TEST-0043',amount:1602,currency:'TRY'}],movements:[current],expense_lines:0};
 else if(rel.endsWith('drafts/501/cost-preview'))response={direction:'purchase',rows:[]};
 else if(rel.includes('company-profile'))response={display_name:'QA',scope:'company',revision:0};
 return route.fulfill({json:response});
 }
 if(!['teklif.gudeteknoloji.com','www.gstatic.com'].includes(u.hostname))return route.abort();
 const remoteKit=u.hostname==='www.gstatic.com'&&rel.includes('canvaskit');
 const relfile=remoteKit?'canvaskit/'+(rel.includes('/chromium/')?'chromium/':'')+path.basename(rel):rel;
 const file=rel==='main.dart.js'?bundle:path.join(baseline,relfile);
 if(!fs.existsSync(file)||!fs.statSync(file).isFile())return route.abort();
 return route.fulfill({path:file,contentType:mime[path.extname(file)]||'application/octet-stream',headers:{'Access-Control-Allow-Origin':'*'}});
 });
 await space.setOffline(true);page=await space.newPage();page.on('pageerror',e=>errors.push(String(e)));
 await page.goto(root+'/#'+screen,{waitUntil:'domcontentloaded'});
 const placeholder=page.locator('flt-semantics-placeholder');await placeholder.waitFor({state:'attached'});await placeholder.evaluate(e=>e.click());
 await page.waitForTimeout(850);if(!page.url().endsWith(screen))await page.evaluate(hash=>location.hash=hash,screen);
 const waitText=async s=>{await page.waitForFunction(s=>document.querySelector('flt-glass-pane')?.shadowRoot?.textContent?.includes(s)||document.body.innerText.includes(s),s,{timeout:3000}).catch(()=>{});for(let i=0;i<24;i++){const snap=await page.locator('body').ariaSnapshot();if(snap.includes(s))return snap;await page.waitForTimeout(100)}throw Error('Missing '+s)};
 if(screen.includes('products')){
 await waitText('Örnek Ürün');
 if(role==='sales'){assert(!(await page.locator('body').ariaSnapshot()).includes('Faturalı stok girişleri'));assert(!requests.some(x=>x.includes('/purchases')));}
 else{const first=await waitText('TEST-0043');assert(first.includes('20,025 USD')&&first.includes('01.12.2026')&&first.includes('USD/TRY 40')&&first.includes('801 TRY'));
 await page.getByRole('button',{name:'Daha eski girişleri göster'}).click({force:true});const next=await waitText('USD birim maliyeti kayıtlı değil.');assert(next.includes('Ters kayıt')&&next.includes('TEST-0043'));assert(requests.some(x=>x.includes('before_id=42')));}
 } else if(!editable){const view=await waitText('Stok birimi başına');assert(view.includes('20,025 USD')&&view.includes('01.12.2026'));}
 else{const view=await waitText('USD');assert.equal(view.includes('Faturadaki EUR/TRY kuru (varsa)'),currency==='EUR');
 const save=page.getByRole('button',{name:/taslağı kaydet/i});
 for(let i=0;i<9&&!await save.count();i++){await page.mouse.move(640,1240);await page.mouse.wheel(0,690);await page.waitForTimeout(150)}await save.click({force:true,timeout:2500});for(let poll=0;poll<12&&!writes.length;poll++)await page.waitForTimeout(200);assert(writes.length,'Missing draft save');
 assert.equal(Number(writes[0].fields.invoice_usd_rate),40);if(currency==='EUR')assert.equal(Number(writes[0].fields.invoice_eur_rate),52.75);else assert.equal(writes[0].fields.invoice_eur_rate,null);}
 assert.deepEqual(errors,[]);console.log('PASS',role,screen,editable,currency);
 }catch(err){if(page)console.error({url:page.url(),requests,errors,semantics:(await page.locator('body').ariaSnapshot()).slice(0,12500)});throw err}
 finally{await space.close()}
 }}finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1;});
