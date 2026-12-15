"""Apply the edit-form Save As changes to the pinned hosted Flutter build."""
from pathlib import Path


def patch_copy(source: str) -> str:
    def replace(before: str, after: str):
        nonlocal source
        if source.count(before) != 1:
            raise ValueError('Unexpected service form build: ' + before[:65])
        source = source.replace(before, after)

    # Both v2 buttons already use the create-only aTI(true) path.
    replace('B.bIa=new A.D("Yeni Servis Olarak Kaydet",',
            r'B.bIa=new A.D("Farkl\u0131 Kaydet",')
    replace('B.bIR=new A.D("Yeni Servis",', r'B.bIR=new A.D("Farkl\u0131 Kaydet",')
    # Use two full-width rows on narrow phones, preserving both touch targets.
    replace('o=A.aE(A.dW(B.xM,B.a5t,B.bIR,p?m:new A.bgB(q),m),1,m)\n'
            'r.push(A.az(A.b([o,B.c6,A.aE(A.dJ(B.m7,B.a5s,B.l9,p?m:new A.bgC(q),m),1,m)],s),B.I,m,B.r,B.v,0,m))',
            'o=A.dW(B.xM,B.a5t,B.bIR,p?m:new A.bgB(q),m)\n'
            'var tpUpdateBtn=A.dJ(B.m7,B.a5s,B.l9,p?m:new A.bgC(q),m)\n'
            'if(b.b<380)r.push(o,B.aV,tpUpdateBtn)\n'
            'else r.push(A.az(A.b([A.aE(o,1,m),B.c6,A.aE(tpUpdateBtn,1,m)],s),B.I,m,B.r,B.v,0,m))')
    # Keep the source untouched even when there are uncommitted photo changes.
    replace(r'Bekleyen foto\u011fraf de\u011fi\u015fikliklerini \xf6nce mevcut servise kaydedin. Yeni servis formuna foto\u011fraflar kopyalanmaz.',
            r'Foto\u011fraflar kopyalanmaz. Farkl\u0131 kaydetmek i\u00e7in bekleyen foto\u011fraf de\u011fi\u015fikliklerini geri al\u0131n.')
    # v1 has a separate legacy calculator. Reuse its validated editable fields
    # and preserve the ordinary update callback's arity.
    replace('Mk(){var s=0,r=A.l(t.H),q,p=2,o=[],n=[],m=this,l,k,j,i,h,g,f,e,d,c\nvar $async$Mk=',
            'Mk(){return this.tpSubmitVisit(!1)},\n'
            'tpSubmitVisit(asNew){var s=0,r=A.l(t.H),q,p=2,o=[],n=[],m=this,l,k,j,i,h,g,f,e,d,c\nvar $async$Mk=')
    replace('if(h!=null)i.j(0,"actual_date",h.he())\ni.j(0,"status",m.ax)',
            'if(!asNew&&h!=null)i.j(0,"actual_date",h.he())\ni.j(0,"status",asNew?"scheduled":m.ax)')
    replace('return A.d(k.b3(m.a.c,l),$async$Mk)',
            'return A.d(asNew?k.c_(l):k.b3(m.a.c,l),$async$Mk)')
    replace('j=e==null?m.a.c:e\nh=j==null?"/visits":"/visits/"+A.m(j)',
            'j=e==null&&!asNew?m.a.c:e\nh=j==null?"/visits":"/visits/"+A.m(j)')
    replace('q=r?b:c.gaWf()\nif(r)p=B.nv',
            'q=r?b:c.gaWf()\n'
            'if(c.a.c!=null)o.push(A.dW(B.xM,B.a5t,B.bIa,r?b:new A.bgG({oD:function(copy){return c.tpSubmitVisit(copy)}}),b),B.aV)\n'
            'if(r)p=B.nv')
    return source


if __name__ == '__main__':
    import sys
    Path('main.patched.js').write_text(
        patch_copy(Path(sys.argv[1]).read_text(encoding='utf-8')),
        encoding='utf-8', newline='\n')
