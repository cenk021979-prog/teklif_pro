// Flutter bindings for the hosted workspace. No independent authentication or file store.
const fieldIntent=new URLSearchParams(location.search).get("hizli")||(location.pathname==="/saha.html"?"menu":null)
let pendingField=["servis","fis","teklif","menu"].includes(fieldIntent)?fieldIntent:null
function fieldHome(user,home){
 if(!pendingField||!user)return home
 const service=A.jJ(user,"/visits/new"),sales=A.jJ(user,"/quotes/new")
 if(!service&&!sales)return home
 if(pendingField==="teklif"&&sales)return "/satis"
 if(pendingField==="servis"&&service)return "/servis"
 if((home==="/servis"&&service)||(home==="/satis"&&sales))return home
 return service?"/servis":"/satis"
}
function fieldHeader(context,user,route){
 if(!user||!["/servis","/satis"].includes(route))return []
 const service=A.jJ(user,"/visits/new"),sales=A.jJ(user,"/quotes/new")
 if(!service&&!sales)return []
 const act=key=>{
  if(!context.e||A.a5(context,false,t.d).b?.a!==user.a)return
  if(key==="servis"&&service)return A.aP(context).b0("/visits/new",null)
  if(key==="teklif"&&sales)return A.aP(context).b0("/quotes/new",null)
  if(key==="fis")return staffDialog(route==="/servis"?"service":"sales")
  fieldDialog(service,sales,act,key!=="menu")
 }
 if(pendingField){
  const key=pendingField
  pendingField=null
  requestAnimationFrame(()=>act(key))
 }
 return [queueButton("Saha",()=>act("menu"))]
}

function serviceLaunchCard(context,primary){
 const nil=null,widgets=items=>A.b(items,t.p)
 const row=items=>A.az(widgets(items),B.I,nil,B.r,B.v,0,nil)
 const column=items=>A.a3(widgets(items),B.aE,nil,B.r,B.v,0,B.z)
 const gap=n=>new A.aD(n,n,nil,nil)
 const pad=(x,y,w)=>new A.ad(new A.ah(x,y,x,y),w,nil)
 const expand=w=>A.aE(w,1,nil)
 const ink=(action,child)=>A.dY(false,A.al(11),true,child,nil,true,nil,nil,nil,nil,nil,nil,nil,nil,nil,nil,nil,nil,action,nil,nil,nil,nil,nil,nil,nil)
 const text=(str,color,size,strong)=>A.p(str,nil,nil,nil,nil,nil,
  new A.C(true,color,nil,nil,nil,nil,size,strong?B.bb:nil,nil,nil,nil,nil,nil,nil,nil,nil,nil,nil,nil,nil,nil,nil,nil,nil,nil,nil),nil,nil,nil)
 const tile=(color,radius,w)=>A.dN(false,B.ai,true,A.al(radius),w,B.F,color,0,nil,nil,nil,nil,nil,B.bS)
 const action=fn=>Object.assign(new A.bbF(),{$0:fn})
 const layout=Object.assign(new A.ana(nil),{$2:(_,box)=>{
  const wide=box.b>=886,small=box.b<616
  const lead=ink(primary.r,pad(8,6,row([
   A.ax(nil,A.cq(primary.c,B.C,nil,24),B.F,nil,nil,new A.au(B.C.aE(.16),nil,nil,A.al(12),nil,nil,B.O),nil,42,nil,nil,nil,nil,nil,42),
   gap(12),expand(column([text(primary.d,B.C,17,true),gap(2),
    text(wide?"Firma, malzeme ve servis sonucu":primary.e,B.C.aE(.9),12,false)]))
  ])))
  function link(icon,name,handler,accent){
   const color=accent?B.hw:B.C
   const line=row([A.cq(icon,color,nil,19),gap(7),expand(text(name,color,13,true))])
   return tile(accent?B.C:B.b7.aE(.21),11,ink(handler,new A.cV(new A.an(0,1/0,small&&!accent&&box.b>=346?54:46,1/0),pad(12,8,line))))
  }
  const receipt=link(B.G8,"Fiş / Fatura Yükle",action(()=>staffDialog("service")),true)
  const prices=link(B.FI,"Fiyat Karşılaştırma",serviceCompareAction(context),false)
  const plan=link(B.pl,"Planlı Servis Ekle",new A.bhY(context),false)
  const buttons=box.b<346?column([receipt,gap(8),prices,gap(8),plan]):small?column([receipt,gap(8),row([expand(prices),gap(8),expand(plan)])]):
   row([expand(receipt),gap(8),expand(prices),gap(8),expand(plan)])
  const inner=wide?row([expand(lead),gap(10),new A.aD(556,nil,buttons,nil)]):column([lead,gap(9),buttons])
  return tile(B.hw,16,pad(10,9,inner))
 }})
 return A.fc(layout)
}

