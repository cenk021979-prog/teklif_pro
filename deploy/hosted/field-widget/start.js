// One-shot hand-off to the signed-in form. No web storage or background uploads.
;(()=>{
 if(location.pathname!=="/fis-cek.html")return
 let task=receiptCamera()
 const forget=()=>{task=null}
 task.then(()=>{setTimeout(forget,600000)})
 window.addEventListener("pagehide",forget,{once:true})
 window.takeReceiptStart=()=>{
  const ready=task
  forget()
  return ready||Promise.resolve({fallback:true})
 }
})()
