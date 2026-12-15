from pathlib import Path


def patch_photos(source):
    """Apply the visit PDF changes to the pinned hosted Flutter build."""
    def edit(old, new):
        nonlocal source
        if source.count(old) != 1:
            raise ValueError('Unexpected visit PDF bundle: ' + old[:70])
        source = source.replace(old, new)

    helpers = Path(__file__).with_name('visit_output.js').read_text(encoding='utf-8')
    # Host and Dart share the same document pipeline, including the current
    # organisation's logo, currency, pagination, signatures and footer.
    edit('bU8(a7,a8,a9,b0,b1){', 'bU8(a7,a8,a9,b0,b1,printPhotos){')
    edit('a6=A.btj()\na5.a=null\np=a8.r', 'a6=A.btj()\na5.a=null\na5.printPhotos=printPhotos\np=a8.r')
    edit('return a},\n$S:202}\nA.aPa.prototype=', '''const photos=f.a.printPhotos || []
for(let i=0;i<photos.length;i++){
  if(i%2===0) a.push(new A.Fe(Infinity), A.aPb("Servis Fotoğrafları"))
  const row=photos[i]
  a.push(new A.cx(e,12,e),A.cb(row.label,e,e,e,B.l7,e),new A.cx(e,4,e),
    new A.cx(1/0,302,A.btL(A.aBi(row.bytes),B.ob)))
}
return a},
$S:202}
A.aPa.prototype=''')
    # Reuse the pinned quote print action with the visit's own busy flag,
    # PDF future, file name and state callbacks.
    start = source.index('Dy(){var s=0,r=A.l(t.H)', source.index('A.a7X(a.b)}'))
    print_method = source[start:source.index('abB(a){var s=null',start)]
    for old, new in [('Dy()', 'printVisitPdf()'), ('m.r','m.f'), ('m.gWr()', 'm.gUk()'),
                     ('j=m.e', 'j=m.d'), ('new A.bcr(m)', 'new A.bmn(m)'),
                     ('new A.bct(m)', 'new A.bmo(m)')]:
        if print_method.count(old) != 1:
            raise ValueError('Unexpected print action: ' + old)
        print_method = print_method.replace(old,new)
    edit('A.XM.prototype={\na5(){var s,r=this', helpers + '\nA.XM.prototype={\n' +
         print_method + 'm(){this.printPhotos.dispose();this.an()},\na5(){var s,r=this')
    edit('r.e=s.bg()\nr.d=r.C5()', '''r.e=s.bg()
r.printPhotos=new VisitOutputPhotos(r)
r.d=r.C5()''')
    edit('case 3:o=b\nl=p.a\nn=l.c\nm=l.d\nl=l.e\nq=A.aPc(m,o,p.r,l,n)', '''case 3:o=b
s=4
return A.d(A.fI(p.printPhotos.prepare(),t.D),$async$C5)
case 4:
if(!p.printPhotos.valid() || p.printPhotos.message) throw A.o(A.fa(p.printPhotos.message || "Servis formunu yeniden açın."))
l=p.a
n=l.c
m=l.d
l=l.e
q=A.bU8(m,o,p.r,l,n,p.printPhotos.selected())''')
    edit('m=A.xW(n?B.jh:B.akA,p,B.bKJ,m,o)\ns=t.p\nm=A.bV(B.M,A.b([m,A.dJ(B.xI,p,B.bJb,n?p:q.gaSE(),o)],s),B.at,p,B.M,10,10)', '''const photos=q.printPhotos
const blocked=n || photos.busy || !!photos.message || !photos.valid()
s=t.p
const actions=A.b([],s)
if(photos.rows.length || photos.message || photos.busy){
  const title=photos.busy?"Fotoğraflar yükleniyor…":(photos.rows.length?"Fotoğraflar ("+photos.selected().length+"/"+photos.rows.length+")":"Fotoğraflar")
  actions.push(A.xW(B.GU,p,A.p(title,p,1,B.aD,p,p,p,p,p,p),n||photos.busy?p:photos.callback(()=>photos.choose()),o))
}
actions.push(A.xW(n?B.jh:B.akA,p,B.bKL,blocked?p:m,o),
 A.xW(B.alo,p,B.bJj,blocked?p:photos.callback(()=>q.printVisitPdf()),o),
 A.dJ(B.xI,p,B.bJb,n?p:q.gaSE(),o))
m=A.bV(B.M,actions,B.at,p,B.M,10,10)''')
    edit('B.bQz,q.f?p:new A.bml(q)', 'B.bQz,q.f||photos.busy?p:new A.bml(q)')
    edit('this.axq(),B.fs,A.aE(this.ay2(),1,s)',
         'A.ax(s,A.hm(this.axq(),s,B.ad,s,s,s,B.aM),B.F,s,new A.an(0,1/0,0,Math.max(66,v.G.window.innerHeight*0.42)),s,s,s,s,s,s,s,s,s),B.fs,A.aE(this.ay2(),1,s)')
    edit('return new A.FS(r,this.a.gUk(),null)',
         'return new A.FS(r,this.a.gUk(),new A.T("visit-pdf-"+this.a.printPhotos.revision+"-"+this.a.r,t.O))')
    return source
