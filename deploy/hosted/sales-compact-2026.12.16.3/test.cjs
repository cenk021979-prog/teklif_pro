// Reuse the release's offline Flutter/CanvasKit fixture. All traffic is intercepted.
const fs=require("node:fs"),path=require("node:path");
const source=path.join(process.env.HOSTED_ROOT||path.dirname(__dirname),"quote-intro-2026.12.16.1/test.cjs");
let code=fs.readFileSync(source,"utf8").split("await page.addScriptTag")[0]
.replace("height:900","height:1440")
.replace("quote-print-data-v10","quote-print-data-v11")
.replace('const actor=',`
Object.assign(first,{unit:'Adet',price_currency:'USD',source_list_price:100,source_unit_price:100,unit_price_usd:100,unit_price:4000});
testQuote.items=[first,{...first,product_code:'LAB',description:'İşçilik',show_image:false},{...first,product_code:'QA-1'}];
testQuote.exchange_rate=40;
products.splice(1);
products.push({id:2,sku:'LAB',name:process.env.SALES_ONLY?"Hizmet paketi":"İşçilik"});
for(const p of products)Object.assign(p,{name:p.name||"Deneme ürünü",product_type:"inventory",track_inventory:true,unit:"Adet",price_currency:"USD",list_price:100,created_at:testQuote.created_at});
let saved;
if(process.env.SALES_ONLY) testQuote.items[1].description='Yazılım / yıllık lisans';
const actor=`)
.replace('roles:["admin"]','roles:process.env.SALES_ONLY?["sales"]:["admin"]')
.replace("let data=[];",`let data=[];
 if(short==="/quotes/101" && req.method()==="PUT")saved=req.postDataJSON();
 if(short.includes('exchange-rate'))data={rate:40,rate_date:'2026-12-15',source:'QA'};
 if(short.startsWith("/customers"))data=[{id:17,company_name:"Test",created_at:testQuote.created_at}];
 if(short.startsWith('/pricing/customers/'))data={kind:'retail'};
 if(short.startsWith('/pricing/sale/'))data={min_usd:95,max_usd:150,preserve_native_list:true};`);
code+=`
page.setDefaultTimeout(5000);
const button=name=>page.getByRole('button',{name,exact:true});
const pause=()=>page.waitForTimeout(430);
await page.getByRole('button',{name:/Yerel deneme/}).first().click();
await button('Düzenle').first().click();
await button('Görsel gizli').waitFor();
await pause();

await page.screenshot({path:'form.png'});
for(const width of [320,390,840,1280]){
 await page.setViewportSize({width,height:1440});await pause();
 assert.ok(await button("Detay").count());
 if(width===320)await page.screenshot({path:'mobile.png'});
}
const qty=page.getByRole('textbox',{name:"Miktar"}).first();
await qty.click();await pause();await page.keyboard.press('Enter');await pause();
assert.match(await page.evaluate(()=>document.activeElement.getAttribute('aria-label')),/Liste Fiyatı/);
await qty.click();await pause();await page.keyboard.press('Tab');await pause();
assert.match(await page.evaluate(()=>document.activeElement.getAttribute('aria-label')),/Liste Fiyatı/);

assert.equal(calls.filter(c=>c==='/pricing/sale/1').length,1);
assert.equal(await button("Detay").count(),3);
const apply=async()=>{
await button('Diğer işlemler Diğer').click();
await page.getByRole("menuitem",{name:"Toplu İskonto"}).click(); await pause();
await page.keyboard.press('Control+a');
await page.keyboard.type("10");
await button("Uygula").click();
await pause();
assert.match(await snap(),/2 ürün güncellendi · 1 kalem değişmedi/);
assert.equal((await snap()).split("Alt sınırın altında").length-1,2);
assert.match(await snap(),/336,00 USD/);
assert.match(await snap(),process.env.SALES_ONLY?/Satış fiyatını kontrol edin/:/Yönetici uyarıyla kaydedebilir/);
};
await apply();
await button("Geri al").click();await pause();
assert.doesNotMatch(await snap(),/Alt sınırın altında/);
assert.match(await snap(),/360,00 USD/);
await button("Detay").first().click();await pause();
assert.match(await snap(),/Satır iskontosu/);
await page.getByRole('button',{name:/Kalemi sil/}).first().click();
await button('Sil').click();await pause();
assert.equal(await button('Görsel açık').count(),1);
await button("Geri al").click();await pause();
assert.equal(await button('Görsel açık').count(),2);
await button('Kapat').first().click();await pause();
await apply();
await page.screenshot({path:'bulk.png'});
if(process.env.SALES_ONLY){
 assert.deepEqual(errs,[]);console.log("PASS seller warning before save");return;
}
await button('Teklifi Güncelle').click();
for(let i=0;i<30&&!saved;++i)await page.waitForTimeout(100);
assert.deepEqual(saved?.items.map(i=>i.discount_rate),[10,0,10]);
assert.deepEqual(saved.items.map(i=>i.show_image),[true,false,true]);
console.log("PASS price warnings, bulk, service protection, undo, deletion, PUT");
assert.deepEqual(errs,[]);
}catch(e){console.log('state',(await snap()).slice(-1350),errs,calls.slice(-10));throw e}
finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1});
`;
const file=path.join(process.cwd(),'sales-check.cjs');
fs.writeFileSync(file,code,{flag:"wx"});require(file);