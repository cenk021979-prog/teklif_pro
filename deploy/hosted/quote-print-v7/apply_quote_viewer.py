"""Apply the quote viewer overlay to the exact deployed Flutter bundle."""
from pathlib import Path
import hashlib
import sys

source, destination = map(Path, sys.argv[1:3])
raw = source.read_bytes()
expected = "f17769dd25782253d8109f794d70dbbcbeb2c649defdfb97a95f8e50428615ca"
if hashlib.sha256(raw).hexdigest() != expected:
    raise SystemExit("Source bundle does not match deployed 2026.12.08.6")
js = raw.decode("utf-8")

def replace_once(old, new):
    global js
    if js.count(old) != 1:
        raise SystemExit(f"Unexpected match count for {old[:70]}")
    js = js.replace(old, new, 1)

# Native PDF embeds consume pointer events over Flutter popup routes. Retain
# native scrolling and zooming while closed, including after dismiss or resize.
replace_once("a4.gdn().fK()\nr=a4.e", """a4.gdn().fK()
if(a4.a.a===B.bNR||a4.a.a===B.bNT||a4.a.a===B.bNU){
  a4.teklifPrintMenuOpen=true
  A.teklifSetPrintMenuOpen(true)
}
r=a4.e""")
replace_once("Wy(){var s,r,q=this,p=q.e", """Wy(){var s,r,q=this,p=q.e
if(q.teklifPrintMenuOpen){
  q.teklifPrintMenuOpen=false
  A.teklifSetPrintMenuOpen(false)
}""")
replace_once("a1b(a,b,c,d,e,f,g,h,i,j){var s=null", """teklifPrintFrame:null,
teklifOpenPrintMenus:0,
teklifSetPrintMenuOpen(open){
  A.teklifOpenPrintMenus=Math.max(0,A.teklifOpenPrintMenus+(open?1:-1))
  const frame=A.teklifPrintFrame
  if(frame)frame.style.pointerEvents=A.teklifOpenPrintMenus?"none":"auto"
},
a1b(a,b,c,d,e,f,g,h,i,j){var s=null""")
replace_once("s.title=r.a.d\ns.style.width", """s.title=r.a.d
A.teklifPrintFrame=s
r.teklifPrintFrame=s
s.style.pointerEvents=A.teklifOpenPrintMenus?"none":"auto"
s.style.width""")
replace_once("m(){var s=v.G.URL,r=this.e\nr===$", """m(){var s=v.G.URL,r=this.e
if(A.teklifPrintFrame===this.teklifPrintFrame)A.teklifPrintFrame=null
r===$""")

# An isolated input snapshot and a single Future per selection already drive
# preview, download and print. Keep the project/unsaved quote renderer intact.
replace_once("q.f=s.bg()\nq.e=q.v6()", """if(q.a.d!=null||!(q.a.c&&q.a.c.a>0))q.f=s.bg()
q.e=q.v6()""")
replace_once("v6(){var s=0,r=A.l(t.D),q,p=this,o,n,m,l,k,j,i", """v6(){
const screen=this,quote=screen.a.c
if(screen.a.d==null&&quote&&quote.a>0){
  const token=A.a7T()
  const id=quote.a
  const style=screen.d.b
  const kind=screen.w===B.hW?"proforma":"offer"
  const showVat=screen.x==null?quote.R8:screen.x
  if(!screen.teklifPrintData||screen.teklifPrintToken!==token){
    screen.teklifPrintToken=token
    const data=Promise.resolve().then(()=>v.G.window.teklifQuotePrintData(id,token))
    screen.teklifPrintData=data
    data.catch(()=>{if(screen.teklifPrintData===data)screen.teklifPrintData=null})
  }
  const sessionGuard=()=>{
    if(!token||token!==A.a7T())throw new Error("Oturum değişti. Teklifi tekrar açın.")
  }
  const bytes=screen.teklifPrintData.then(data=>{
    sessionGuard()
    if(!data.quote||data.quote.id!==id)throw new Error("Teklif kimliği doğrulanamadı.")
    return v.G.window.teklifRenderQuotePdf({...data,style,showVat,kind})
  }).then(bytes=>{
    sessionGuard()
    if(!(bytes instanceof Uint8Array)||bytes.length===0)throw new Error("PDF oluşturulamadı.")
    return bytes
  })
  return A.fI(bytes,t.D)
}
var s=0,r=A.l(t.D),q,p=this,o,n,m,l,k,j,i""")
destination.write_bytes(js.encode("utf-8"))
print(hashlib.sha256(destination.read_bytes()).hexdigest())
