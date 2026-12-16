// Flutter widgets and controllers from the existing editor, shared on narrow screens.
const editor=j.at.a, product=j.d.find(p=>p.a===i.w)
const fields=j.azo(i,j.at), wide=k>=880, manual=!product
const row=xs=>A.az(A.b(xs,t.p),B.I,l,B.r,B.v,0,l)
const col=xs=>A.a3(A.b(xs,t.p),B.aE,l,B.r,B.a8,0,B.z)
const flex=(child,weight=1)=>A.aE(child,weight,l)
const box=(width,child)=>new A.aD(width,l,child,l)
const text=(v,style=B.bEN,align=B.l4)=>A.p(v,l,l,l,l,l,style,align,l,l)
const button=(label,fn)=>A.c3(text(label,l,B.K),l,l,l,l,Object.assign(new A.bbF(),{$0:fn}),l,l)
const rate=A.nd(i.f.a.a,0), vat=A.nd(i.r.a.a,0)
const details=i.salesDetails??j.x
const open=details||(!manual&&!i.b.a.a.trim())||A.bHi().$1(i.f.a.a)!=null||(j.w&&A.wB(i.r.a.a,2,100,!1)!=null)
const more=button(open?"Kapat":"Detay",()=>{i.salesDetails=!open;j.at.$0()})
const show=button(i.showImage===false?"Görsel gizli":"Görsel açık",()=>{i.showImage=i.showImage===false;j.at.$0()})
const summary=[text("Tutar: "+j.f.a9(A.de(B.o.a6(A.nd(i.c.a.a,1)*i.gAu(),4)))+" "+i.x)]
if(i.d.a.a&&i.d.a.a.toLowerCase()!=="adet")summary.push(text(i.c.a.a+" "+i.d.a.a,l))
if(rate)summary.push(text("Net "+j.f.a9(i.gAu())+" · %"+i.f.a.a,l))
if(j.w&&vat!==20)summary.push(text("KDV %"+i.r.a.a,l))
if(d&&i.x!=="TRY")summary.push(text(j.f.a9(A.de(B.o.a6(A.nd(i.c.a.a,1)*i.gAu()*j.r,4)))+" ₺",l))
const lines=[]
const lookup=j.d.length?j.a5g():g
if(wide){
 lines.push(row([flex(lookup,4),B.bT,box(94,fields[0]),B.bT,box(146,fields[4]),B.bT,
    flex(col(summary),2),B.bT,box(112,show),box(78,more)]))
}else{
 lines.push(lookup,B.a3)
 if(k>=245)lines.push(row([flex(fields[0],2),B.bT,flex(fields[4],3)]))
 else lines.push(fields[0],B.a3,fields[4])
 if(k>=355)lines.push(row([flex(col(summary)),show,more]))
 else lines.push(col(summary),row([flex(show),flex(more)]))
}
if(j.d.length&&manual)lines.push(B.a3,g)
if(!manual&&!open&&i.b.a.a!==product.gam4())lines.push(text(i.b.a.a,l,B.K))
const warning=editor.salesRange(i,product)
if(warning)lines.push(text(warning,warning.includes("sınırın")?B.bDB:B.bEN,B.K))
if(open){
 lines.push(B.a3)
 if(wide){
   lines.push(row([flex(h),B.bT,flex(manual?fields[2]:g,2),B.bT,n]),B.a3)
   const price=[flex(r),B.bT,flex(q,2)]
   if(!manual)price.push(B.bT,flex(fields[2]))
   if(j.w)price.push(B.bT,flex(fields[6]))
   lines.push(row(price))
 }else{
   if(!manual)lines.push(g,B.a3)
   lines.push(h,B.a3,fields[2],B.a3,r,B.a3,q)
   if(j.w)lines.push(B.a3,fields[6])
   lines.push(k>=240?n:A.bV(B.M,e,B.dV,l,B.M,4,4))
 }
}
return col(lines)