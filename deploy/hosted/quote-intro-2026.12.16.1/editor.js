// Browser-local, explicit opt-in. Store edits only, never quote data or prices.
function storageKey(data){
 return 'gude.intro.v1:'+JSON.stringify([data.author.email||data.author.full_name,data.quote.id,data.quote.quote_code,data.quote.updated_at]);
}
function readSettings(data){
 const s=initial(data);
 try{
  const r=JSON.parse(localStorage.getItem(storageKey(data)));
  if(!r)return s;
  for(const k of ['layout','title','intro','pick','enabled'])if(k in r)s[k]=r[k];
  if(!Object.hasOwn(promos,s.pick))s.pick='';
  for(const [k,v] of Object.entries(r.ads||{}))if(Object.hasOwn(promos,k))s.ads[k]={...message(k),...v};
  for(const [i,v] of Object.entries(r.changes||{}))if(s.rows[i])for(const k of ['on','photo','name','text','href'])if(k in v)s.rows[i][k]=v[k];
  s.remember=true;
  return s;
 }catch{return initial(data)}
}
function save(data,s){
 const key=storageKey(data);
 if(!s.remember){localStorage.removeItem(key);return}
 const original=initial(data),changes={};
 for(const r of s.rows)for(const k of ['on','photo','name','text','href'])if(r[k]!==original.rows[r.i][k])(changes[r.i]??={})[k]=r[k];
 const {layout,title,intro,pick,enabled,ads}=s;
 localStorage.setItem(key,JSON.stringify({layout,title,intro,pick,enabled,ads,changes}));
}
function editor(data,value,allowed){
 const s=JSON.parse(JSON.stringify(value)),{pick,included}=suggest(data);
 const d=document.createElement('dialog');
 d.setAttribute('aria-label','Görselli tanıtım');d.className='tpIntro';
 document.body.append(d);
 const el=(p,tag,text,cls)=>{const n=document.createElement(tag);if(text)n.textContent=text;if(cls)n.className=cls;p.append(n);return n};
 el(d,'style',styles);
 const top=el(d,'div','','bar');el(top,'strong','Görselli tanıtım');
 const body=el(d,'div','','body'),checks=[];
 function checkbox(p,text,on,cb){const l=el(p,'label','','check'),n=el(l,'input');n.type='checkbox';n.checked=on;n.onchange=()=>cb(n.checked);el(l,'span',text);return n}
 const toggle=checkbox(top,'İlk sayfaya ekle',s.enabled,b=>s.enabled=b);
 function field(p,label,obj,key,len,area=false){
  const l=el(p,'label',label),n=el(l,area?'textarea':'input');
  n.value=obj[key]||'';n.maxLength=len;
  n.oninput=()=>{obj[key]=n.value;toggle.checked=s.enabled=true};
  if(key==='href')checks.push(n);
  return n;
 }
 function select(p,title,options,v,cb){
  const l=el(p,'label',title),n=el(l,'select');
  for(const [key,text] of Object.entries(options))n.add(new Option(text,key));n.value=v;
  n.onchange=()=>{cb(n.value);toggle.checked=s.enabled=true};
  return n;
 }
 select(body,'Düzen',{gallery:'Yan yana · Üçlü görseller',list:'Alt alta · Ayrıntılı'},s.layout,x=>s.layout=x);
 const opts={'':'Ek hizmet tanıtma'};
 for(const k in promos)opts[k]=promos[k][0]+(k===pick?' · Önerilen':included[k]?' · Teklifte var':'');
 const choice=select(body,'Ek hizmet · Fiyatı değiştirmez',opts,s.pick,x=>{s.pick=x;ad()});
 for(const o of choice.options)if(included[o.value])o.disabled=true;
 if(included[s.pick])s.pick=choice.value='';
 const promo=el(body,'div','','promo');
 function ad(){
  promo.replaceChildren();promo.hidden=!s.pick;if(!s.pick)return;
  const item=s.ads[s.pick]??=message(s.pick);
  field(promo,'Tanıtım başlığı',item,'title',75);
  field(promo,'Tanıtım metni',item,'text',310,true);
  field(promo,'Bağlantı metni',item,'action',42);
  field(promo,'Hedef adres · Boşsa bilgi@gudeteknoloji.com için e-posta açar',item,'href',450).placeholder='https://…';
 }
 ad();
 const lead=el(body,'details');el(lead,'summary','Üst yazıyı düzenle');
 field(lead,'Başlık',s,'title',90);field(lead,'Giriş · {firma} müşteri adıyla doldurulur',s,'intro',300,true);
 el(body,'strong','Tanıtılacak ürünler');
 el(body,'small','İlk üç uygun kalem seçilir. Satırdaki adedi otomatik alır. Seçimler fiyat tablosunu değiştirmez. Görseli gizlenen ürünün fotoğrafı tanıtımda da gizlenir.');
 for(const row of s.rows){
  const box=el(body,'div','','box'),head=el(box,'div','','line'),preview=data.productImages?.[row.i]||pictures[row.asset];
  if(preview&&(!data.productImages?.[row.i]||allowed?.has(String(row.i))))el(head,'img').src=preview;
  const marked=checkbox(head,row.qty+' · '+row.name,row.on,v=>{row.on=v;toggle.checked=s.enabled=true});
  const det=el(box,'details');el(det,'summary','Metni ve bağlantıyı düzenle');
  field(det,'Ürün adı',row,'name',65);
  field(det,'Kısa açıklama · {adet} ve {firma} kullanılabilir',row,'text',190,true);
  field(det,'Ürün bağlantısı · İsteğe bağlı',row,'href',450).placeholder='https://…';
  if(preview)checkbox(det,'Tanıtımda görseli kullan',row.photo,v=>{row.photo=v;toggle.checked=s.enabled=true});
  det.oninput=()=>{marked.checked=row.on=true};
 }
 checkbox(body,'Bu revizyon için tercihlerimi bu tarayıcıda hatırla',s.remember||false,b=>s.remember=b);
 el(body,'small','Ortak bilgisayarda işaretlemeyin. Değişiklikler diğer cihazlara aktarılmaz.');
 const error=el(d,'div','','error');error.setAttribute('role','alert');
 const bottom=el(d,'div','','bar');el(bottom,'button','Vazgeç').onclick=()=>d.close();
 el(bottom,'button','Uygula','apply').onclick=()=>{
  const bad=checks.find(n=>n.isConnected&&n.value.trim()&&!cleanUrl(n.value.trim()));
  if(bad&&s.enabled){const more=bad.closest('details');if(more)more.open=true;bad.focus();error.textContent='Bağlantı https:// ile başlamalı.';return}
  if(s.enabled&&!s.pick&&!s.rows.some(x=>x.on)&&!s.intro.trim()){error.textContent='Üst yazı, ürün veya hizmet seçin.';return}
  try{save(data,s)}catch{if(s.remember){error.textContent='Bu tarayıcıda saklanamadı. Hatırlama seçimini kapatın.';return}}
  d.close('yes');
 };
 return new Promise(resolve=>{d.onclose=()=>{d.remove();resolve(d.returnValue==='yes'?s:null)};d.showModal()});
}
const styles=`
.tpIntro{padding:0;border:0;color:#153452;font:15px/1.4 system-ui;width:min(620px,94vw);max-width:96vw;border-radius:15px;box-shadow:0 15px 60px #0124}
.tpIntro[open]{display:flex;flex-direction:column;max-height:90dvh}
.tpIntro::backdrop{background:#102f4c88}
.tpIntro *{box-sizing:border-box;min-width:0;overflow-wrap:anywhere}
.tpIntro .bar,.tpIntro .line,.tpIntro .check{display:flex;align-items:center;gap:8px}
.tpIntro .bar{justify-content:space-between;flex-wrap:wrap;padding:12px 18px;background:#eef5fa}
.tpIntro .body{padding:12px 18px;overflow:auto;overscroll-behavior:contain}
.tpIntro strong,.tpIntro small,.tpIntro label{display:block;margin:6px 0}
.tpIntro select,.tpIntro textarea,.tpIntro input:not([type=checkbox]){display:block;width:100%;border:1px solid #bfd1df;color:#153452;background:white;border-radius:7px;font:inherit;padding:7px;margin-top:4px}
.tpIntro textarea{height:112px;resize:vertical}
.tpIntro .promo{padding:6px 12px;background:#f1f7fa;border-radius:10px}
.tpIntro input[type=checkbox]{accent-color:#065d91;width:18px;height:18px;flex:none}
.tpIntro button,.tpIntro summary,.tpIntro select{cursor:pointer}
.tpIntro .box{border-top:1px solid #d0dfec;padding:5px 0}
.tpIntro .line img{width:50px;height:44px;object-fit:contain}
.tpIntro summary{margin:10px 0;color:#086299;font-weight:600}
.tpIntro button{padding:9px 20px;background:white;color:#113352;border:0;border-radius:20px;font:inherit}
.tpIntro button.apply{background:#075e9b;color:white}.tpIntro .error{color:#9e220e;padding:0 16px}
`;