function fieldDialog(service,sales,act,denied){
 if(document.querySelector('#tp-field'))return
 const sheet=document.createElement('dialog')
 sheet.id="tp-field"
 sheet.lang="tr"
 sheet.setAttribute("aria-labelledby","tp-field-title")
 sheet.innerHTML=`<style>
 #tp-field{box-sizing:border-box;margin:auto;padding:0;width:min(424px,94vw);max-height:92dvh;border:none;border-radius:24px;color:#132b40;background:#f6f9fb;box-shadow:0 20px 90px #0d243544;font:15px/1.4 system-ui,sans-serif;overscroll-behavior:contain;touch-action:pan-y}
 #tp-field::backdrop{background:#0c253881;backdrop-filter:blur(4px)}
 #tp-field header{color:white;background:linear-gradient(115deg,#10554f,#187b72);padding:22px;display:flex;align-items:center;justify-content:space-between}
 #tp-field h2{font-size:24px;line-height:1.25;margin:3px 0 0;font-weight:680;letter-spacing:-.5px}
 #tp-field small{font-weight:650;font-size:11px;letter-spacing:1.7px;color:#bfe9e2}
 #tp-field main{display:grid;gap:10px;padding:16px}
 #tp-field button{font:inherit;color:inherit;cursor:pointer;border:none}
 #tp-field header button{background:#ffffff24;padding:0;flex:none;width:44px;height:44px;display:grid;place-items:center;border-radius:50%}
 #tp-field button:focus-visible{outline:3px solid #e7ad44;outline-offset:1px}
 #tp-field main button{background:white;border:1px solid #dce6ec;box-shadow:0 2px 4px #17354408;display:flex;align-items:center;gap:13px;border-radius:16px;padding:15px 12px;text-align:left;font-weight:650;line-height:1.35;overflow-wrap:anywhere}
 #tp-field main button:hover{border-color:var(--tone)}
 #tp-field svg{display:block;width:22px;height:22px;fill:none;stroke:currentColor;stroke-width:1.8;stroke-linecap:round;stroke-linejoin:round}
 #tp-field i{display:grid;place-items:center;flex:none;height:46px;width:46px;border-radius:14px;color:var(--tone);background:var(--light)}
 #tp-field em{display:block;font:400 13px/1.35 system-ui;color:#526880;margin-top:3px}
 #tp-field main button>svg{flex:none;margin-left:auto;color:#708496;width:17px}
 #tp-field p{margin:0;font-size:13px;color:#864810}
 </style><header><div><small>TEKLİF PRO</small><h2 id="tp-field-title">Saha işlemleri</h2></div>
 <button type="button" aria-label="Kapat"><svg viewBox="0 0 24 24"><path d="m6 6 12 12M6 18 18 6"/></svg></button></header><main></main>`
 const main=sheet.querySelector("main")
 if(denied)main.innerHTML="<p>Bu işlem için yetkiniz yok. Kullanabileceğiniz işlemler aşağıda.</p>"
 function add(key,title,hint,tone,light,icon){
  const btn=document.createElement("button")
  btn.type="button"
  btn.dataset.action=key
  btn.style.setProperty("--tone",tone)
  btn.style.setProperty("--light",light)
  btn.innerHTML='<i><svg aria-hidden="true" viewBox="0 0 24 24">'+icon+'</svg></i><span>'+title+'<em>'+hint+'</em></span><svg aria-hidden="true" viewBox="0 0 24 24"><path d="m9 5 7 7-7 7"/></svg>'
  btn.onclick=()=>{sheet.close();act(key)}
  main.append(btn)
 }
 if(service)add("servis","Yeni servis formu","İşlem ve malzeme kaydet","#13736a","#def4ef",'<path d="M14.8 6.2 18.6 2.4a6 6 0 0 0-7.7 7.8l-8 8a2.1 2.1 0 0 0 3 3l8-8a6 6 0 0 0 7.7-7.8l-3.8 3.8z"/>')
 add("fis","Fiş / fatura yükle","Fotoğraf çek veya dosya seç","#ad5a15","#fff0df",'<path d="M2 6h5l2-3h6l2 3h5v15H2Z"/><circle cx="12" cy="13" r="4"/>')
 if(sales)add("teklif","Yeni satış teklifi","Ürün seç ve teklif hazırla","#2c60af","#e7efff",'<path d="M5 2h9l5 5v15H5ZM14 2v6h5M9 12h6M9 16h4"/>')
 sheet.querySelector('header button').onclick=()=>sheet.close()
 sheet.onclose=()=>sheet.remove()
 document.body.append(sheet)
 sheet.showModal()
}
