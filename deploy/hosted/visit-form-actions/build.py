"""Hosted Flutter UI overlay on the verified 2026.12.28.4 bundle."""
from pathlib import Path
import hashlib,sys,json,datetime

def build(data):
    if hashlib.sha256(data).hexdigest()!="74296d221d34f0d759f0e866b1278199dcf31eff0617b57f71adc8111750b0de":
        raise ValueError("Different hosted bundle")
    s=data.decode()
    def change(a,b):
        nonlocal s
        if s.count(a)!=1:raise ValueError(a)
        s=s.replace(a,b)
    home='''o.push(staffAction("service"),B.au)
o.push(A.dW(B.am2,new A.T("service_home_compare_visits",t.O),A.p("Fiyat Karşılaştırma",d,d,d,d,d,d,d,d,d),serviceCompareAction(a1),d))
o.push(B.au)
o.push(A.dW(B.GN,d,B.Bk,new A.bhY(a1),d))
'''
    change(home,'')
    anchor='function staffAction(department){'
    change(anchor,Path(__file__).with_name('actions.js').read_text(encoding='utf8')+'\n'+anchor)
    change('department+"_home_document_upload"', 'department==="service"?"service_form_document_upload":department+"_home_document_upload"')
    search='A.bt5(i,k,k,new A.bgO(l,a1),new A.bgP(l),h)'
    change(search,search+',...(l.a.c==null?[visitFormActions(a1)]:[])')
    # Only the shortcut pushes the planned request on top of a live form.
    change('A.bpq.prototype={\n$2(a,b){return B.bua}',
           'A.bpq.prototype={\n$2(a,b){return b.b.gpl().h(0,"from")==="visit"?Object.assign(new A.Fv(null,null),{fromVisit:true}):B.bua}')
    change('m.Fr$=!0\nA.aP(j).b0("/service-requests",null)',
           'm.Fr$=!0\nif(visitPlanStack(j,m.a))A.aP(j).bn(null);else A.aP(j).b0("/service-requests",null)')
    change(r'j.gahf(),i,"/service-requests","Planl\u0131 Servisler",h)',
           r'j.gahf(),i,"/service-requests",visitPlanStack(a,j.a)?"":"Planl\u0131 Servisler",h)')
    return s.encode()


if __name__=="__main__":
    src,out=map(Path,sys.argv[1:3])
    if src.resolve()==out.resolve():
        raise ValueError("Write to an inactive release")
    data=build(src.read_bytes())
    digest=hashlib.sha256(data).hexdigest()
    if len(sys.argv)==4:
        root=out.parent
        if root.name!="2026.12.29.1" or root.is_symlink() or out.name!="main.dart.js":
            raise ValueError("Unexpected target")
        mf=root/"WEB_MANIFEST.json"
        meta=json.loads(mf.read_text())
        now=datetime.datetime.now(datetime.timezone.utc).isoformat()
        v=("2026.12.29.1\nchannel: production\nbuilt_at: "+now+"\nsource_commit: "+sys.argv[3]+"\n").encode()
        (root/"WEB_VERSION").write_bytes(v)
        meta.update({"WEB_VERSION":hashlib.sha256(v).hexdigest(),"main.dart.js":digest})
        mf.write_text(json.dumps(meta,indent=2)+"\n")
    out.write_bytes(data)
    print(digest)
