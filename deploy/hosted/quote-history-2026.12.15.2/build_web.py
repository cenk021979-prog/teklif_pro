"""Build the quote-list and detail overlay on the pinned hosted Flutter web app."""
import hashlib
from pathlib import Path
import sys

BASE_SHA256 = 'cb97b217a305f337aea975b20364f116de56bec1d4c89ffa3ac9bbdcc6ff6f8e'


def once(source, anchor, replacement):
    if source.count(anchor) != 1:
        raise ValueError(f'Unexpected Flutter anchor {anchor[:70]}')
    return source.replace(anchor, replacement, 1)


def patch(source):
    # The revisions endpoint also includes archived snapshots. Keep those in
    # memory for history without resurrecting them on operational screens.
    source = once(source, 'return A.bCb(a4,b5,l,o,n,k,c6,', 'var quote=A.bCb(a4,b5,l,o,n,k,c6,')
    source = once(source, 'b3!==!1,a6,g,h,b1,q,c,d,a8,e,f)},',
                  '''b3!==!1,a6,g,h,b1,q,c,d,a8,e,f)
quote.activeRevision=d0.h(0,"is_active")!==false
return quote},''')
    # Quote fields in this release: a=id, e=revision number, f=root quote id.
    source = once(source, 'A.v9.prototype={\na13(a){', '''A.v9.prototype={
currentQuotes(){
var latest=new Map(),result=A.b([],t.Cb)
for(var quote of this.b){
if(quote.activeRevision===false)continue
var root=quote.f==null?quote.a:quote.f,previous=latest.get(root)
if(!previous||previous.e<quote.e)latest.set(root,quote)}
for(var quote of this.b){
if(latest.get(quote.f==null?quote.a:quote.f)===quote)result.push(quote)}
return result},
a13(a){''')
    source = once(source, 'return s.length!==0&&B.f.gaz(s).e>a.e}',
                  'return a.activeRevision===false||s.some(function(q){return q.activeRevision!==false&&q.e>a.e})}')
    source = once(source, 'n=this.aQ_(p.b),m=n.length',
                  'current=p.currentQuotes(),n=this.aQ_(current),m=n.length')
    source = once(source, 'else if(J.ci(p.b))r=new A.acx(B.h7,',
                  'else if(current.length===0)r=new A.acx(B.h7,')
    source = once(source, 'new A.bcJ(this,p,n,o)', 'new A.bcJ(this,current,n,o)')
    source = once(source, 'A.bcJ.prototype={\n$2(a,b){var s,r,q,p,o,n,m,l,k,j,i,h,g=this,f=null\nif(b===0){s=g.a\nr=J.bT(g.b.b)',
                  'A.bcJ.prototype={\n$2(a,b){var s,r,q,p,o,n,m,l,k,j,i,h,g=this,f=null\nif(b===0){s=g.a\nr=g.b.length')
    for old, new in (
        ('a3=J.bL(a0.b,new A.aWS(a0)),a4=A.G(a3,a3.$ti.i("v.E"))', 'a4=a0.currentQuotes()'),
        ('a5=J.bL(a.b,new A.aRc(a))\ns=A.G(a5,a5.$ti.i("v.E"))', 's=a.currentQuotes()'),
        ('d=J.bL(f.b,new A.bf6(f)),c=A.G(d,d.$ti.i("v.E"))', 'c=f.currentQuotes()'),
    ):
        source = once(source, old, new)

    # Reuse the existing Flutter history buttons, navigation and money format.
    # The intro may be preceded by a price warning, so capture its position.
    source = once(source, 'if(r){n=A.al(14)\nj=A.c2(B.vR,1)',
                  'var afterQuoteIntro=b3.length\nif(r){n=A.al(14)\nj=A.c2(B.vR,1)')
    source = once(source, 'if(n>1){m=A.b([],p)\nfor(l=s.length,j=b2.a,c=0;c<s.length;s.length===l||(0,A.y)(s),++c){a6=s[c]',
                  'if(n>1){m=A.b([],p)\nfor(j=b2.a,c=s.length-1;c>=0;--c){a6=s[c]')
    source = once(source, r'"R"+a6.e+" \u2022 "+a1', '"R"+a6.e+(a6.activeRevision===false?" (Arşiv)":"")')
    source = once(source, 'A.az(A.b([h,B.c6,A.p(a1,a8,a8,a8,a8,a8,B.cL,a8,a8,a8)],p),B.I,a8,B.r,B.a8,0,a8)',
                  'A.bV(B.M,A.b([h,A.p(a1,a8,a8,a8,a8,a8,B.cL,a8,a8,a8)],p),B.at,a8,B.M,4,8)')
    source = once(source, r'B.f.G(b3,A.b([B.aJ,new A.bO("Revizyon Ge\xe7mi\u015fi ("+n+")",a8,B.ajZ,A.b([A.bV(B.M,m,B.at,a8,B.M,10,10)],p),a8,!0,a8)],p))',
                  'b3.splice(afterQuoteIntro,0,B.aJ,new A.bO("Revizyon Geçmişi ("+n+")",a8,B.ajZ,A.b([A.bV(B.M,m,B.at,a8,B.M,10,10)],p),a8,!0,a8))')
    return once(source, r'Bu kay\u0131t donmu\u015f ticari snapshot olarak korunmaktad\u0131r; d\xfczenleyip de\u011fi\u015fiklik kaydetti\u011finizde mevcut kay\u0131t de\u011fi\u015fmez, R',
                'Değişiklik kaydederseniz R')


if __name__ == '__main__':
    raw = Path(sys.argv[1]).read_bytes()
    if hashlib.sha256(raw).hexdigest() != BASE_SHA256:
        raise ValueError('Expected the 2026.12.15.1 web bundle')
    result = patch(raw.decode('utf-8')).encode('utf-8')
    digest = hashlib.sha256(result).hexdigest()
    manifest = Path(__file__).with_name('candidate.sha256')
    if manifest.exists() and manifest.read_text().split()[0] != digest:
        raise ValueError('Unexpected candidate checksum')
    Path(sys.argv[2]).write_bytes(result)
    print(digest, ' web/main.dart.js')
