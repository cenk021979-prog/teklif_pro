const fs = require('node:fs');
const path = require('node:path');
const {chromium} = require(process.env.PW_MODULE);
(async () => {
 const browser = await chromium.launch({executablePath:'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe',headless:true});
 try {
 const page = await browser.newPage();
 await page.route('http://renderer.test/**', async r=>{
   const pathname=new URL(r.request().url()).pathname;
   if(pathname==='/') return r.fulfill({contentType:'text/html',body:'<script src="/quote-print-render-v8.js"></script>'});
   const local=pathname.replace(/^\/assets\/assets\//,'assets/').replace(/^\//,'');
   return r.fulfill({path:path.join(__dirname,local)});
 });
 await page.goto('http://renderer.test/');
 for(const style of ['kurumsal','sade','teknik']){
   for(const showVat of [true,false]) {
    const bytes = await page.evaluate(async ({style,showVat})=>{
      const quote={id:25,customer_id:1,quote_code:'TEST-R0',title:'Sınama',status:'draft',created_at:'2026-12-08',subtotal:18000,subtotal_usd:600,vat_total:3600,vat_total_usd:120,total_amount:21600,total_amount_usd:720,customer_company_name:'Örnek müşteri',items:[{description:'Kamera\nGece görüş mesafesi 30 m',product_code:'CAM-01',unit:'Adet',quantity:2,unit_price:9000,unit_price_usd:300,total_price:21600,total_price_usd:720,vat_rate:20}],notes:'Teslimatta montaj yapılır. Genel toplam %20 KDV içerir.'};
      const pdf=await window.teklifRenderQuotePdf({quote,author:{is_gude_workspace:true,full_name:'Örnek Hazırlayan',phone:'555 000 0000',email:'bilgi@gudeteknoloji.com',company_name:'Güde Teknoloji'},style,showVat,kind:'offer',brandLogoUrl:'/assets/branding/gude_logo_print.png'}).catch(e=>{throw new Error(String(e.error)+' '+JSON.stringify(e.error)+' '+e.stack)});
      return Array.from(pdf);
    },{style,showVat});
    const name=style+'-'+showVat+'.pdf';fs.writeFileSync(name,Buffer.from(bytes));console.log(name,bytes.length);
   }
 }
 const data=await page.evaluate(async ()=>{
   const items=Array.from({length:120},(_,i)=>({description:'Malzeme '+(i+1)+'\nIP67 dış ortam muhafazası',product_code:'TEST-'+(i+1),quantity:1,unit_price_usd:1,unit_price:30,total_price:36,total_price_usd:1.2,vat_rate:20}));
   const quote={id:26,customer_id:1,quote_code:'UZUN-R0',title:'Uzun döküm',created_at:'2026-12-08',status:'draft',subtotal_usd:120,subtotal:3600,vat_total_usd:24,vat_total:720,total_amount:4320,total_amount_usd:144,items};
   return Array.from(await window.teklifRenderQuotePdf({quote,author:{full_name:'Başka Yetkili',company_name:'Örnek Firma'},style:'teknik',showVat:false,kind:'proforma'}));
 });fs.writeFileSync('multipage.pdf',Buffer.from(data));

 } finally { await browser.close(); }
})().catch(e=>{ console.error(e);process.exitCode=1;});