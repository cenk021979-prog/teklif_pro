"""Hosted Flutter UI overlay on the verified 2026.12.28.3 bundle."""
from pathlib import Path
import hashlib,sys,json,datetime

def build(data):
    if hashlib.sha256(data).hexdigest()!="0208887685f8bd3ebe63b8dfb3ece284755723b826a5819d39abb90a7c94b096":
        raise ValueError("Different hosted bundle")
    s=data.decode()
    def change(a,b):
        nonlocal s
        if s.count(a)!=1:raise ValueError(a)
        s=s.replace(a,b)
    def block(start,end,new):
        a=s.index(start)
        b=s.index(end,a)
        change(s[a:b],new)
    change("function staffAction(department){",Path(__file__).with_name("draft.js").read_text(encoding="utf8")+"\nfunction staffAction(department){")
    change("B.bvX,B.bvW,B.bvv],t.Wy)",'B.bvX,B.bvW,B.bvv,new A.ae("supplier_tax_office","Vergi dairesi"),new A.ae("supplier_person","Ad soyad"),new A.ae("buyer_tax_office","Alıcı vergi dairesi")],t.Wy)')
    change("s<10;++s){r=B.yX[s].a","s<B.yX.length;++s){r=B.yX[s].a")
    block("s=A.b([n.aCc(l),B.a3,n.axE(l)],k)","r=l.w\nif((r==null?",'s=docLayout(n,l)\n')
    block("axE(a){var s,r,q,p,o,n,m,l,k,j,i=this","axM(a){var s,r,q=this","")
    change('if(s==null)s="Fatura y\\xf6n\\xfc belirsiz"', 'if(this.Q==="receipt")s=j.h(0,"direction")==="purchase"?"Alış fişi":"Taraf bilgilerini kontrol edin";else if(s==null)s="Fatura yönü belirsiz"')
    change('new A.D("Faturay\\u0131 yeniden oku",','new A.D("Belgeyi yeniden oku",')
    change('k=A.fA(m,A.fi(s,820),n.e,new A.aZD(n))','k=A.fA(m,A.fi(s,940),n.e,new A.aZD(n))')
    change('return new A.ad(B.jU,A.a3(A.b([k,new A.cQ(s,6,16,90,o),A.az(n,B.I,o,B.r,B.v,0,o)],l),B.I,o,B.r,B.v,0,B.z),o)',
           '''const fields=[s[0],s[1],s[2],s[4],s[7],s[5]]
const discounts=docGrid([s[3],s[6]],2,125)
const details=b.x.a.a||b.y.a.a?discounts:docFold("discount_"+a,"Satır iskontosu",[B.au,discounts,B.au])
const bottom=b.b==null?A.az(n,B.I,o,B.r,B.v,0,o):A.a3(A.b([A.az(A.b(n.slice(0,3),l),B.I,o,B.r,B.v,0,o),A.bV(B.M,A.b(n.slice(3),l),B.at,o,B.M,8,8)],l),B.I,o,B.r,B.v,0,B.z)
return new A.ad(B.jU,A.a3(A.b([k,B.au,docGrid(fields,3,150),B.aV,details,bottom],l),B.I,o,B.r,B.v,0,B.z),o)''')
    change('n.$3$number(b.w,"Tutar",!0)','n.$3$number(b.w,"Net tutar",!0)')
    change('k=A.b([A.aE(n.$3$key(b.c,"A\\xe7\\u0131klama",m+"_description")','k=A.b([A.aE(n.$3$key(b.c,"Ürün / hizmet",m+"_description")')
    # Archive list: promote draft type and total; group metadata into two short lines.
    change('o=A.p(o+(n==null?"":" \\xb7 "+n),f,f,f,f,f,f,f,f,f)\\nn=A.b([],a0)'.replace('\\n','\n'),
           '''let draftRow=p.z==="draft"
o=A.p((draftRow?(p.r==="receipt"?"Fiş · ":"Fatura · "):"")+o+(n==null?"":" · "+n),f,f,f,f,f,f,f,f,f)
n=A.b([],a0)''')
    change('if(m!=null)n.push(m)\nm=p.z\nl=B.YU.h(0,m)','if(m!=null&&!draftRow)n.push(m)\nm=p.z\nl=B.YU.h(0,m)')
    change('n.push(B.k.E(k+" "+m))}m=p.c','if(draftRow)n.unshift(B.k.E(k+" "+m));else n.push(B.k.E(k+" "+m))}m=p.c')
    change('n.push(a2+": "+d.a9(p.ch.iR()))','if(!draftRow||p.d==null)n.push(a2+": "+d.a9(p.ch.iR()))')
    return s.encode()


if __name__=="__main__":
    src,out=map(Path,sys.argv[1:3])
    if src.resolve()==out.resolve():
        raise ValueError("Write to an inactive release")
    data=build(src.read_bytes())
    digest=hashlib.sha256(data).hexdigest()
    if len(sys.argv)==4:
        root=out.parent
        if root.name!="2026.12.28.4" or root.is_symlink() or out.name!="main.dart.js":
            raise ValueError("Unexpected target")
        mf=root/"WEB_MANIFEST.json"
        meta=json.loads(mf.read_text())
        now=datetime.datetime.now(datetime.timezone.utc).isoformat()
        v=("2026.12.28.4\nchannel: production\nbuilt_at: "+now+"\nsource_commit: "+sys.argv[3]+"\n").encode()
        (root/"WEB_VERSION").write_bytes(v)
        meta.update({"WEB_VERSION":hashlib.sha256(v).hexdigest(),"main.dart.js":digest})
        mf.write_text(json.dumps(meta,indent=2)+"\n")
    out.write_bytes(data)
    print(digest)
