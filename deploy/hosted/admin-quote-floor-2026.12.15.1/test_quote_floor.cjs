const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const {chromium} = require(process.env.PW_MODULE || "playwright");
const [shell, bundle, evidence] = process.argv.slice(2);
const base = "https://teklif.gudeteknoloji.com"; // All requests are fulfilled offline.
const warnings = [
  "1. kalemde iskonto sonrası KDV hariç birim fiyat 20,00 USD. Alt sınır 32,40 USD.",
  "5. kalemde iskonto sonrası KDV hariç birim fiyat belirlenen alt sınırın altında kaldı. Müşteriye özel fiyat kaydedildi."
];
const denial = "1. kalemde iskonto sonrası KDV hariç birim fiyat en az 32.40 USD olmalı.";
const firm = {id:1,full_name:"Deneme Firma",contact_name:"Yetkili"};
const product = {id:10,name:"Sentetik Kamera",sku:"QA-10",model_code:"QA-10",unit:"Adet",price_currency:"USD",list_price:50,service_price_usd:50,site_price_usd:50,track_inventory:true,vat_rate:20,is_active:true,created_at:"2026-12-08"};
const mime={".js":"application/javascript",".wasm":"application/wasm",".json":"application/json",".html":"text/html",".ttf":"font/ttf",".otf":"font/otf",".png":"image/png"};
async function scenario(browser,width,role,lookupConflict=false) {
  const context=await browser.newContext({viewport:{width:1440,height:920},locale:"tr-TR",serviceWorkers:"block",offline:true});
  const actor={id:8,email:"qa@example.invalid",full_name:"Sentetik Kullanıcı",username:"qa",roles:[role],homes:["sales"],start_screen:"sales",company_name:"QA",can_manage_companies:role==="admin"};
  const requests=[],writes=[],errors=[];
  let saved=null, revGets=0;
  await context.addInitScript(()=>sessionStorage.setItem("gude_session_token","synthetic-session"));
  await context.route("**/*",async route=>{
    const req=route.request(), url=new URL(req.url()), p=decodeURIComponent(url.pathname);
    const endpoint=p.replace(/^\/api\/v1/,"").replace(/\/$/,"");
    if(p.startsWith("/api/")) {
      const method=req.method(); requests.push(method+" "+endpoint);
      if(method!=="GET"){
        if(!["POST /quotes","PUT /quotes/71","PUT /quotes/72"].includes(method+" "+endpoint))return route.fulfill({status:405});
        const body=req.postDataJSON(); writes.push({method,body});
        if(role==="sales")return route.fulfill({status:422,json:{detail:denial}});
        const id=method==="POST"?71:72;
        saved={...body,id,status:"draft",quote_code:"QA-71",revision_number:id-71,root_quote_id:71,created_at:"2026-12-15T12:00:00",items:body.items.map((item,i)=>({...item,id:i+1,unit_price:item.source_unit_price,unit_price_usd:item.source_unit_price,total_price_usd:item.source_unit_price}))};
        return route.fulfill({status:method==="POST"?201:200,json:{...saved,pricing_warnings:body.items[0].source_unit_price<32.4?warnings:[]}});
      }
      let data=[];
      if(endpoint==="/auth/me")data=actor;
      else if(endpoint==="/customers")data=[firm];
      else if(endpoint==="/products")data=[product];
      else if(endpoint==="/pricing/sale/10"){
        if(lookupConflict)return route.fulfill({status:422,json:{detail:"Katalog fiyatı belirlenen alt sınırla çelişiyor."}});
        data={min_usd:32.4,max_usd:85,default_usd:50,preserve_native_list:true};
      }
      else if(endpoint==="/pricing/customers/1")data={kind:"retail"};
      else if(endpoint==="/quotes")data=saved?[saved]:[];
      else if(/^\/quotes\/(71|72)\/revisions$/.test(endpoint)){revGets++;data=saved?[saved]:[]}
      else if(endpoint.includes("company-profile"))data={display_name:"QA",instance_id:null,scope:"company",revision:0,logo_url:null};
      else if(endpoint.includes("exchange-rate"))data={rate:40,rate_date:"2026-12-15",source:"QA"};
      return route.fulfill({json:data});
    }
    let name=p.slice(1)||"index.html";
    if(url.hostname==="www.gstatic.com"&&p.includes("canvaskit/"))name="canvaskit/"+(p.includes("/chromium/")?"chromium/":"")+path.basename(p);
    else if(url.origin!==base)return route.abort();
    const file=name==="main.dart.js"?bundle:path.join(shell,name);
    if(!fs.existsSync(file)||!fs.statSync(file).isFile())return route.abort();
    return route.fulfill({path:file,contentType:mime[path.extname(file)]||"application/octet-stream",headers:{"Access-Control-Allow-Origin":"*"}});
  });
  let page=await context.newPage();page.setDefaultTimeout(6000);
  page.on("pageerror",e=>errors.push(e.message));
  page.on("console",m=>{if(/RenderFlex overflowed|EXCEPTION CAUGHT/.test(m.text()))errors.push(m.text())});
  const box=name=>page.getByRole("textbox",{name}).first();
  const button=name=>page.getByRole("button",{name}).first();
  async function reach(el) {
    for(let i=0;i<15;i++){
      const b=await el.count()?await el.boundingBox():null;
      if(b && b.y>55 && b.y+b.height<850)return;
      await page.mouse.move(width/2,550);await page.mouse.wheel(0,b&&b.y<55?-260:260);await page.waitForTimeout(110);
    }
  }
  async function fill(el,value){await reach(el);await el.click();await page.keyboard.press("Control+a");await page.keyboard.press("Backspace");await page.keyboard.insertText(value);await page.keyboard.press("Tab")}
  async function seenText(value){await page.waitForFunction(v=>document.body.innerText.includes(v)||Array.from(document.querySelectorAll("[aria-label]")).some(e=>e.getAttribute("aria-label").includes(v)),value)}
  try{
    await page.goto(base,{waitUntil:"domcontentloaded"});const ph=page.locator("flt-semantics-placeholder");await ph.waitFor({state:"attached"});await ph.evaluate(e=>e.click());
    const center=async el=>{const r=await el.boundingBox();return [r.x+r.width/2,r.y+r.height/2]};
    const home=button(/^Yeni Teklif Firma seç/);await home.waitFor();const homePoint=await center(home);await home.click();
    const firmPoint=await center(box(/^Firma/));
    await button(/^Firma seç$/).click();await button(/Deneme Firma/).click();
    await button(/^Değiştir$/).waitFor();
    if(role==="admin"){
    const addPoint=await center(button(/Kalem Ekle/));
    const reference=page;page=await context.newPage();page.setDefaultTimeout(6000);page.on("pageerror",e=>errors.push(e.message));
    page.on("console",m=>{if(/RenderFlex overflowed|EXCEPTION CAUGHT/.test(m.text()))errors.push(m.text())});
    await page.goto(base,{waitUntil:"domcontentloaded"});await page.waitForTimeout(1600);
    await page.mouse.click(...homePoint);await page.waitForTimeout(700);
    await page.mouse.click(firmPoint[0],firmPoint[1]-20);await page.waitForTimeout(300);
    await page.keyboard.press("ArrowDown");await page.keyboard.press("Enter");await page.waitForTimeout(400);
    await page.mouse.click(...addPoint);await page.waitForTimeout(500);
    await page.keyboard.insertText("QA-10");await page.waitForTimeout(350);await page.keyboard.press("Enter");await page.waitForTimeout(350);
    await page.locator("flt-semantics-placeholder").evaluate(e=>e.click());await page.waitForTimeout(250);
    await reference.close();
    await seenText("Ürün bağlantısını kaldır");
    const del=button(/^Kalemi sil$/);await reach(del);await del.click();await button(/^Sil$/).click();
    }
    await page.setViewportSize({width,height:920});
    const title=box(/Teklif Başlığı/);await reach(title);await title.click();await title.fill("Alt sınır denemesi");await page.keyboard.press("Tab");
    if(role==="sales"){
      const description=box(/Ürün \/ Hizmet Adı/);await reach(description);await description.click();await description.fill("Satış fiyat doğrulaması");await page.keyboard.press("Tab");
    }
    await fill(box(/Liste Fiyatı/),"20");
    await button(/^Teklifi Kaydet$/).click();
    if(role==="sales"){
      await seenText(denial);assert.equal(writes.length,1);assert.equal(writes[0].body.items[0].source_unit_price,20);assert.match(page.url(),/quotes\/new/);
    }else{
      async function checkSaved(){
        await seenText("Teklif kaydedildi · Fiyat uyarısı");await seenText(warnings[0]);await seenText(warnings[1]);
        assert.ok(page.url().endsWith("/quotes/"+saved.id));
        await page.waitForTimeout(300);assert.ok(revGets>0);
        await seenText(warnings[1]);
      }
      await checkSaved();
      await button(/^Düzenle$/).click();
      await fill(box(/Liste Fiyatı/),"21");await button(/Kaydet|Güncelle/).last().click();
      await checkSaved();
      await button(/^Düzenle$/).click();await fill(box(/Liste Fiyatı/),"50");await button(/Kaydet|Güncelle/).last().click();
      await page.waitForURL(/quotes\/72$/);await page.waitForTimeout(300);
      assert.doesNotMatch(await page.locator("body").ariaSnapshot(),/Teklif kaydedildi · Fiyat uyarısı/);
      assert.deepEqual(writes.map(w=>w.method),["POST","PUT","PUT"]);assert.deepEqual(writes.map(w=>w.body.items[0].source_unit_price),[20,21,50]);
    }
    if(role==="admin")assert.ok(requests.includes("GET /pricing/sale/10"));assert.deepEqual(errors,[]);
    return {width,role,lookupConflict,requests:writes.map(w=>({method:w.method,price:w.body.items[0].source_unit_price,sku:w.body.items[0].product_code})),floor:32.4,max:85,revisionReads:revGets,errors};
  }catch(error){
    console.error(width,role,await page.locator("body").ariaSnapshot(),requests,writes.map(w=>w.method),errors);throw error;
  }finally{await context.close()}
}
(async()=>{
  const browser=await chromium.launch({executablePath:process.env.EDGE_PATH,headless:true,args:["--no-first-run","--disable-background-networking","--enable-unsafe-swiftshader","--host-resolver-rules=MAP * ~NOTFOUND"]});
  try {
    const entries=[];
    for(const [width,role,lookupConflict] of [[320,"sales"],[320,"admin",true],[390,"admin"],[1440,"admin"]]){const result=await scenario(browser,width,role,lookupConflict);entries.push(result);console.log(result)}
    if(evidence)fs.writeFileSync(evidence,JSON.stringify(entries,null,2));
  }finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1});
