const fs=require('node:fs'),path=require('node:path');
const fixture=path.join(__dirname,'../quote-intro-2026.12.16.1/test.cjs');
let code=fs.readFileSync(fixture,'utf8').split('await page.addScriptTag')[0]
.replace('quote-print-data-v10','quote-print-data-v11')
.replace('const asset=',`
testQuote.items=[first,{...first,show_image:false}];
testQuote.exchange_rate=40;
testQuote.customer_company_name="Test";
let saved;
const asset=`)
.replace('let data=[];',`let data=[];
 if(short==="/quotes/101" && req.method()==="PUT")saved=req.postDataJSON();
 if(short.includes('exchange-rate'))data={rate:40,rate_date:'2026-12-15',source:'QA'};
 if(short.startsWith("/customers"))data=[{id:17,company_name:"Test",created_at:testQuote.created_at}];`);
code+=`
page.setDefaultTimeout(9000);
await page.getByRole('button',{name:/Yerel deneme/}).first().click();
const button=name=>page.getByRole('button',{name,exact:true});
await button("Düzenle").first().click();
await button('Görsel gizli').first().waitFor();
assert.equal(await button('Görsel açık').count(),1);
await button('Görsel açık').click();
await page.waitForFunction(()=>document.body.innerText.includes('Görsel gizli')||document.querySelector('[aria-label="Görsel gizli"]'));
await page.waitForTimeout(300);
assert.equal(await button('Görsel gizli').count(),2);
await button('Teklifi Güncelle').first().click();
for(let i=0;i<25&&!saved;++i)await page.waitForTimeout(100);
assert.deepEqual(saved?.items.map(i=>i.show_image),[false,false]);
assert.deepEqual(errs,[]);
console.log('PASS hosted form read, toggle, PUT');
}catch(e){console.log('state',(await snap()).slice(-1550),errs,calls.slice(-10));throw e}
finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1});
`;
const runner=path.join(process.cwd(),'run-form.cjs');
fs.writeFileSync(runner,code,{flag:'wx'});require(runner);