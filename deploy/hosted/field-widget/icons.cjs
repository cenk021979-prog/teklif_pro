// Render the launcher and three quick actions from simple vector shapes.
const {chromium}=require(process.env.PW_MODULE||'playwright')
const specs=[
 ['servis',96,'#11695f','<path d="M14.8 6.2 18.6 2.4a6 6 0 0 0-7.7 7.8l-8 8a2.1 2.1 0 0 0 3 3l8-8a6 6 0 0 0 7.7-7.8l-3.8 3.8z"/>'],
 ['fis',96,'#ac5611','<path d="M2 6h5l2-3h6l2 3h5v15H2Z"/><circle cx="12" cy="13" r="4"/>'],
 ['teklif',96,'#245593','<path d="M5 2h9l5 5v15H5ZM14 2v6h5M9 12h6M9 16h4"/>'],
 ...[192,512].map(size=>['saha',size,'#095953','<g stroke="none" fill="white"><rect x="1" y="1" width="9" height="9" rx="2.8"/><rect x="1" y="14" width="9" height="9" rx="2.8"/><rect x="14" y="14" width="9" height="9" rx="2.8"/></g><path stroke="#7ff1d2" stroke-width="3" d="M18.5 2v7M15 5.5h7"/>'])
]
;(async()=>{
 const browser=await chromium.launch({executablePath:process.env.EDGE_PATH,headless:true,args:['--no-first-run','--disable-background-networking']})
 try{
  const page=await browser.newPage({offline:true,viewport:{width:512,height:512}})
  for(const [k,_,color,icon] of specs.slice(0,3))for(const size of [192,512]){
   const key=({servis:'servis-ac',fis:'fis-cek',teklif:'teklif-ac'})[k]
   const dim=size*.60
   await page.setContent(`<body style="margin:0"><div style="background:${color};width:${size}px;height:${size}px;display:grid;place-items:center;border-radius:${size===96?50:0}%"><svg viewBox="0 0 24 24" width="${dim}" height="${dim}" fill="none" stroke="white" stroke-width="1.8" stroke-linejoin="round" stroke-linecap="round">${icon}</svg></div>`)
   await page.locator('div').screenshot({path:key+'-'+size+'.png',omitBackground:true})
  }
 }finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1})
