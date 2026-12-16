"""Build the production Flutter web overlay against the exact .16.2 bundle."""
from pathlib import Path
from hashlib import sha256
import sys
from excel import customer_export

here = Path(__file__).resolve().parent
base, out = map(Path, sys.argv[1:])
data = (base / 'main.dart.js').read_bytes()
if sha256(data).hexdigest() != '47710c71c1e824e8cd685289d009cc8c8c27a6919834db32553924cbaa6681a8':
    raise ValueError('Expected production 2026.12.16.2')
s = data.decode()

def once(old, new):
    global s
    if s.count(old) != 1:
        raise ValueError(old[:64])
    s = s.replace(old, new)

def between(left, right, new):
    start = s.index(left)
    end = s.index(right, start)
    once(s[start:end], new)

def module(name):
    return (here / name).read_text(encoding='utf8').strip()

once("A.Vw.prototype={", "A.Vw.prototype={\n"+module("sales.js"))
once("m(){var s,r=this,q=r.r,p=q.N$=$.V()\nq.M$=0\nq=r.y\nq.N$=p\nq.M$=0\nq=r.Q",
     "m(){this.salesClear();var s,r=this,q=r.r,p=q.N$=$.V()\nq.M$=0\nq=r.y\nq.N$=p\nq.M$=0\nq=r.Q")
# Keep the existing authenticated Dart API and the same customer/rate parameters.
once("if(s.cx!=null&&b.k3)s.II(a,b)", "")
once("case 0:h=a.e\ng=h.a.a\nf=n.cx", "case 0:f=n.cx")
between("case 7:m=d\nj=!0\nif(n.c!=null)if(B.f.n(n.ch,a))", "case 3:s=2\nbreak\ncase 6:case 1:return A.j(q,r)\ncase 2:return A.i(o.at(-1),r)}})\nreturn A.k($async$II",
        "case 7:p=2\nn.salesComplete(a,d)\ns=6\nbreak\ncase 4:p=3\no.pop()\nn.salesComplete(a,null)\ns=6\nbreak\n")
once('B.f.ec(p.ch,a).m()\np.p(new A.bbF())',
     'p.salesClear();p.salesUndo={removed:B.f.ec(p.ch,a),index:a};p.salesNote="Kalem silindi"\np.p(new A.bbF())')
once("n=A.b([],q)\nfor(l=new A.mt(k,j)",'''n=A.b([],q)
if(a6.salesNote){
 const notice=A.b([A.p(a6.salesNote,a7,a7,a7,a7,a7,B.bEN,a7,a7,a7)],t.p)
 if(a6.salesUndo)notice.push(A.c3(A.p("Geri al",a7,a7,a7,a7,a7,a7,a7,a7,a7),a7,a7,a7,a7,Object.assign(new A.bbF(),{$0(){a6.salesRestore()}}),a7,a7))
 n.push(A.bV(B.M,notice,B.dV,a7,B.M,10,4))
}
for(l=new A.mt(k,j)''')
between("A.bbo.prototype={", "A.bbF.prototype=", "A.bbo.prototype={\n$0(){this.a.salesBulk(this.b)},\n$S:0}\n")
between('B.bHI=new A.D("', '",null,', 'B.bHI=new A.D("Yalnızca stoklu ürünlerin iskontosu değişir. İşçilik, yazılım, nakliye ve serbest satırları Detay bölümünden elle düzenleyin.')
once("A.al(16),q=A.c2(B.cb,1)\nreturn A.ax(s,A.fc(new A.bce(this)),B.F,s,s,new A.au(B.bQ,s,q,r,s,s,B.O),s,s,s,s,B.agA",
     "A.al(10),q=A.c2(B.cb,1)\nreturn A.ax(s,A.fc(new A.bce(this)),B.F,s,s,new A.au(B.bQ,s,q,r,s,s,B.O),s,s,s,s,B.lV")
for validator in ["bbX", "bc_"]:
    once("B.l4,B.S,s,new A."+validator+"()", "B.l4,B.S,B.B4,new A."+validator+"()")
between("e=A.al(999)\nd=d&&j.r>0\ns=i.c", "f=t.p\ne=A.b([],f)\nif(j.Q", "d=d&&j.r>0\n")
between("if(k>=860){\nk=A.az(A.b([A.aE(j.a5g()", "},\n$S:95}\nA.bca.prototype", module("row.js"))
once('new A.RO(n,new A.T("web_customer_kind_"+A.m(n),t.O))',
     'Object.assign(new A.RO(n,new A.T("web_customer_kind_"+A.m(n),t.O)),{salesOwner:a6})')
once('if(n.c!=null)n.p(new A.bni(n,a))', '''if(n.c!=null){
 n.p(new A.bni(n,a))
 const editor=n.a.salesOwner
 if(editor?.c){editor.salesRanges?.clear();editor.p(new A.bbF())}
}''')
# Discount tags already appear on each affected editor row.
once('l.push(""+(g+1)+". kalem iskonto: %"+h.a9(d!=null&&isFinite(d)?d:0))',
     'if(!l.includes("Satır iskontosu var"))l.push("Satır iskontosu var")')
s = customer_export(s)
out.mkdir(parents=True, exist_ok=True)
file = out / 'main.dart.js'
if file.resolve() == (base / 'main.dart.js').resolve():
    raise ValueError("Use a separate output directory")
file.write_bytes(s.encode())
print(sha256(file.read_bytes()).hexdigest(), ' web/main.dart.js')