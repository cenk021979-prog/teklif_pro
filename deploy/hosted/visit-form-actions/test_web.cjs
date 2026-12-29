// Local Flutter binding test. Only synthetic customers and intercepted routes.
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict')
const {chromium}=require(process.env.PW_MODULE||'playwright')
const [shell,bundle]=process.argv.slice(2)
const origin='https://teklif.gudeteknoloji.com'
const date="2026-12-28T10:00:00"
async function exercise(browser,width,role){
 const ctx=await browser.newContext({offline:true,serviceWorkers:"block",viewport:{width,height:760}})
 await ctx.addInitScript(()=>sessionStorage.setItem("gude_session_token","fixture"))
 const events=[],errors=[],plans=[]
 const rows=[7,3,1].map(id=>({id,customer_id:1,title:"Test "+id,description:"Kontrol "+id,priority:"normal",created_at:date,
    scheduled_date:id===3?date:null,status:id===1?"completed":"new",plan_contact:{name:"Servis Test",phone:""}}))
 await ctx.route('**/*',async route=>{
  const req=route.request(),url=new URL(req.url()),name=decodeURIComponent(url.pathname)
  if(url.origin===origin&&name.startsWith('/api/')){
   const p=name.replace(/^\/api\/v1/,'').replace(/\/$/,'')
   let data=[]
   if(p==='/auth/me')data={id:1,username:'qa',email:'qa@example.invalid',full_name:'QA',roles:[role],homes:[role],start_screen:role,company_name:'QA'}
   if(p.includes('company-profile'))data={display_name:'QA',revision:0,scope:'company'}
   if(p==='/customers')data=[{id:1,company_name:"Servis Test",created_at:date}]
   if(p==='/service-requests')data=rows
   if(p==='/service-requests/7')data=rows.find(r=>r.id===7)
   if(p.includes('exchange-rate'))data={rate:40,rate_date:date.slice(0,10),source:"QA"}
   if(p==='/service-requests/planned'&&req.method()==='POST'){plans.push(req.postDataJSON());return route.fulfill({json:rows[0]})}
   if(req.method()!=='GET'){
    const item=req.postDataJSON()
    events.push(item)
    if(req.method()!=='POST'||req.headers().authorization!=='Bearer fixture'||p!=='/staff-documents'||item.department!==role)errors.push(p)
    if(events.length===1)return route.fulfill({status:409,json:{detail:"Belge daha önce gönderilmiş olabilir."}})
    return route.fulfill({status:201,json:{received:true}})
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
  await page.goto(origin+(role==="service"?"/#/servis":"/#/satis"),{waitUntil:'domcontentloaded'})
  await page.locator("flt-semantics-placeholder").evaluate(e=>e.click(),null,{timeout:16000})
  const btn=name=>page.getByRole('button',{name}).first()
  const put=async(name,value)=>{
   const f=page.getByRole('textbox',{name}).first()
   await f.click()
   await page.waitForTimeout(240)
   await page.keyboard.insertText(value)
   await page.waitForTimeout(270)
  }
  const note="Deneme teknisyen notu"
  const checkNote=async()=>{
   const box=page.getByRole('textbox').nth(1)
   await box.click()
   await page.waitForTimeout(300)
   assert.match(await snap(),new RegExp(note))
   await page.keyboard.press('Tab')
   await page.waitForTimeout(200)
  }
  if(role==="service"){
   await btn(/Yeni Servis Formu/).waitFor()
   assert.doesNotMatch(await snap(),/Fiş \/ Fatura Yükle|Fiyat Karşılaştırma|Planlı Servis Ekle/)
   await btn(/Yeni Servis Formu/).click()
   await btn(/Fiyat Karşılaştırma/).waitFor()
   await page.waitForTimeout(600)
   await page.screenshot({path:'form'+width+'.png'})
   await put(/Yapılan işlem/,note)
   await page.keyboard.press("Tab")
   await page.waitForTimeout(250)
   await checkNote()
  }
  await page.getByRole("button",{name:/Fiş \/ Fatura Yükle/}).first().click()
  const by=id=>page.locator('#tp-'+id)
  await by('pick').waitFor()
  assert.equal(await by('shot').getAttribute('capture'),'environment')
  assert.ok(await by("uploader").evaluate(d=>d.scrollWidth<=d.clientWidth))
  const file={name:'deneme.pdf',mimeType:'application/pdf',buffer:Buffer.from('%PDF-sample')}
  await by('file').setInputFiles({...file,buffer:Buffer.alloc(0)})
  assert.ok(await page.getByRole('alert').innerText())
  await by('file').setInputFiles(file)
  await by('note').fill("Depo işi")
  await by("send").click()
  await page.getByText(/daha önce/).waitFor()
  await by("send").click()
  await page.getByText(/muhasebeye ulaştı/).waitFor()
  assert.equal(events.length,2)
  assert.deepEqual(events[0],events[1])
  assert.equal(events[0].note,'Depo işi')
  assert.equal(events[0].data_base64,file.buffer.toString('base64'))
  await by('send').click()
  await by('shot').setInputFiles({name:"foto.jpg",mimeType:"image/jpeg",buffer:Buffer.from("image")})
  assert.equal(await by('note').inputValue(),'')
  await by("send").click()
  await page.getByText(/muhasebeye ulaştı/).waitFor()
  assert.notEqual(events[0].client_uid,events[2].client_uid)
  await by('close').click()
  if(role==='service'){
   await btn(/Fiyat Karşılaştırma/).click()
   await page.locator('#tp-price-compare').waitFor()

   await page.keyboard.press("Escape")
   await page.waitForTimeout(650)
   await btn(/Planlı Servis Ekle/).click()
   await page.waitForTimeout(750)
   await btn(/^Geri$/).click()
   await page.waitForTimeout(600)
   await checkNote()
   await btn(/Planlı Servis Ekle/).click()
   await page.waitForTimeout(600)
   await put(/Kişi \/ Firma/,"Servis Test")
   await put(/Yapılacak İş/,"Kontrol")
   await page.keyboard.press("Tab")
   await page.waitForTimeout(350)
   await btn(/Kaydet ve Kapat/).click()
   await page.waitForTimeout(850)
   assert.equal(plans.length,1)
   await checkNote()
  }
  assert.deepEqual(errors,[])
  console.log('PASS',width,role)
 }catch(e){console.log((await snap()).slice(0,1100),errors,events.length);throw e}
 finally{await ctx.close()}
}
;(async()=>{
 const browser=await chromium.launch({executablePath:process.env.EDGE_PATH,headless:true,args:['--no-first-run','--disable-background-networking','--enable-unsafe-swiftshader','--host-resolver-rules=MAP * ~NOTFOUND']})
 try{for(const [w,r] of [[1280,'service'],[320,'service'],[390,'service'],[390,'sales'],[1280,'sales']])await exercise(browser,w,r)}finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1})
