"""Hosted Flutter UI overlay on the verified 2026.12.29.2 bundle."""
from pathlib import Path
import hashlib,sys,json,datetime

def build(data):
    if hashlib.sha256(data).hexdigest()!="fd89e5e481c475fc22f5a58ca249f223ea958cbf2021e8fdc6b992448119d34f":
        raise ValueError("Different hosted bundle")
    s=data.decode()
    def change(a,b):
        nonlocal s
        if s.count(a)!=1:raise ValueError(a)
        s=s.replace(a,b)
    # Same green card, distinct primary action, comparison route and project button.
    old=r'''r=A.b([new A.RX(B.h7,"Yeni Teklif","Firma se\xe7, \xfcr\xfcn ekle, PDF haz\u0131rla",new A.bfa(a),B.bPH),B.au],s)
r.push(staffAction("sales"),B.au)
B.f.G(r,A.b([A.dW(B.am2,new A.T("sales_home_compare_quotes",t.O),A.p("Fiyat Karşılaştırma",i,i,i,i,i,i,i,i,i),new A.bcG(a),i),B.au,A.dW(B.alD,B.bPK,B.bJ_,new A.bfb(a),i),B.au],s))'''
    change(old,'r=A.b([serviceLaunchCard(a,'+old.splitlines()[0][7:-9]+',true),B.au],s)')
    change('function serviceLaunchCard(context,primary){','function serviceLaunchCard(context,primary,sales=false){')
    change('text(wide?"Firma, malzeme ve servis sonucu"', 'text(wide&&!sales?"Firma, malzeme ve servis sonucu"')
    change('action(()=>staffDialog("service")),true)', 'action(()=>staffDialog(sales?"sales":"service")),true)')
    change('"Fiyat Karşılaştırma",serviceCompareAction(context),false)', '"Fiyat Karşılaştırma",sales?new A.bcG(context):serviceCompareAction(context),false)')
    change('const plan=link(B.pl,','const plan=sales?link(B.xF,"Projeler / Çoklu Teklif",new A.bfb(context),false):link(B.pl,')
    change('new A.aD(556,nil,buttons,nil)', 'new A.aD(sales?594:556,nil,buttons,nil)')
    # No authentication changes. Only the dedicated photo launcher starts before login.
    camera=Path(__file__).with_name("fis-kamera.js").read_text(encoding="utf8")
    change("const fieldIntent=new URLSearchParams",camera+'\n'+
           'const fieldIntent=({"/servis-ac.html":"servis","/fis-cek.html":"fis","/teklif-ac.html":"teklif"})[location.pathname]||new URLSearchParams')
    change('if(o&&!r)return"/login"', 'if(o&&(!r||(pendingField&&a==="/")))return"/login"')
    change('if(key==="fis")return staffDialog(route==="/servis"?"service":"sales")','''if(key==="fis"){
   const department=route==="/servis"?"service":"sales"
   const start=window.takeReceiptStart
   delete window.takeReceiptStart
   return (start?start():receiptCamera()).then(result=>{
    if(result.cancelled||!context.e||A.a5(context,false,t.d).b?.a!==user.a)return
    staffDialog(department,result.file)
   })
  }''')
    change('function staffDialog(department){','function staffDialog(department,initialFile){')
    change('dialog.showModal()\n}\n\nfunction serviceCompareAction','dialog.showModal()\n if(initialFile)select({files:[initialFile]})\n}\n\nfunction serviceCompareAction')
    change('add("fis","Fiş / fatura yükle","Fotoğraf çek veya dosya seç"', 'add("fis","Fiş çek","Kamerayı aç veya dosya seç"')
    return s.encode()


def assets(folder,dest):
    def checked(name,sha):
        raw=(folder/name).read_bytes()
        if hashlib.sha256(raw).hexdigest()!=sha:
            raise ValueError(name)
        return raw.decode()
    base=json.loads(checked('manifest.json','5de16f5e8e7acf320a4840269f68122c8674a63e378c0bcaac21112d497a0ec2'))
    saha=json.loads(checked('saha.json','ddb8a26a9d54f45e1807bf1c86a8cd5122157b2cfe5691875e227ab65b6f1160'))
    page=checked('index.html','05679a5b4ea7ddfab13352184901f675711364fa24fc49299ae6aaa0a879f1f8')
    files={}
    def encode(m):
        return (json.dumps(m,ensure_ascii=False,indent=2)+'\n').encode()
    items=[('servis-ac','Yeni Servis'),('fis-cek','Fiş Çek'),('teklif-ac','Yeni Teklif')]
    for item,(slug,title) in zip(base['shortcuts'],items,strict=True):
        item.update(url='./'+slug+'.html',name=title)
        icon=item['icons'][0]['src']
        launch=dict(base,id=item['url'],name=title,short_name=title,start_url=item['url'])
        launch.pop('shortcuts')
        launch['icons']=[dict(src=slug+'-'+str(i)+'.png',sizes=f'{i}x{i}',type='image/png') for i in (192,512)]
        for entry in launch['icons']:
            files[entry['src']]=Path(__file__).with_name(entry['src']).read_bytes()
        files[slug+'.json']=encode(launch)
        p=page.replace('Güde Teklif',title).replace('href="manifest.json"',f'href="{slug}.json"').replace('icons/Icon-192.png',slug+'-192.png')
        if slug=='fis-cek':
            p=p.replace('<body>', '<body>\n  <script src="fis-kamera.js"></script>')
        files[slug+'.html']=p.encode()
    files['fis-kamera.js']=(Path(__file__).with_name('fis-kamera.js').read_bytes()+b'\n'+Path(__file__).with_name('start.js').read_bytes())
    saha['shortcuts']=base['shortcuts']
    files['manifest.json']=encode(base)
    files['saha.json']=encode(saha)
    for name,data in files.items():
        if (dest/name).is_symlink():
            raise ValueError(name)
        (dest/name).write_bytes(data)
    return {name:hashlib.sha256(data).hexdigest() for name,data in files.items()}


if __name__=="__main__":
    src,out=map(Path,sys.argv[1:3])
    if src.resolve()==out.resolve():
        raise ValueError("Write to an inactive release")
    data=build(src.read_bytes())
    digest=hashlib.sha256(data).hexdigest()
    if len(sys.argv)==4:
        root=out.parent
        if root.name!="2026.12.29.3" or root.is_symlink() or out.name!="main.dart.js":
            raise ValueError("Unexpected target")
        mf=root/"WEB_MANIFEST.json"
        meta=json.loads(mf.read_text())
        meta.update(assets(src.parent,root))
        now=datetime.datetime.now(datetime.timezone.utc).isoformat()
        v=("2026.12.29.3\nchannel: production\nbuilt_at: "+now+"\nsource_commit: "+sys.argv[3]+"\n").encode()
        (root/"WEB_VERSION").write_bytes(v)
        meta.update({"WEB_VERSION":hashlib.sha256(v).hexdigest(),"main.dart.js":digest})
        mf.write_text(json.dumps(meta,indent=2)+"\n")
    out.write_bytes(data)
    print(digest)
