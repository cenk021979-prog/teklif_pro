"""Produce only the hosted web delta. Input is the verified 2026.12.15.3 web tree."""
import base64,hashlib,sys,json
from pathlib import Path
base,renderer,out=map(Path,sys.argv[1:])
here=Path(__file__).resolve().parent
old=here.parent/'forms-2026.12.15.3'
def sha(b):return hashlib.sha256(b).hexdigest()
for entry in (old/'candidate.sha256').read_text().splitlines():
 h,p=entry.split()
 if p.startswith('web/'):assert sha((base/Path(p).name).read_bytes())==h,p
def once(source,old,new):
 assert source.count(old)==1,old
 return source.replace(old,new)
index=once((base/'index.html').read_text('utf8'),'quote-print-data-v9.js','quote-print-data-v10.js')
main=(base/'main.dart.js').read_text('utf8')
main=once(main,'    screen.productSelection=null','    screen.introState=null\n    screen.openIntro=null\n    screen.productSelection=null')
marker='    if(screen.productRows==null&&data.productImages&&screen.c!=null){'
main=once(main,marker,"""    const lib=v.G.window.teklifIntro
    if(lib&&data.author&&data.author.is_gude_workspace===true&&screen.introState==null&&screen.c!=null){
      screen.p({$0(){
        screen.introState=lib.read(data)
        screen.openIntro=async()=>{
          if(screen.c==null||screen.r||token!==A.a7T())return
          const result=await lib.editor(data,screen.introState,screen.productSelection)
          if(result&&screen.c!=null&&!screen.r&&token===A.a7T())screen.p({$0(){
            screen.introState=result
            screen.e=screen.v6()
          }})
        }
      }})
    }
"""+marker)
main=once(main,'    return v.G.window.teklifRenderQuotePdf({...data,productImages,style,showVat,kind})',"""    const intro=lib&&kind==='offer'?lib.materialize(data,screen.introState,productImages):null
    return v.G.window.teklifRenderQuotePdf({...data,productImages,style,showVat,kind,intro})""")
marker='if(n.productRows&&n.productRows.length){'
main=once(main,marker,"""if(n.openIntro&&n.w!==B.hW){
 const act=Object.assign(new A.bco(n),{$0(){n.openIntro()}})
 const label=n.introState.enabled?"Tanıtım ✓":"Tanıtım"
 s.push(A.c3(A.p(label,o,o,o,o,o,o,o,o,o),o,o,o,o,n.r?o:act,o,o))
}
"""+marker)
photos={}
for p in sorted((here/'images').glob('*')):
 assert p.suffix in ('.jpg','.png')
 photos[p.stem]='data:image/'+('jpeg' if p.suffix=='.jpg' else 'png')+';base64,'+base64.b64encode(p.read_bytes()).decode()
data=once((old/'quote-print-data-v9.js').read_text('utf8'),'quote-print-render-v9.js','quote-print-render-v10.js')
data+="\n;(()=>{\n'use strict';\nconst pictures="+json.dumps(photos)+";\n"
for f in ['library.js','editor.js','integration.js']:data+=(here/f).read_text('utf8')+'\n'
data+='})();\n'
files={'main.dart.js':main.encode(),'index.html':index.encode(),'quote-print-data-v10.js':data.encode(),'quote-print-render-v10.js':renderer.read_bytes()}
out.mkdir(exist_ok=True,parents=True)
for name,b in files.items():
 (out/name).write_bytes(b)
 print(sha(b),name)