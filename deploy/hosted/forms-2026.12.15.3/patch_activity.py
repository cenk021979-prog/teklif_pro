from pathlib import Path


def patch_activity(source):
    helpers = Path(__file__).with_name('activity.js').read_text(encoding='utf8')
    for old, new in [
        ('A.bcG.prototype={', helpers + '\nA.bcG.prototype={'),
        ('m=A.fh(A.b([A.cN(q,q,q,B.am2,', 'm=A.fh(A.b([formActivityButton(a,"quotes"),A.cN(q,q,q,B.am2,'),
        ('n=A.fh(s,s,s,s,"/panel","Panel","Servis Formlar',
         'n=A.fh(o?A.b([formActivityButton(a,"visits")],t.p):s,s,s,s,"/panel","Panel","Servis Formlar'),
        ('case 16:k.axb(l,n.b)', 'case 16:k.axb(l,n.b)\ncountFormOpen(k,"quotes",l.a)'),
        ('if(s!=null&&s.p2<2)return new A.RL(r.a.c,null)',
         'if(s!=null)countFormOpen(r,"visits",s.a)\nif(s!=null&&s.p2<2)return new A.RL(r.a.c,null)'),
    ]:
        if source.count(old) != 1:
            raise ValueError(old)
        source = source.replace(old, new)
    return source
