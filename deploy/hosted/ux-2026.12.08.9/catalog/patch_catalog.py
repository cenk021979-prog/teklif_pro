"""Rebuild the hosted catalog's filter card from the verified Flutter web baseline."""
from hashlib import sha256
from pathlib import Path


def _region(text, start, end, digest):
    if text.count(start) != 1 or text.count(end) != 1:
        raise ValueError(f"Unexpected catalog marker: {start}")
    first = text.index(start)
    last = text.index(end, first)
    region = text[first:last]
    if sha256(region.encode()).hexdigest() != digest:
        raise ValueError(f"Hosted catalog widget changed: {start}")
    return region


def patch_catalog(text: str) -> str:
    card = _region(text, "A.acT.prototype={", "A.b0z.prototype={",
                   "229ed247e93a8291e0747c80e24bcfbb7d30927990fb3e8e46e0ebe83b9087cc")
    fields = _region(text, "A.b0C.prototype={", "A.BO.prototype={",
                     "f672756d08b42666a38777842d129ad21ac70b9328df177a1e1587b28b5eb06a")
    # Reuse the deployed search input including its controller, decoration and IME.
    search = card.split("r=A.b([f,B.c7,i,B.bZ,", 1)[1].split(",B.au,B.bI0,", 1)[0]
    search = search.replace('l.dy,k,k,k,"Filtreleri temizle"',
                            'cb(()=>s.fs(B.fP)),k,k,k,"Aramayı temizle"')
    if 'Aramayı temizle' not in search:
        raise ValueError("Search clear handler did not match")

    widget = r'''A.acT.prototype={
u(a){
var l=this,k=null,s=l.c,state=l.ch.a;
const cb=fn=>{const action=new A.b7L(state,k);action.$0=fn;return action};
const update=fn=>cb(()=>state.p(cb(fn)));
const label=value=>A.p(value,k,1,B.aD,k,k,k,k,k,k);
const open=!!state.catalogFilterPanelOpen;
const active=A.b([],t.p);
const chip=(name,value,remove)=>active.push(A.dW(B.ma,k,label(name+": "+value),cb(remove),k));
const types={inventory:"Stoklu Ürün",service:"Hizmet",consumable:"Sarf Malzeme",spare_part:"Yedek Parça"};
const statuses={active:"Sadece aktif",inactive:"Sadece pasif",low_stock:"Kritik stok",tracked:"Stok takibi açık"};
if(l.f!=="all")chip("Ürün türü",types[l.f]||l.f,()=>l.ch.$1("all"));
if(l.w!=="all")chip("Kategori",l.w,()=>l.cx.$1("all"));
if(l.x!=="all")chip("Alt kategori",l.x,()=>l.cy.$1("all"));
if(l.y!=="all")chip("Cihaz tipi",l.y,()=>l.db.$1("all"));
if(l.r!=="all")chip("Durum",statuses[l.r]||l.r,()=>l.CW.$1("all"));
if(l.z!==B.lo)chip("Sıralama",l.z===B.a6c?"Ada göre":l.z===B.a6d?"Servis fiyatı":l.z===B.a6e?"Site fiyatı":"Stok miktarı",()=>l.dx.$1(B.lo));
const toggle=A.dW(B.akD,k,label("Filtreler"+(active.length?" ("+active.length+")":"")),update(()=>{state.catalogFilterPanelOpen=!open}),k);
const summary=A.p(l.e+" / "+l.d+" ürün",k,k,k,k,k,B.nD,k,k,k);
const toolbar=A.b([toggle,summary],t.p);
const children=A.b([__SEARCH__,B.aV,A.bV(B.M,toolbar,B.at,k,B.M,8,4)],t.p);
if(active.length){active.push(A.fU(B.xH,k,B.a4G,update(()=>{state.Q=state.z=state.y=state.w="all";state.as=B.lo;state.catalogStatus("all")}),k));
children.push(B.aV,A.bV(B.M,active,B.at,k,B.M,6,4))}
if(open)children.push(B.a3,A.fc(new A.b0C(l)));
return A.eY(new A.ad(B.b1,A.a3(children,B.P,k,B.r,B.v,0,B.z),k),k,k,k)}}
'''.replace("__SEARCH__", search)

    layout = r'''A.b0C.prototype={
$2(context,constraints){
const card=this.a,controls=A.b([],t.p),gap=12;
const width=constraints.b,columns=width>=780?3:width>=520?2:1;
const fieldWidth=(width-(columns-1)*gap)/columns;
const add=control=>controls.push(A.ax(null,control,B.F,null,null,null,null,null,null,null,null,null,null,fieldWidth));
const text=value=>A.p(value,null,1,B.aD,null,null,null,null,null,null);
function choices(name,current,values,change){
  const items=A.b([],t.FG);
  for(const [value,title] of values)items.push(new A.bE(value,text(title),B.aF,null,t.Q));
  add(new A.BO(name,current,items,change,null,t.FY));
}
function taxonomy(name,current,values,change){
  if(!values.length&&current==="all")return;
  const options=Array.from(new Set([...values,current]));
  choices(name,current,[["all","Tümü"],...options.filter(v=>v!=="all").map(v=>[v,v])],change);
}
choices("Ürün türü",card.f,[["all","Tümü"],["inventory","Stoklu Ürün"],["service","Hizmet"],["consumable","Sarf Malzeme"],["spare_part","Yedek Parça"]],card.ch);
taxonomy("Kategori",card.w,card.Q,card.cx);
taxonomy("Alt kategori",card.x,card.as,card.cy);
taxonomy("Cihaz tipi",card.y,card.at,card.db);
add(new A.BO("Durum",card.r,B.b0G,card.CW,null,t.FY));
add(new A.BO("Sıralama",card.z,B.bkf,card.dx,null,t.Jv));
return A.bV(B.M,controls,B.at,null,B.M,gap,gap)},
$S:49}
'''
    text = text.replace(card, widget).replace(fields, layout)
    wide_prices = "k.push(new A.aD(180,r,A.a3(o.abm(),B.P,r,B.r,B.a8,0,B.z),r))"
    if text.count(wide_prices) != 1:
        raise ValueError("Hosted desktop price column changed")
    return _inactive_catalog(text.replace(wide_prices, wide_prices.replace("B.P", "B.hx")))


