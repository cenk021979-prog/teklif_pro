// Synthetic service form smoke. Exercise handlers from the compiled bundle in
// memory. Disable Flutter startup and replace only provider, views and scheduler.
const assert = require('node:assert/strict')
const js=require('node:fs').readFileSync(process.argv[2]||'main.patched.js','utf8')
globalThis.self=globalThis
const {A,B,t}=new Function('return '+js.replace('var s=A.bqV\nif(typeof dartMainRunner','return {A,B,t};var s=A.bqV\nif(typeof dartMainRunner').replace('convertToFastObject($);(function(a){if(typeof document','convertToFastObject($);return {A,B,t};(function(a){if(typeof document'))()
const field=(text='')=>({a:{a:text}})
const form={gY:()=>({dl:()=>true})}
const dt={he:()=> '2026-10-05T10:00:00Z'}
const context={T:()=>({f:{b6:message=>{throw Error(message)}}})}
let calls,route,photos
const provider={
 c_(body){calls.push(['POST',body]);this.e={a:77}},
 b3(id,body){calls.push(['PUT '+id,body]);this.e={a:id}}
}
A.a5=()=>provider
A.aP=()=>({b0:path=>route=path})
A.h=f=>f
A.k=f=>f(0,null)
A.d=(val,fn)=>fn(0,val)
A.j=x=>x
A.l=()=>({})
A.i=x=>{throw x}
A.dF=x=>x
const bodyGet=(body,name)=>body.h(0,name)
const start=s=>{
 calls=[]; route=null; photos=[]
 s.c=context; s.p=action=>action.$0()
 s.t7=id=>{photos.push(id);return 0}
 return s
}
const form2=()=>{
 const row=new A.m4(9,'Adaptör','ABC','TRY',150,5,'adet',true,field('3'))
 const s=start(new A.WL(form,field('Yeni işlem'),field('200'),field('10'),field('5'),null,A.b([row],t.Nn),A.b([],t.Nn),field()))
 s.a=new A.AH(42,null,null)
 s.id=8;s.k2={a:42,service_request_id:16,status:'invoiced'}
 s.Q.push({gNe:()=>false})
 return s
}
const form1=()=>{
 const row={a:field('ABC'),b:field('Adaptör'),gpk:()=>3,gHe:()=>5}
 const s=start(new A.XL(form,field('Şikayet'),field('Yeni işlem'),field('Personel'),field('25'),field('20'),A.b([row],t.Nn)))
 s.a={c:42}; s.Q=8; s.as=dt; s.at=dt; s.ax='completed'; s.db={c:45,d:dt,e:'TCMB'}
 return s
}
for(const asNew of [true,false])for(const version of [1,2]){
 const s=version===1?form1():form2()
 if(version===1){
   const stmt=js.match(/if\(c\.a\.c!=null\)o.push\(A\.dW\(B\.xM,B\.a5t,.*tpSubmitVisit.*\)/)[0]
   const btn=new Function('A','B','c','r','b','o',stmt+';return o[0]')(A,B,s,false,null,[])
   if(asNew)btn.c.$0()
   else s.Mk()
 }else {
   if(asNew)new A.bgG(s).$0()
   else new A.bgE(s).$0()
 }
 assert.equal(calls.length,1)
 const [method,body]=calls[0]
 assert.equal(method,asNew?'POST':'PUT 42')
 assert.equal(route,asNew?'/visits/77':'/visits/42')
 assert.equal(bodyGet(body,'technician_notes'),'Yeni işlem')
 assert.equal(bodyGet(body,'customer_id'),8)
 assert.equal(bodyGet(bodyGet(body,'items')[0],'quantity'),3)
 if(asNew){
   for(const name of ['id','service_code','service_request_id','actual_date','invoice_id','signature','photos','follow_up'])assert.equal(bodyGet(body,name),null,name)
   assert.deepEqual(photos,[])
   assert.equal(bodyGet(body,'status'),version===1?'scheduled':'completed')
   assert.equal(bodyGet(body,'pricing_version'),version===1?null:2)
   assert.equal(s.a.c,42)
 }else if(version===1)assert.equal(bodyGet(body,'actual_date'),dt.he())
 else assert.deepEqual(photos,[42])
 console.log('v'+version,method,route,'OK')
}
for(const width of [280,360,420,900]){
 const s=form2()
 assert.equal(B.bIR.c,'Farklı Kaydet')
 assert.equal(B.bIa.c,'Farklı Kaydet')
 const bar=new A.bgF(s,B.bIR,B.l9,A.dW(B.xM,B.a5t,B.bIa,new A.bgG(s),null))
 const built=bar.$2(null,{b:width})
 assert.ok(built)
 const copyButton=width<380?built.c.at(-3):width<640?built.c.at(-1).c[0].b:built.c[2]
 assert.equal(copyButton.a,B.a5t)
 copyButton.c.$0()
 assert.equal(calls[0][0],'POST')
 console.log(width+'dp copy OK')
}
