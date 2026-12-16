// Bound to the quote editor State. No amounts or UI state are added to the payload.
salesEligible(row,product){
 if(!product || product.c!=="inventory" || !product.k3 || !(A.nd(row.e.a.a,0)>0))return false
 const words=[product.d,product.b,product.f,product.r,row.a.a.a,row.b.a.a,row.d.a.a]
   .join(" ").toLowerCase().replace(/ı/g,"i").normalize("NFD").replace(/[\u0300-\u036f]/g,"")
 return !/(?:^|[^a-z])(?:iscili[kğ]|montaj|devreye alma|kurulum|nakliye|ulasim|tasima|kargo|hizmet|servis|yazilim|abonelik|lisans|bulut|egitim|bakim|labor|software|licen[cs]e|shipping|freight|service|installation)/.test(words)
},
salesClear(){
 const old=this.salesUndo
 if(old?.removed)old.removed.m()
 this.salesUndo=null
 this.salesNote=""
},
salesBulk(rate){
 const catalog=new Map(A.a5(this.c,!1,t.R).b.map(p=>[p.a,p]))
 const changes=[],after=this.ox(rate)
 for(const row of this.ch){
   if(!this.salesEligible(row,catalog.get(row.w)))continue
   if(A.nd(row.f.a.a,-1)===rate)continue
   changes.push({row,sku:row.w,before:row.f.a.a,after})
   row.f.saD(after)
 }
 if(changes.length){
   this.salesClear()
   this.salesUndo={changes}
 }
 this.salesNote=changes.length+" ürün güncellendi · "+(this.ch.length-changes.length)+" kalem değişmedi"
},
salesRestore(){
 const action=this.salesUndo
 if(!action)return
 if(action.removed)this.ch.splice(Math.min(action.index,this.ch.length),0,action.removed)
 else for(const {row,sku,before,after} of action.changes){
   if(this.ch.includes(row)&&row.w===sku&&row.f.a.a===after)row.f.saD(before)
 }
 this.salesUndo=null
 this.salesNote=""
 this.p(new A.bbF())
},
salesRange(row,product){
 if(!product?.k3||product.c!=="inventory"||this.cx==null)return ""
 const key=JSON.stringify([this.cx,product.a,this.gyC(),this.k4?.c??0])
 const ranges=this.salesRanges??=new Map()
 let range=ranges.get(key)
 if(!range || Date.now()>range.until){
   range={key,until:Date.now()+60000,waiting:true}
   ranges.set(key,range)
   const queue=this.salesQueue??=[]
   queue.push({product,range})
   queueMicrotask(()=>this.salesDrain())
 }
 if(range.waiting)return "Fiyat sınırı kontrol ediliyor…"
 const usd=this.gyC(), fx=this.aRy(row)
 if(range.min==null||!(range.min>=0)||!Number.isFinite(+range.min)||
   (row.x!=="USD"&&!(fx>0&&usd>0)))return "Fiyat sınırı kayıtta denetlenecek"
 const net=row.gAu()*(row.x==="USD"?1:fx/usd)
 const low=net+1e-7<+range.min
 const high=+range.max>0&&net-1e-7>+range.max
 if(!low&&!high)return ""
 const admin=A.a5(this.c,!1,t.d).b?.r?.includes("admin")
 const caption=low?"Alt sınırın altında":"Üst sınırın üzerinde"
 const amount=Number(low?range.min:range.max).toLocaleString("tr-TR",{minimumFractionDigits:2,maximumFractionDigits:4})
 return caption+" · Sınır "+amount+" USD · "+(admin?"Yönetici uyarıyla kaydedebilir":"Satış fiyatını kontrol edin")
},
salesDrain(){
 if(!this.c)return
 this.salesActive??=0
 while(this.salesQueue.length && this.salesActive<4){
   const {product,range}=this.salesQueue.shift()
   if(this.salesRanges.get(range.key)!==range)continue
   if(range.key!==JSON.stringify([this.cx,product.a,this.gyC(),this.k4?.c??0])){this.salesRanges.delete(range.key);continue}
   this.salesActive++
   this.II(range,product)
 }
},
salesComplete(range,response){
 this.salesActive--
 range.waiting=false
 if(response?.a && typeof response.a.h==="function"){
   range.min=J.x(response.a,"min_usd")
   range.max=J.x(response.a,"max_usd")
 }
 if(this.c){
   this.salesDrain()
   if(!this.salesRebuild)this.salesRebuild=setTimeout(()=>{
     this.salesRebuild=null
     if(this.c)this.p(new A.bbF())
   },35)
 }
},