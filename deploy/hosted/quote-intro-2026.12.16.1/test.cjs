const {chromium}=require(process.env.PW_MODULE || "playwright");
const assert=require("node:assert/strict");
const fs=require("node:fs");
const path=require("node:path");
const crypto=require("node:crypto");
const [source, bundle, sample]=process.argv.slice(2);
let downloads=0;
const testQuote={id:101,customer_id:17,quote_code:"QA-101-R0",title:"Yerel deneme",status:"draft",created_at:"2026-12-08T12:00:00",show_vat:true,customer_company_name:"QA Alıcı",subtotal:100,vat_total:20,total_amount:120,base_currency:"TRY",display_currency:"TRY",items:[{description:"Deneme ürünü",quantity:1,unit_price:100,vat_rate:20,total_price:120,product_code:"QA-1"}]};
const first=testQuote.items[0];
testQuote.items.push(...['SC500','NONE','QA-1','BROKEN','AMBIG','UNSAFE'].map(code=>({...first,product_code:code})));
const asset='assets/product_images/sc500.jpg';
const products=[{id:1,sku:'QA-1',model_code:'SC500',image_url:asset},
  {id:2,sku:'BROKEN',source_image_path:'assets/product_images/missing.jpg'},
  {id:3,sku:'OTHER',model_code:'AMBIG',image_url:asset},
  {id:4,sku:'OTHER2',model_code:'AMBIG',image_url:asset},
  {id:5,sku:'UNSAFE',image_url:'https://invalid.example/assets/product_images/sc500.jpg'}];
