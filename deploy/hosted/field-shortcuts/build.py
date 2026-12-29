"""Hosted Flutter UI overlay on the verified 2026.12.29.1 bundle."""
from pathlib import Path
import hashlib,sys,json,datetime

def build(data):
    if hashlib.sha256(data).hexdigest()!="52057d6473cdfc14d9e7bbbe1af362eda9689d9a1d9549000c80dcd680017d57":
        raise ValueError("Different hosted bundle")
    s=data.decode()
    def change(a,b):
        nonlocal s
        if s.count(a)!=1:raise ValueError(a)
        s=s.replace(a,b)
    anchor='function staffAction(department){'
    change(anchor,Path(__file__).with_name('actions.js').read_text(encoding='utf8')+'\n'+anchor)
    card=r'new A.RX(B.h6,"Yeni Servis Formu","Firma, malzeme, yap\u0131lan i\u015flem ve servis sonucu",new A.bhX(a1),B.bQc)'
    change(card,'serviceLaunchCard(a1,'+card+')')
    change('if(s||!p||a==="/panel")return q','if(s||!p||a==="/panel")return fieldHome(c,q)')
    change('l=A.jS(A.b([A.cN(n,n,n,B.eE,n,n,s,n,n,n,"Yenile"),B.c6],r)',
           'l=A.jS(A.b([...fieldHeader(a,m,o.d),A.cN(n,n,n,B.eE,n,n,s,n,n,n,"Yenile"),B.c6],r)')
    return s.encode()


def assets(folder, dest):
    def verified(name, checksum):
        raw=(folder/name).read_bytes()
        if hashlib.sha256(raw).hexdigest()!=checksum:
            raise ValueError(name)
        return raw.decode()
    base=json.loads(verified('manifest.json','6c0e0f20a563da07366eac306db6847e2c265140c557267d52604f69541bedbc'))
    page=verified('index.html','05679a5b4ea7ddfab13352184901f675711364fa24fc49299ae6aaa0a879f1f8')
    items=[('servis','Yeni servis formu'),('fis','Fiş / fatura yükle'),('teklif','Yeni satış teklifi')]
    files={}
    def icon(key, size):
        name=f'hizli-{key}-{size}.png'
        files[name]=Path(__file__).with_name(name).read_bytes()
        return dict(src=name, sizes=f'{size}x{size}', type='image/png')
    base['shortcuts']=[dict(name=title,url='./?hizli='+key,icons=[icon(key,96)]) for key,title in items]
    saha=dict(base, id='./saha.html', name='Güde Saha',short_name='Güde Saha',
              description='Servis, belge ve satış işlemleri', start_url='./saha.html',
              background_color='#f6f9fb',theme_color='#10554f',icons=[icon('saha',s) for s in (192,512)])
    for name,m in [('manifest.json',base),('saha.json',saha)]:
        files[name]=(json.dumps(m,ensure_ascii=False,indent=2)+'\n').encode()
    files['saha.html']=page.replace('href="manifest.json"','href="saha.json"').replace(
        'Güde Teklif','Güde Saha').replace('icons/Icon-192.png','hizli-saha-192.png').replace(
        'href="favicon.png"','href="hizli-saha-192.png"').encode()
    for name, data in files.items():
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
        if root.name!="2026.12.29.2" or root.is_symlink() or out.name!="main.dart.js":
            raise ValueError("Unexpected target")
        mf=root/"WEB_MANIFEST.json"
        meta=json.loads(mf.read_text())
        meta.update(assets(src.parent,root))
        now=datetime.datetime.now(datetime.timezone.utc).isoformat()
        v=("2026.12.29.2\nchannel: production\nbuilt_at: "+now+"\nsource_commit: "+sys.argv[3]+"\n").encode()
        (root/"WEB_VERSION").write_bytes(v)
        meta.update({"WEB_VERSION":hashlib.sha256(v).hexdigest(),"main.dart.js":digest})
        mf.write_text(json.dumps(meta,indent=2)+"\n")
    out.write_bytes(data)
    print(digest)