def _inactive_catalog(text):
    """Only the catalog screen instantiates a product service that includes inactive rows."""
    def replace(old, new):
        nonlocal text
        if text.count(old) != 1:
            raise ValueError(f"Missing or duplicated inactive catalog anchor: {old[:70]}")
        text = text.replace(old, new)
    # Preserve the default active-only endpoint on all other service instances.
    replace("b4p(a){var s=0,r=A.l(t.Xx),q,p,o,n,m,l,k",
            "b4p(a){var allProducts=this.catalogIncludeInactive===true,s=0,r=A.l(t.Xx),q,p,o,n,m,l,k")
    replace('if(p!=null&&p.length!==0)m.j(0,"search",p)\nl=J\nk=t.j',
            'if(p!=null&&p.length!==0)m.j(0,"search",p)\nif(allProducts)m.j(0,"include_inactive",true)\nl=J\nk=t.j')
    replace("A.Vq.prototype={\na5()", """A.Vq.prototype={
catalogProvider(shared){return this.x==="inactive"?this.inactiveCatalog:shared},
catalogStatus(value){
const state=this,previous=state.x;
state.x=value;
if(previous===value||state.c==null)return;
if(value==="inactive"){
  if(!state.inactiveCatalog){
    const service=new A.FN();service.catalogIncludeInactive=true;
    state.inactiveCatalog=new A.v3(service,A.b([],t._V),$.V());
    const listener=new A.b7L(state,null);
    listener.$0=()=>{if(state.c!=null&&state.x==="inactive")state.c.d9()};
    state.inactiveCatalog.a4(listener);
  }
  state.inactiveCatalog.bg();state.inactiveCatalog.rk(state.r);
}else if(previous==="inactive"){
  const shared=A.a5(state.c,false,t.R);if(shared.f!==state.r)shared.rk(state.r);
}
},
a5()""")
    replace("r.S(s.gabt())\nr.N$=$.V()", "r.S(s.gabt())\nif(s.inactiveCatalog)s.inactiveCatalog.m();\nr.N$=$.V()")
    replace('A.a5(s,!1,t.R).rk("")}else r.f=A.db(B.el,new A.b7M(r,q))',
            'r.catalogProvider(A.a5(s,!1,t.R)).rk("")}else r.f=A.db(B.el,new A.b7M(r,q))')
    replace('if(s!=null)A.a5(s,!1,t.R).rk(this.b)', 'if(s!=null)this.a.catalogProvider(A.a5(s,!1,t.R)).rk(this.b)')
    replace('f=A.a5(a2,!0,t.R),e=h.ayB(f.b)', 'shared=A.a5(a2,!0,t.R),f=h.catalogProvider(shared),e=h.ayB(f.b)')
    replace('$0(){return this.a.x=this.b},\n$S:0}\nA.b85.prototype', '$0(){return this.a.catalogStatus(this.b)},\n$S:0}\nA.b85.prototype')
    replace('s.Q=s.z=s.y=s.x=s.w="all"\ns.as=B.lo','s.Q=s.z=s.y=s.w="all";s.catalogStatus("all")\ns.as=B.lo')
    replace('case 9:s=3\nbreak\ncase 3:return A.j(null,r)}})\nreturn A.k($async$CR,r)',
            'case 9:if(q.c!=null){A.a5(q.c,!1,t.R).bg();if(q.inactiveCatalog){q.inactiveCatalog.bg();q.inactiveCatalog.rk(q.r)}}s=3\nbreak\ncase 3:return A.j(null,r)}})\nreturn A.k($async$CR,r)')
    replace('h=A.a5(f,!1,t.R)\ns=12\nreturn A.d(h.bg(),$async$rP)',
            'h=A.a5(f,!1,t.R)\nif(n.x==="inactive"){h.bg();h=n.inactiveCatalog}\ns=12\nreturn A.d(h.bg(),$async$rP)')
    empty = text.split('}else if(J.ci(f.b)&&h.r.length===0)a1=',1)[1].split('\nelse{r=J.bT(f.b)',1)[0]
    replace('}else if(J.ci(f.b)&&h.r.length===0)a1='+empty+'\nelse{r=J.bT(f.b)', '}else{r=J.bT(f.b)')
    replace('if(r===0)a1.push(new A.acX(h.ga9k(),i,g))',
            'if(r===0&&!h.ga9k())a1.push('+empty+');else if(r===0)a1.push(new A.acX(h.ga9k(),i,g))')
    replace('if(q)B.f.G(r,A.b([B.au,A.dW(B.xH,s,B.a4G,this.d,s)],p))',
            'if(q)B.f.G(r,A.b([B.au,A.dW(B.xH,s,A.p("Aramayı ve filtreleri temizle",s,s,s,s,s,s,s,s,s),this.d,s)],p))')
    # A selected inactive row is visible in management detail/edit only.
    replace('A.v3.prototype={\nbg()', """A.v3.prototype={
managedProduct(id){const active=this.b.find(x=>x.a===id);if(active)return active;
const selected=this.catalogSelectedInactive;return selected&&selected.a===id?selected:null},
bg()""")
    replace('CR(a,b){return this.aIe(a,b)}',
            'CR(a,b){if(b.a===0||b.a===1)A.a5(this.c,!1,t.R).catalogSelectedInactive=a.p3?null:a;return this.aIe(a,b)}')
    replace('aPm(a){return A.cl(J.bL(a.b,new A.b6z(this)))}', 'aPm(a){return a.managedProduct(this.a.c)}')
    replace('n=A.cl(J.bL(o.b,new A.b7h(m)))', 'n=o.managedProduct(m.a.c)')
    replace('case 2:o=d\nn=J.JS(q.b,new A.aEL(a))',
            'case 2:o=d\nif(q.catalogSelectedInactive&&q.catalogSelectedInactive.a===a)q.catalogSelectedInactive=o.p3?null:o;\nn=J.JS(q.b,new A.aEL(a))')
    replace('if(A.amq(o,q.f)){p=q.e', 'if((o.p3||q.a.catalogIncludeInactive)&&A.amq(o,q.f)){p=q.e')
    return text


if __name__ == "__main__":
    import argparse
    parser = argparse.ArgumentParser()
    parser.add_argument("baseline", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    args.output.write_bytes(patch_catalog(args.baseline.read_text("utf-8")).encode())