const actor={id:8,email:"qa@example.invalid",full_name:"QA Yetkili",username:"qa",roles:["admin"],homes:["sales"],start_screen:"sales",company_name:"QA",can_manage_companies:true};
const author={is_gude_workspace:true,full_name:"QA Hazırlayan",email:"author@example.invalid",phone:"0555 000 00 00",company_name:"QA"};
const options=new Set(), errs=[], calls=[];
const rootUrl="https://teklif.gudeteknoloji.com";
(async()=>{
const browser=await chromium.launch({executablePath:"C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe",headless:true,args:["--no-first-run","--disable-background-networking","--enable-unsafe-swiftshader","--host-resolver-rules=MAP * ~NOTFOUND"]});
const context=await browser.newContext({viewport:{width:1280,height:900},locale:"tr-TR",serviceWorkers:"block"});
await context.addInitScript(()=>{
 sessionStorage.setItem("gude_session_token","qa-session");
 window.__testRenders=[];window.__testBlobs=new Map();const create=URL.createObjectURL.bind(URL);URL.createObjectURL=blob=>{const u=create(blob);window.__testBlobs.set(u,blob);return u;};
});
await context.route("**/*",async route=>{
const req=route.request(),url=new URL(req.url()),p=decodeURIComponent(url.pathname),short=p.replace(/^\/api\/v1/,"");
if(p.startsWith("/api/")){
 calls.push(short);
 let data=[];
 if(short==="/auth/me")data=actor;
 else if(short==="/quotes/"||short==="/quotes"||short==="/quotes/101/revisions")data=[testQuote];
 else if(short==="/quotes/101"||short==="/quotes/101/print-author"){if(req.headers()["authorization"]!=="Bearer qa-session")throw Error("auth missing");data=short.endsWith("author")?author:testQuote;}
 else if(short==="/products/") data=products;
 else if(short.includes("company-profile"))data={display_name:"QA",instance_id:null,scope:"company",revision:0,logo_url:null};
 return route.fulfill({json:data});
}
let rel=p.slice(1)||"index.html";
if(url.hostname==="www.gstatic.com"&&p.includes("canvaskit/"))rel="canvaskit/"+(p.includes("/chromium/")?"chromium/":"")+p.split("/").pop();
let file=path.join(source,rel);
if(rel==='main.dart.js')file=bundle;if(rel==='index.html')file=path.join(path.dirname(bundle),rel);if(rel==='gude-quote-logo-v7.png')file=path.join(path.dirname(bundle),rel);
if(rel==='quote-print-render-v10.js'||rel==='quote-print-data-v10.js')file=path.join(path.dirname(bundle),rel);
if(rel==='assets/'+asset){
 assert.equal(url.origin,rootUrl); assert.equal(req.headers().authorization,undefined);
 downloads++; return route.fulfill({path:sample,contentType:'image/jpeg'});
}
if(url.hostname.includes("fonts.gstatic")||!fs.existsSync(file)||!fs.statSync(file).isFile())return route.abort();
const mime={".js":"application/javascript",".wasm":"application/wasm",".json":"application/json",".html":"text/html",".ttf":"font/ttf",".otf":"font/otf",".png":"image/png"};
return route.fulfill({path:file,contentType:mime[path.extname(file)]||"application/octet-stream",headers:{"Access-Control-Allow-Origin":"*"}});
});
await context.setOffline(true);
const page=await context.newPage();
page.on("pageerror",err=>errs.push(err.message));
const snap=()=>page.locator("body").ariaSnapshot();
try{
await page.goto(rootUrl+"/#/quotes/101",{waitUntil:"domcontentloaded"});
const ph=page.locator("flt-semantics-placeholder");await ph.waitFor({state:"attached",timeout:30000});await ph.evaluate(e=>e.click());

await page.addScriptTag({url:"/quote-print-render-v10.js"});
await page.evaluate(()=>{const render=window.rawRenderer=window.teklifRenderQuotePdf;window.teklifRenderQuotePdf=async o=>{window.__lastData=o;const bytes=await render(o);window.__testRenders.push([o.style,o.showVat,o.kind,bytes.length,Object.keys(o.productImages).join(",")]);return bytes;}});
await page.getByRole("button",{name:/Yerel deneme/}).first().click();const open=page.getByRole("button",{name:"Çıktı",exact:true});
await open.waitFor({timeout:10000});await open.click();
const viewer=page.locator('iframe[title$=".pdf"]');
await viewer.waitFor({state:"attached",timeout:20000});
assert.equal(downloads,1);
const promoBtn=page.getByRole("button",{name:/^Tanıtım/});
await promoBtn.waitFor({timeout:5500});
await promoBtn.click();
const modal=page.locator('dialog.tpIntro');
await modal.waitFor({timeout:4000});
await modal.locator('select').nth(1).selectOption('hotel');
await modal.locator('.promo textarea').fill('Özel otel metni. Oda ve kanal planı.');
await modal.getByLabel(/hatırla/).check();
const original=await viewer.getAttribute('src');
await modal.getByRole('button',{name:'Uygula'}).click();
await page.waitForFunction(u=>document.querySelector('iframe[title$=".pdf"]')?.src?.startsWith('blob:')&&document.querySelector('iframe[title$=".pdf"]').src!==u,original,{timeout:10000});
assert.equal(await page.evaluate(()=>window.__lastData.intro.ad.name),'Otel uydu sistemleri');
const file=await page.evaluate(async()=>Array.from(new Uint8Array(await window.__testBlobs.get(document.querySelector('iframe[title$=".pdf"]').src).arrayBuffer())));
fs.writeFileSync('editor.pdf',Buffer.from(file));
await promoBtn.click();
await modal.locator('select').nth(0).selectOption('list');
await modal.locator('select').nth(1).selectOption('home');
await modal.getByRole('button',{name:'Vazgeç'}).click();
assert.equal(await page.evaluate(()=>window.__lastData.intro.ad.name),'Otel uydu sistemleri');
console.log('PASS editor apply/cancel');
for(const key of ['central','hotel','home','site','service','pdks','camera']){
 const bytes=await page.evaluate(async key=>{
  const data=window.__lastData,lib=window.teklifIntro;
  if(!lib.read(data).remember)throw Error('preference lost');
  const items=['MAKIM-T250-ECO','MAKIM-T150-MSWG','SC500'].map((code,i)=>({...data.quote.items[0],description:'Test ürünü',quantity:i===2?8:2,unit:'Adet',product_code:code}));
  const fake={...data,quote:{...data.quote,id:333,title:'Kart ve QR kontrollü turnike sistemi',items},productImages:{}};
  const s=lib.read(fake);s.pick=key;s.enabled=true;s.layout=['central','service','home'].includes(key)?'list':'gallery';
  const intro=lib.materialize(fake,s,{});
  return Array.from(await window.rawRenderer({...fake,intro}));
 },key);
 fs.writeFileSync(key+'.pdf',Buffer.from(bytes));
}
await page.setViewportSize({width:360,height:800});
await page.evaluate(()=>{const d=window.__lastData;window.teklifIntro.editor(d,window.teklifIntro.read(d),new Set())});
await modal.waitFor();assert(await modal.evaluate(d=>d.scrollWidth<=d.clientWidth&&d.getBoundingClientRect().width<=innerWidth));
await modal.getByRole('button',{name:'Vazgeç'}).click();
await page.setViewportSize({width:1280,height:900});
console.log("PASS seven promos and narrow editor");
const btn=n=>page.getByRole("button",{name:"Ürün görselleri ("+n+"/3)",exact:true});
const change=async(n,selector,apply=true)=>{
 const previous=await viewer.getAttribute('src');
 await btn(n).click({timeout:4000});
 const box=page.locator('dialog input').nth(selector);
 await box.click({timeout:3000});
 await page.getByRole('button',{name:apply?'Uygula':'Vazgeç',exact:true}).click();
 if(apply) await page.waitForFunction(old=>{const current=document.querySelector('iframe[title$=".pdf"]');return current&&current.src!==old},previous,{timeout:6000});
};
const selection=()=>page.evaluate(()=>window.__testRenders.at(-1).at(-1));
assert.equal(await selection(),'0,1,3');
await change(3,0,false);
assert.equal(await selection(),'0,1,3');
await change(3,0);
assert.equal(await selection(),'');
await change(0,0);
await change(3,3);
assert.equal(await selection(),'0,1');
async function choose(current,next,want,wait=true){
 const control=page.getByRole("button",{name:current,exact:true});
 await control.click({timeout:5000});
 const opt=page.getByRole("menuitem",{name:next,exact:true});
 await opt.waitFor({timeout:5000});
 const box=await opt.boundingBox();
 await page.mouse.click(box.x+box.width/2,box.y+box.height/2);
 await page.getByRole("button",{name:next,exact:true}).waitFor({timeout:5000});
 if(wait)await page.locator('iframe[title="'+want+'"]').waitFor({state:"attached",timeout:7000});
}
const name=(style,vat,kind="Teklif")=>kind+"_QA-101-R0_"+style+"_kdv-"+(vat?"dahil":"haric")+".pdf";
await choose("Kurumsal","Teknik",name("teknik",true));
await choose("KDV dahil","KDV hariç",name("teknik",false));
await choose("Teknik","Sade",name("sade",false));
await choose("Sade","Kurumsal",name("kurumsal",false));
await choose("KDV hariç","KDV dahil",name("kurumsal",true));
await choose("Teklif","Proforma",name("kurumsal",true,"Proforma"));
await choose("Kurumsal","Teknik",name("teknik",true,"Proforma"),false);
await choose("KDV dahil","KDV hariç",name("teknik",false,"Proforma"));
const expected=name("teknik",false,"Proforma");
const url=await page.locator('iframe[title="'+expected+'"]').getAttribute("src");
const hash=async u=>page.evaluate(async u=>Array.from(new Uint8Array(await crypto.subtle.digest("SHA-256",await window.__testBlobs.get(u).arrayBuffer()))).map(b=>b.toString(16).padStart(2,"0")).join(""),u);
const previewHash=await hash(url);
const downloadEvent=page.waitForEvent("download",{timeout:5000});
await page.getByRole("button",{name:"İndir",exact:true}).click();
const download=await downloadEvent;
if(download.suggestedFilename()!==expected)throw Error("Incorrect filename");
const output="qa-output.pdf";await download.saveAs(output);
if(crypto.createHash("sha256").update(fs.readFileSync(output)).digest("hex")!==previewHash)throw Error("Download differs from preview");
await page.getByRole("button",{name:"Yazdır",exact:true}).click();
await page.locator("iframe#__net_nfet_printing__").waitFor({state:"attached",timeout:10000});
const printHash=await hash(await page.locator("iframe#__net_nfet_printing__").getAttribute("src"));
if(printHash!==previewHash)throw Error("Print differs from preview");
if(calls.filter(x=>x==="/quotes/101/print-author").length!==1)throw Error("Author fetched repeatedly");
assert.equal(await selection(),'0,1');
assert.equal(downloads,1);
for(const style of ['kurumsal','sade','teknik']){
 for(const showVat of [true,false]){
  const bytes=await page.evaluate(async({style,showVat})=>{
   const data=window.__lastData;
   const items=Array.from({length:120},(_,i)=>({...data.quote.items[0],description:'Malzeme '+(i+1)+' satır\nTeknik özellik'}));
   const productImages=Object.fromEntries(items.map((_,i)=>[i,data.productImages['0']]));
   return Array.from(await window.teklifRenderQuotePdf({...data,quote:{...data.quote,items},style,showVat,productImages}));
  },{style,showVat});
  fs.writeFileSync(style+'-'+showVat+'.pdf',Buffer.from(bytes));
 }
}
console.log("PASS repeated real mouse selections + same preview/download/print bytes",previewHash,await page.evaluate(()=>window.__testRenders.slice(0,-6)));
}catch(e){console.log("state",await snap(),errs,calls);throw e}
finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1});
