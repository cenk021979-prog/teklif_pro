// Run in an offline Edge context using a local copy of the Flutter web shell.
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const { chromium } = require(process.env.PW_MODULE || "playwright");
const [shell, main, report] = process.argv.slice(2);
const base = "https://teklif.gudeteknoloji.com";
const actor = {id:8,email:"qa@example.invalid",full_name:"QA Yetkili",username:"qa",roles:["admin"],homes:["sales"],start_screen:"sales",company_name:"QA",can_manage_companies:true};
const firms = [{id:1,full_name:"Alfa Deneme",contact_name:"Sentetik Yetkili"},{id:2,full_name:"Beta Deneme",phone:"05550000002"}];
const products = [{id:10,name:"Sentetik Kamera",sku:"QA-10",model_code:"QA-10",unit:"Adet",price_currency:"USD",list_price:50,service_price_usd:50,site_price_usd:50,vat_rate:20,is_active:true,created_at:"2026-12-08"}];
const mime = {".js":"application/javascript",".wasm":"application/wasm",".json":"application/json",".html":"text/html",".ttf":"font/ttf",".otf":"font/otf",".png":"image/png"};
async function run() {
 const browser = await chromium.launch({executablePath:process.env.EDGE_PATH,headless:true,args:["--no-first-run","--disable-background-networking","--enable-unsafe-swiftshader","--host-resolver-rules=MAP * ~NOTFOUND"]});
 try {
 const evidence = [];
 for (const width of [1440,390,320]) {
  const context = await browser.newContext({viewport:{width,height:920},locale:"tr-TR",serviceWorkers:"block",offline:true});
  const errors=[], writes=[], routes=[];
  await context.addInitScript(()=>sessionStorage.setItem("gude_session_token","fake-session"));
  await context.route("**/*",async route=>{
   const request=route.request(), url=new URL(request.url()), p=decodeURIComponent(url.pathname);
   if (request.method()!=="GET" && request.method()!=="HEAD") {writes.push(request.method());return route.abort();}
   if (p.startsWith("/api/")) {
    const endpoint=p.replace(/^\/api\/v1/,"").replace(/\/$/,"");routes.push(endpoint);
    let data=[];
    if(endpoint==="/auth/me")data=actor;
    else if(endpoint==="/customers")data=firms;
    else if(endpoint.startsWith("/pricing/customers/"))data={}; else if(endpoint==="/products")data=products;
    else if(endpoint.includes("company-profile"))data={display_name:"QA",instance_id:null,scope:"company",revision:0,logo_url:null};
    else if(endpoint.includes("exchange-rate"))data={rate:40,rate_date:"2026-12-08",source:"QA"};
    return route.fulfill({json:data});
   }
   let name=p.slice(1)||"index.html";
   if(url.hostname==="www.gstatic.com"&&p.includes("canvaskit/")) name="canvaskit/"+(p.includes("/chromium/")?"chromium/":"")+path.basename(p);
   else if(url.origin!==base)return route.abort();
   const file=name==="main.dart.js"?main:path.join(shell,name);
   if(!fs.existsSync(file)||!fs.statSync(file).isFile())return route.abort();
   return route.fulfill({path:file,contentType:mime[path.extname(file)]||"application/octet-stream",headers:{"Access-Control-Allow-Origin":"*"}});
  });
  const page=await context.newPage(); page.setDefaultTimeout(8000);
  page.on("pageerror",e=>errors.push(e.message));
  page.on("console",m=>{if(/RenderFlex overflowed|EXCEPTION CAUGHT/.test(m.text()))errors.push(m.text())});
  const snapshot=()=>page.locator("body").ariaSnapshot();
  try {
   await page.goto(base+"/#/quotes/new",{waitUntil:"domcontentloaded"});
   const ph=page.locator("flt-semantics-placeholder"); await ph.waitFor({state:"attached"});await ph.evaluate(e=>e.click());
   await page.getByRole("button",{name:/^Yeni Teklif Firma seç/}).click(); await page.getByRole("button",{name:"Firma seç",exact:true}).waitFor();
   await page.getByRole("textbox",{name:/Firma/}).first().waitFor();
   await page.getByRole("button",{name:"Firma seç",exact:true}).click();
   await page.getByRole("button",{name:/Alfa Deneme/}).first().waitFor();
   await page.getByRole("button",{name:/Beta Deneme/}).click();
   const change=page.getByRole("button",{name:"Değiştir",exact:true}); await change.waitFor();
   await change.click(); await page.getByRole("button",{name:/Alfa Deneme/}).first().waitFor();
   await page.getByRole("textbox",{name:/Seçili firma/}).fill("05550000002"); await page.getByRole("button",{name:/Beta Deneme/}).click();
   await change.waitFor();
   await page.getByRole("button",{name:"Yeni Firma",exact:true}).click();
   await page.getByRole("button",{name:"Vazgeç",exact:true}).click();
   // The Flutter widget suite separately runs product autocomplete with real
   // KeyEvents. Exercise editable manual lines in the compiled web release.
   const input=(label)=>page.getByRole("textbox",{name:label}).first();
   async function enter(label,value) {
    const control=input(label);
    for (let attempt=0;attempt<10;attempt++) {
     const box=await control.count()?await control.boundingBox():null;
     if (box && box.y>75 && box.y+box.height<800) break;
     await page.mouse.move(width/2,550);
     await page.mouse.wheel(0,box && box.y<75?-260:260);
     await page.waitForTimeout(110);
    }
    await control.click();
    await control.fill(value);
    await page.keyboard.press("Tab");
   }
   await enter(/Ürün \/ Hizmet Adı/,"Sentetik hizmet");
   await enter(/^Birim/,"Saat");
   await enter(/Liste Fiyatı/,"50");
   await enter(/Miktar/,"1,50");
   await page.waitForTimeout(200);
   assert.match(await snapshot(),/Tutar: 75,00 USD/);
   await page.getByRole("button",{name:/Kalem Ekle/}).first().click();
   const del=page.getByRole("button",{name:"Kalemi sil",exact:true}).last();
   const box=await del.boundingBox(); assert(box&&box.x>=0&&box.x+box.width<=width+1);
   await del.click();await page.getByText("Teklif Kalemini Sil",{exact:true}).waitFor();
   const cancel=page.getByRole("button",{name:/Vazgeç|İptal/}).last();await cancel.click();
   assert.deepEqual(errors,[]);assert.deepEqual(writes,[]);
   console.log("verified",width);evidence.push({width,firm:true,manualLineAndQty:true,decimal:"75,00 USD",cancelDelete:true});
  } catch (e) { console.error("width",width,await snapshot(),errors,routes,writes);throw e; }
  finally {await context.close();}
 }
 if(report)fs.writeFileSync(report,JSON.stringify(evidence,null,2));console.log(evidence);
 } finally {await browser.close();}
}
run().catch(error=>{console.error(error.message);process.exitCode=1});
