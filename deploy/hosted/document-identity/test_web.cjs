// Local Flutter binding test. Only synthetic customers and intercepted routes.
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict')
const {chromium}=require(process.env.PW_MODULE||'playwright')
const [shell,bundle]=process.argv.slice(2)
const origin='https://teklif.gudeteknoloji.com'
const date="2026-12-28T10:00:00"
async function exercise(browser,width,role){
 const ctx=await browser.newContext({offline:true,serviceWorkers:"block",viewport:{width,height:760}})
 await ctx.addInitScript(()=>sessionStorage.setItem("gude_session_token","fixture"))
 const events=[],errors=[]
 const isReceipt=role==='receipt'
 const fields={document_kind:role,supplier_name:"Örnek Lokanta",supplier_tax_id:"22222222222",supplier_tax_office:"MERKEZ",supplier_person:"Deneme Yetkilisi",buyer_name:isReceipt?null:"Alıcı",buyer_tax_office:isReceipt?null:"LİMAN",buyer_tax_id:isReceipt?null:"1111111111",invoice_number:"0001",invoice_date:"2026-12-28",invoice_time:"13:20:00",currency:"TRY",subtotal:"100.00",vat_total:"10.00",grand_total:"110.00",expense_category:"yemek",expense_description:"Servis · Örnek",lines:[{quantity:"1",unit_price:"100.00",description:"Yemek",vat_rate:"10",line_total:"100.00",unit:"Adet",vat_amount:"10.00"}]}
 const draft={id:2,original_name:"Belge",content_type:"image/jpeg",size_bytes:1024,source_kind:"image",status:"draft",extracted_text:"Örnek",fields,extracted_fields:fields,flags:{supplier_tax_id:{level:"uncertain",reason:"Kontrol edin"}},created_at:date}
 await ctx.route('**/*',async route=>{
  const req=route.request(),url=new URL(req.url()),name=decodeURIComponent(url.pathname)
  if(url.origin===origin&&name.startsWith('/api/')){
   const p=name.replace(/^\/api\/v1/,'').replace(/\/$/,'')
   let data=[]
   if(p==='/auth/me')data={id:1,username:'qa',email:'qa@example.invalid',full_name:'QA',roles:['accounting'],homes:['accounting'],start_screen:'accounting',company_name:'QA'}
   if(p.includes('company-profile'))data={display_name:'QA',revision:0,scope:'company'}
   if(p==='/documents/drafts/2')data=draft
   if(p.endsWith('cost-preview'))data={direction:'purchase',rows:[]}
   if(p.endsWith('content'))return route.fulfill({status:404})
   if(req.method()!=='GET'){
    events.push(req.postDataJSON())
    if(req.method()!=='PATCH')errors.push(p)
   }
   return route.fulfill({json:data})
  }
  let rel=name.slice(1)||'index.html'
  if(url.hostname==='www.gstatic.com'&&name.includes('canvaskit/'))rel='canvaskit/'+(name.includes('/chromium/')?'chromium/':'')+path.basename(name)
  else if(url.origin!==origin)return route.abort()
  const f=rel==='main.dart.js'?bundle:path.resolve(shell,rel)
  if(f!==bundle&&!f.startsWith(path.resolve(shell)+path.sep)||!fs.existsSync(f))return route.abort()
  const mime={'.js':'application/javascript','.wasm':'application/wasm','.json':'application/json','.html':'text/html','.ttf':'font/ttf','.otf':'font/otf'}
  return route.fulfill({path:f,contentType:mime[path.extname(f)]||'application/octet-stream',headers:{'Access-Control-Allow-Origin':'*'}})
 })


 const page=await ctx.newPage()
 const snap=()=>page.locator('body').ariaSnapshot()
 page.setDefaultTimeout(6500)
 page.on('pageerror',e=>errors.push(e.message))
 page.on('console',m=>{if(/overflowed|EXCEPTION CAUGHT/.test(m.text()))errors.push(m.text())})
 try{
  await page.goto(origin+'/#/documents/2',{waitUntil:'domcontentloaded'})
  await page.locator('flt-semantics-placeholder').evaluate(e=>e.click(),null,{timeout:17000})
  await page.waitForTimeout(1450)
  if(!page.url().endsWith('/documents/2'))await page.goto(origin+'/#/documents/2')
  await page.waitForTimeout(1050)
  let text=await snap()
  await page.screenshot({path:'draft'+width+'.png'})
  assert.match(text,/Belge bilgileri/)
  await page.mouse.move(width*0.6,512)
  for(let j=0;j<9;j++){await page.mouse.wheel(0,520);await page.waitForTimeout(180)}

  await page.screenshot({path:'bottom'+width+'.png'})
  await page.getByRole('button',{name:'Taslağı Kaydet'}).click()
  await page.waitForTimeout(900)
  assert.equal(events.length,1)
  const saved=events[0].fields
  for (const k of ['supplier_person','supplier_tax_office','supplier_tax_id','buyer_tax_id','buyer_tax_office'])assert.equal(saved[k]??null,fields[k],k)
  assert.doesNotMatch(text,/Exception|overflowed/)
  assert.deepEqual(errors,[])
  console.log('PASS',width,role)
 }catch(e){console.log((await snap()).slice(0,1100),errors,events.length);throw e}
 finally{await ctx.close()}
}
;(async()=>{
 const browser=await chromium.launch({executablePath:process.env.EDGE_PATH,headless:true,args:['--no-first-run','--disable-background-networking','--enable-unsafe-swiftshader','--host-resolver-rules=MAP * ~NOTFOUND']})
 try{for(const [w,r] of [[320,'receipt'],[390,'invoice'],[1280,'receipt'],[1280,'invoice']])await exercise(browser,w,r)}finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1})
