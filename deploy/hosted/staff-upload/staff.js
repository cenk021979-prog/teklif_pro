// Hosted Flutter binding. Use its existing authenticated, company-scoped client.
function staffAction(department){
 const nil=null
 const action=Object.assign(new A.bbF(),{$0:()=>staffDialog(department)})
 return A.dW(B.am8,new A.T(department+"_home_document_upload",t.O),
    A.p("Fiş / Fatura Yükle",nil,nil,nil,nil,nil,nil,nil,nil,nil),action,nil)
}
function staffRequest(payload){
 return new Promise((resolve,reject)=>{
  let step=0, result=A.l(t.H), handler=1, errors=[]
  const run=A.h(function(code,value){
   if(code===1){errors.push(value);step=handler}
   for(;;)switch(step){
    case 0:{
     const fields=A.A(t.N,t.X)
     for(const key of Object.keys(payload))fields.j(0,key,payload[key])
     step=2
     return A.d($.aM().AG("/staff-documents",fields,A.nP(null,B.EA,null),t.z),run)
    }
    case 1:{
     handler=3
     const error=A.a6(errors.pop())
     reject(new Error(A.cc(error)))
     return A.j(null,result)
    }
    case 2:
     handler=3
     if(value && value.a && J.e(value.a.h(0,"received"),true))resolve()
     else reject(new Error("Teslim doğrulanamadı. Aynı belgeyle tekrar deneyin."))
     return A.j(null,result)
    case 3:return A.i(errors.at(-1),result)
   }
  })
  A.k(run,result)
 })
}
function staffDialog(department){
 if(document.getElementById("tp-uploader"))return
 const dialog=document.createElement("dialog")
 dialog.id="tp-uploader"
 dialog.lang="tr"
 dialog.setAttribute("aria-labelledby","tp-title")
 dialog.innerHTML='<style>'+
 '#tp-uploader{border:0;border-radius:20px;background:white;color:#18304d;padding:0;width:min(456px,94vw);max-height:90vh;max-height:90dvh;overflow:auto;box-shadow:0 16px 80px #0b213442;font:15px/1.45 system-ui,sans-serif;overscroll-behavior:contain;user-select:text;touch-action:auto}'+
 '#tp-uploader::backdrop{background:#10274187}#tp-uploader *{box-sizing:border-box;overflow-wrap:anywhere}'+
 '#tp-uploader main{padding:clamp(15px,4vw,25px)}#tp-uploader h2{font-size:21px;line-height:1.25;margin:4px 0 8px}'+
 '#tp-uploader header{color:#1b6864;font-weight:650}#tp-uploader p{margin:0 0 16px;color:#4b6177;font-size:14px}'+
 '#tp-uploader button,#tp-uploader input{border-radius:11px;font:inherit;padding:12px;border:1px solid #b9ccdc;min-height:46px;cursor:pointer;width:100%;background:white;color:#154b86}'+
 '#tp-uploader button{font-weight:600}#tp-uploader button:disabled{opacity:.55;cursor:default}'+
 '#tp-uploader button:focus-visible,#tp-uploader input:focus{outline:3px solid #76b8ea;outline-offset:1px}'+
 '#tp-uploader [data-main]{background:#174e92;color:white;border-color:#174e92}#tp-uploader .pick{background:#f2f7fc;display:flex;align-items:center;gap:12px;text-align:left;margin:9px 0}'+
 '#tp-uploader .pick svg{width:24px;flex:none}#tp-uploader small{display:block;font-size:13px;font-weight:400;color:#49637c}'+
 '#tp-uploader img{width:100%;height:115px;object-fit:contain;margin:8px 0;background:#f1f5f9;border-radius:8px}'+
 '#tp-uploader footer{display:flex;gap:8px;margin-top:16px;flex-wrap:wrap}#tp-uploader footer button{flex:1 1 85px}#tp-uploader footer [data-main]{flex-grow:2}'+
 '#tp-uploader label{display:block;margin:14px 0 6px;font-weight:600;font-size:14px}#tp-uploader input{font-size:16px;color:#182f4b;cursor:text}'+
 '#tp-uploader [role=status]{margin-top:10px;color:#126664}#tp-uploader [role=alert]{margin-top:8px;color:#a42124}#tp-uploader [hidden]{display:none!important}'+
 '</style><main><header>'+(department==="service"?"Servis":"Satış")+' · Muhasebe</header>'+
 '<h2 id="tp-title">Fiş / Fatura Yükle</h2><div id="tp-content"><p>Belgenin tamamı görünsün. Muhasebe ekibi kontrol edip onaylayacak.</p>'+
 '<div id="tp-choices"><button class="pick" id="tp-camera"><svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7"><path d="M2 6h5l2-3h6l2 3h5v15H2Z"/><circle cx="12" cy="13" r="4"/></svg><span>Fotoğraf çek<small>Telefonun arka kamerasını kullan</small></span></button>'+
 '<button class="pick" id="tp-pick"><svg aria-hidden="true" viewBox="0 0 24 24" stroke="currentColor" fill="none" stroke-width="1.7"><path d="M5 2h9l5 5v15H5ZM14 2v6h5M8 12h8M8 16h6"/></svg><span>Galeriden veya dosyadan seç<small>Fotoğraf, PDF veya e-Fatura XML</small></span></button><small>Tek belge · En fazla 15 MB</small></div>'+
 '<input hidden type="file" id="tp-shot" capture="environment" accept="image/*"><input hidden type="file" id="tp-file" accept=".jpg,.jpeg,.png,.webp,.heic,.heif,.pdf,.xml,image/jpeg,image/png,image/webp,image/heic,image/heif,application/pdf,application/xml,text/xml">'+
 '<div id="tp-selected" hidden><img id="tp-thumb" alt="Belge önizlemesi" hidden><strong id="tp-name"></strong><button id="tp-change">Belgeyi değiştir</button>'+
 '<label for="tp-note">Not (isteğe bağlı)</label><input id="tp-note" maxlength="160" placeholder="Örn. Depo işi için yakıt"></div></div>'+
 '<div role="status" aria-live="polite"></div><div role="alert"></div>'+
 '<footer><button id="tp-close">Vazgeç</button><button id="tp-send" data-main hidden>Muhasebeye gönder</button></footer></main>'
 const el=id=>dialog.querySelector('#tp-'+id)
 const error=dialog.querySelector('[role=alert]'), status=dialog.querySelector('[role=status]')
 let file=null, preview="", uid="", busy=false, done=false
 function release(){
  if(preview)URL.revokeObjectURL(preview)
  preview=""
  el("thumb").removeAttribute("src")
  file=null
 }
 function reset(){
  release()
  error.textContent=status.textContent=""
  el("content").hidden=false
  el("selected").hidden=el("send").hidden=true
  el("choices").hidden=false
  if(done)el("note").value=""
  done=false
  el("close").textContent="Vazgeç"
  el("send").textContent="Muhasebeye gönder"
  el("camera").focus()
 }
 function select(input){
  const item=input.files[0]
  input.value=""
  if(!item||busy)return
  if(!item.size||item.size>15*1024*1024){error.textContent="Boş olmayan, en fazla 15 MB boyutunda bir dosya seçin.";return}
  if(!/\.(jpe?g|png|webp|heic|heif|pdf|xml)$/i.test(item.name)&&!/^image\/(jpeg|png|webp|heic|heif)$/i.test(item.type)){
   error.textContent="Fotoğraf, PDF veya XML dosyası seçin.";return
  }
  release()
  error.textContent=""
  file=item
  uid=crypto.randomUUID()
  el("choices").hidden=true
  el("selected").hidden=el("send").hidden=false
  el("name").textContent=item.name+" · "+Math.ceil(item.size/1024)+" KB"
  const thumb=el("thumb")
  thumb.hidden=true
  if(/^image\/(jpeg|png|webp|heic|heif)$/i.test(item.type)){
    preview=URL.createObjectURL(item)
    thumb.onload=()=>{thumb.hidden=false}
    thumb.onerror=()=>{thumb.hidden=true}
    thumb.src=preview
  }
  el("send").focus()
 }
 el("camera").onclick=()=>el("shot").click()
 el("pick").onclick=()=>el("file").click()
 for(const input of [el("shot"),el("file")])input.onchange=()=>select(input)
 el("change").onclick=reset
 el("close").onclick=()=>{if(!busy)dialog.close()}
 dialog.oncancel=e=>{if(busy)e.preventDefault()}
 dialog.onclose=()=>{release();dialog.remove()}
 dialog.addEventListener("keydown",e=>e.stopPropagation())
 el("send").onclick=async()=>{
  if(busy)return
  if(done){reset();return}
  if(!file)return
  busy=true
  const controls=dialog.querySelectorAll("button,input")
  controls.forEach(x=>x.disabled=true)
  error.textContent=""
  status.textContent="Belge yükleniyor ve okunuyor. Bu pencereyi açık tutun."
  const timer=setTimeout(()=>{status.textContent="Belge hâlâ işleniyor. Tekrar göndermeniz gerekmiyor."},15000)
  try{
   const data=await new Promise((ok,fail)=>{
    const r=new FileReader()
    r.onload=()=>ok(r.result.split(",")[1])
    r.onerror=()=>fail(new Error("Dosya okunamadı. Yeniden seçin."))
    r.readAsDataURL(file)
   })
   await staffRequest({client_uid:uid,file_name:file.name.slice(-255),data_base64:data,department,note:el("note").value.trim()})
   release()
   done=true
   el("content").hidden=true
   el("close").textContent="Kapat"
   el("send").textContent="Yeni belge yükle"
   status.textContent="Belge muhasebeye ulaştı. Kontrol için taslaklara eklendi."
  }catch(e){
   status.textContent=""
   error.textContent=(e.message||"Yükleme tamamlanamadı. Bağlantıyı kontrol edip tekrar deneyin.").slice(0,260)
  }finally{
   clearTimeout(timer)
   busy=false
   controls.forEach(x=>x.disabled=false)
   if(done)el("close").focus()
  }
 }
 document.body.append(dialog)
 dialog.showModal()
}
