// In-memory only. No image leaves this page until the existing upload is confirmed.
function receiptCamera(){
 return new Promise(resolve=>{
  if(window.top!==window.self||document.hidden||!window.HTMLDialogElement?.prototype.showModal){
   resolve({fallback:true});return
  }
  const d=document.createElement("dialog")
  d.id="tp-capture"
  d.lang="tr"
  d.setAttribute("aria-label","Fiş çek")
  d.innerHTML=`<style>
 #tp-capture{margin:auto;border:0;box-sizing:border-box;background:#102c30;color:#fff;width:min(100vw,600px);max-width:100vw;padding:0;max-height:100dvh;overflow:auto;font:15px/1.4 system-ui,sans-serif;border-radius:20px;touch-action:manipulation}
 #tp-capture::backdrop{background:#071a20f2}
 #tp-capture header,#tp-capture footer{display:flex;align-items:center;justify-content:space-between;padding:12px 16px;gap:10px}
 #tp-capture header{padding-top:max(env(safe-area-inset-top),12px)}
 #tp-capture footer{padding-bottom:max(env(safe-area-inset-bottom),14px);display:grid;grid-template-columns:1fr 72px 1fr}
 #tp-capture h2{margin:0;font:650 19px system-ui}
 #tp-capture button{border:none;border-radius:12px;background:#ffffff1e;color:white;padding:8px;min-height:44px;font:600 14px system-ui;cursor:pointer;overflow-wrap:anywhere}
 #tp-capture button:focus-visible{outline:3px solid #f5b85f}
 #tp-capture video{display:block;background:#071a20;width:100%;height:clamp(135px,100vh - 238px,650px);height:clamp(135px,100dvh - 238px,650px);object-fit:contain}
 #tp-capture p{padding:10px 16px 0;margin:0;text-align:center;color:#def6ed;font-size:14px}
 #tp-capture #snap{border:4px solid white;border-radius:50%;height:72px;box-shadow:inset 0 0 0 4px #102c30;background:white}
 #tp-capture #snap:disabled{opacity:.42}
 #tp-capture input{display:none}
 @media(max-width:600px){#tp-capture{border-radius:0}}
 </style><header><h2>Fiş çek</h2><button id="exit" type="button">Vazgeç</button></header>
 <video autoplay muted playsinline aria-label="Kamera görüntüsü"></video>
 <p role="status">Arka kamera açılıyor…</p>
 <footer><button id="gallery" type="button">Dosya seç</button><button id="snap" type="button" aria-label="Fotoğraf çek" disabled></button><button id="native" type="button">Cihaz kamerası</button></footer>
 <input id="photo" type="file" accept="image/*" capture="environment"><input id="files" type="file" accept="image/*,.pdf,.xml">`
 const node=s=>d.querySelector(s),video=node("video"),snap=node("#snap"),msg=node("p")
 let stream=null,closed=false,timer
 const stop=()=>{clearTimeout(timer);if(stream)stream.getTracks().forEach(t=>t.stop());stream=null;video.srcObject=null;snap.disabled=true}
 function finish(value){
  if(closed)return
  closed=true
  stop()
  document.removeEventListener("visibilitychange",visibility)
  window.removeEventListener("pagehide",cancel)
  d.close();d.remove();resolve(value)
 }
 function cancel(){finish({cancelled:true})}
 function fallback(){
  stop()
  msg.textContent="Canlı görüntü açılamadı. Kamera iznini kontrol edin veya cihaz kamerasını kullanın."
  video.hidden=true;video.style.display="none";snap.style.display="none"
  node("footer").style.gridTemplateColumns="1fr 1fr"
 }
 function visibility(){if(document.hidden)fallback()}
 for(const [button,input] of [["#native","#photo"],["#gallery","#files"]]){
  const picker=node(input)
  node(button).onclick=()=>{fallback();msg.textContent="Kamerayı veya bir dosyayı seçin.";picker.click()}
  picker.onchange=()=>{if(picker.files[0])finish({file:picker.files[0]})}
 }
 node("#exit").onclick=cancel
 d.oncancel=e=>{e.preventDefault();cancel()}
 snap.onclick=()=>{
  if(!stream||snap.disabled||!video.videoWidth)return
  snap.disabled=true
  try{
   const canvas=document.createElement("canvas")
   canvas.width=video.videoWidth;canvas.height=video.videoHeight
   canvas.getContext("2d").drawImage(video,0,0)
   canvas.toBlob(blob=>{
    if(closed)return
    if(!blob){fallback();return}
    finish({file:new File([blob],"fis-"+Date.now()+".jpg",{type:"image/jpeg"})})
   },"image/jpeg",.94)
  }catch{fallback()}
 }
 d.addEventListener("keydown",e=>e.stopPropagation())
 document.body.append(d);d.showModal()
 document.addEventListener("visibilitychange",visibility)
 window.addEventListener("pagehide",cancel)
 timer=setTimeout(fallback,18000)
 async function open(){
  try{
   const media=await navigator.mediaDevices.getUserMedia({video:{facingMode:{ideal:"environment"},width:{ideal:2560},height:{ideal:1920}},audio:false})
   if(closed||document.hidden||video.hidden){media.getTracks().forEach(t=>t.stop());return}
   stream=media
   video.muted=true
   video.srcObject=media
   await video.play()
   if(closed||!stream)return
   clearTimeout(timer)
   for(const track of media.getVideoTracks())track.onended=fallback
   msg.textContent="Fişin tamamını kadraja alın. Göndermeden önce kontrol edebilirsiniz."
   snap.disabled=false
  }catch{if(!closed)fallback()}
 }
 open()
 })
}
