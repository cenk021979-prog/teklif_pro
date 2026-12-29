// Local Flutter binding test. Only synthetic customers and intercepted routes.
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict')
const {chromium}=require(process.env.PW_MODULE||'playwright')
const [shell,bundle]=process.argv.slice(2)
const origin='https://teklif.gudeteknoloji.com'
const date="2026-12-28T10:00:00"
async function exercise(browser,width,role,start=""){
 const ctx=await browser.newContext({offline:true,serviceWorkers:"block",viewport:{width,height:760}})
 await ctx.addInitScript(({start})=>{
  if(start!=="guest")sessionStorage.setItem("gude_session_token","fixture")
  Object.defineProperty(navigator.mediaDevices,'getUserMedia',{value:async constraints=>{
   window.requested=constraints
   if(start==="denied")throw new DOMException("Denied","NotAllowedError")
   const c=document.createElement('canvas')
   c.width=720;c.height=900
   const g=c.getContext('2d')
   const stream=c.captureStream(8)
   window.checkTrack=stream.getTracks()[0]
   setTimeout(()=>{g.fillStyle='#eaeaea';g.fillRect(0,0,720,900)},85)
   return stream
  }})
 },{start})
 const events=[],errors=[],plans=[]
 const rows=[7,3,1].map(id=>({id,customer_id:1,title:"Test "+id,description:"Kontrol "+id,priority:"normal",created_at:date,
    scheduled_date:id===3?date:null,status:id===1?"completed":"new",plan_contact:{name:"Servis Test",phone:""}}))
 await ctx.route('**/*',async route=>{
  const req=route.request(),url=new URL(req.url()),name=decodeURIComponent(url.pathname)
  if(url.origin===origin&&name.startsWith('/api/')){
   const p=name.replace(/^\/api\/v1/,'').replace(/\/$/,'')
   let data=[]
   if(p==='/auth/me'&&start==='guest')return route.fulfill({status:401})
   if(p==='/auth/me')data={id:1,username:'qa',email:'qa@example.invalid',full_name:'QA',roles:role==='both'?['service','sales']:[role],homes:role==='both'?['service','sales']:[role],start_screen:role==='both'?'service':role,company_name:'QA'}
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
    if(!start&&events.length===1)return route.fulfill({status:409,json:{detail:"Belge daha önce gönderilmiş olabilir."}})
    return route.fulfill({status:201,json:{received:true}})
   }
   return route.fulfill({json:data})
  }
  let rel=name.slice(1)||'index.html'
  if(url.hostname==='www.gstatic.com'&&name.includes('canvaskit/'))rel='canvaskit/'+(name.includes('/chromium/')?'chromium/':'')+path.basename(name)
  else if(url.origin!==origin)return route.abort()
  const generated=/^(fis-cek|teklif-ac|servis-ac)\.html$|^fis-kamera\.js$/.test(rel)||['saha.html','saha.json','manifest.json'].includes(rel)||/^hizli-[a-z]+-\d+\.png$/.test(rel)
  const f=rel==='main.dart.js'?bundle:generated?path.resolve('staging',rel):path.resolve(shell,rel)
  if(!generated&&f!==bundle&&!f.startsWith(path.resolve(shell)+path.sep)||!fs.existsSync(f))return route.abort()
  const mime={'.js':'application/javascript','.wasm':'application/wasm','.json':'application/json','.html':'text/html','.ttf':'font/ttf','.otf':'font/otf'}
  return route.fulfill({path:f,contentType:mime[path.extname(f)]||'application/octet-stream',headers:{'Access-Control-Allow-Origin':'*'}})
 })


 const page=await ctx.newPage()
 const snap=()=>page.locator('body').ariaSnapshot()
 page.setDefaultTimeout(6500)
 page.on('pageerror',e=>errors.push(e.message))
 page.on('console',m=>{if(/overflowed|EXCEPTION CAUGHT/.test(m.text()))errors.push(m.text())})
 try{
  await page.goto(origin+(({shot:'/fis-cek.html',denied:'/fis-cek.html',guest:'/fis-cek.html',visit:'/servis-ac.html',quote:'/teklif-ac.html'})[start]|| (start==='pin'?'/saha.html':start&&start!=="card"?"/?hizli="+start:role==="service"?"/#/servis":"/#/satis")),{waitUntil:'domcontentloaded'})
  await page.locator("flt-semantics-placeholder").evaluate(e=>e.click(),null,{timeout:16000})
  const btn=name=>page.getByRole('button',{name}).first()
  const menu=page.locator('#tp-field')
  await page.waitForTimeout(950)
  if(["shot","denied","guest","visit","quote"].includes(start)){
   if(start==='quote'||start==='visit'){
    await page.waitForURL(start==='visit'?/visits\/new/:/quotes\/new/)
   }else{
    await page.locator("#tp-capture").waitFor()
    assert.equal(await page.evaluate(()=>window.requested.audio),false)
    assert.equal(events.length,0)
    if(start==='denied'){
     await page.getByText(/Canlı görüntü açılamadı/).waitFor()
     await page.locator('#tp-capture #exit').click()
    }else{
     await page.locator("#snap").click()
     assert.equal(await page.evaluate(()=>window.checkTrack.readyState),'ended')
     if(start==='guest'){
      assert.match(page.url(),/login/)
      assert.equal(await page.locator("#tp-uploader").count(),0)
     }else{
      await page.locator('#tp-send').waitFor()
      assert.equal(events.length,0)
      await page.locator('#tp-send').click()
      await page.getByText(/muhasebeye ulaştı/).waitFor()
      assert.equal(events.length,1)
      assert.ok(events[0].data_base64.startsWith('/9j/'))
     }
    }
   }
   assert.deepEqual(errors,[])
   console.log('PASS',width,role,start)
   return
  }
  if(start==='card'){
   await btn(role==='sales'?/Yeni Teklif/:/Yeni Servis Formu/).click()
   await page.waitForURL(role==='sales'?/quotes\/new/:/visits\/new/)
   await btn(role==='sales'?/Teklifi Kaydet/:/Servis Raporunu Kaydet/).waitFor()
   assert.deepEqual(errors,[])
   console.log('PASS',width,role,start)
   return
  }
  if(!start){
   await btn(/Saha/).click()
   await menu.waitFor()
   assert.equal(await menu.locator('button[data-action]').count(),2)
   await menu.getByRole('button',{name:"Kapat"}).click()
   if(role==="sales"){
    await page.waitForTimeout(340)
    await page.screenshot({path:'sales'+width+'.png'})
    await btn(/Fiyat Karşılaştırma/).click()
    await page.locator('#tp-price-compare').waitFor()
    await page.keyboard.press('Escape')
    await page.waitForTimeout(680)
   }
   if(role==="service"){
    await page.waitForTimeout(300)
    await page.screenshot({path:'home'+width+'.png'})
    assert.match(await snap(),/Planlı Servisler/)
    await btn(/Fiyat Karşılaştırma/).click()
    await page.locator('#tp-price-compare').waitFor()
    await page.keyboard.press("Escape")
    await page.waitForTimeout(650)
   }
  }
  if(start==='pin'||start==='menu'||start==='teklif'&&role==='service'){
   await menu.waitFor()
   assert.ok(await menu.evaluate(el=>el.scrollWidth<=el.clientWidth))
   if(role==='service'){
    assert.equal(await menu.locator('[data-action=teklif]').count(),0)
    await menu.locator('[data-action=servis]').click()
    await page.waitForURL(/#\/visits\/new/)
   }else{
    await page.screenshot({path:'saha'+width+'.png'})
    assert.equal(await menu.locator('button[data-action]').count(),3)
    if(start==='menu'){
     await menu.locator('[data-action=teklif]').click()
     await page.waitForURL(/#\/quotes\/new/)
    }else{
     assert.equal(await page.locator('link[rel="manifest"]').getAttribute("href"),"saha.json")
     await menu.locator('[data-action=fis]').click()
     await page.locator('#tp-capture').waitFor()
   await page.locator('#tp-capture #exit').click()
    }
   }
  }else if(start==='servis'){
   await page.waitForURL(/#\/visits\/new/)
   await btn(/Servis Raporunu Kaydet/).waitFor()
  }else if(start==='teklif'){
   await page.waitForURL(/#\/quotes\/new/)
   await btn(/Teklifi Kaydet/).waitFor()
  }else if(start==='fis'){
   await page.locator('#tp-capture').waitFor()
   await page.locator('#tp-capture #exit').click()
   assert.equal(events.length,0)
  }else{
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
   if(role==='sales'){
    await page.getByRole('button',{name:/Projeler \/ Çoklu Teklif/}).last().click()
    await page.waitForURL(/projects/)
   }
   if(role==='service'){
    await btn(/Planlı Servis Ekle/).click()
    await btn(/Kaydet ve Kapat/).waitFor()
    assert.match(page.url(),/service-requests\/new/)
   }
  }
  assert.equal(plans.length,0)
  assert.deepEqual(errors,[])
  console.log('PASS',width,role,start)
 }catch(e){console.log((await snap()).slice(0,1100),errors,events.length);throw e}
 finally{await ctx.close()}
}
;(async()=>{
 const browser=await chromium.launch({executablePath:process.env.EDGE_PATH,headless:true,args:['--no-first-run','--disable-background-networking','--enable-unsafe-swiftshader','--host-resolver-rules=MAP * ~NOTFOUND']})
 try{for(const args of [[390,'service','shot'],[1280,'sales'],[320,'sales'],[390,'sales','card'],[390,'service','guest'],[390,'service','denied'],[390,'service','visit'],[390,'sales','quote'],[390,'both','pin'],[390,'service','card'],[1280,'service'],[320,'service'],[390,'service'],[390,'both','menu'],[390,'both','servis'],[390,'both','teklif'],[390,'sales','fis'],[390,'service','teklif'],[390,'sales']])await exercise(browser,...args)}finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1})
