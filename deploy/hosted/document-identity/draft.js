// Uses the application's native Flutter controllers, keys and validators.
function docText(label){
 return A.p(label,null,null,null,null,null,null,null,null,null)
}
function docFold(key,label,children){
 return A.btq(A.b(children,t.p),new A.T("draft_"+key,t.O),null,docText(label))
}
function docGrid(items,cols=2,min=205){
 return new A.cQ(A.b(items, t.p),cols,14,min,null)
}
function docPanel(label,icon,items,hint=null){
 return new A.bO(label,hint,icon,A.b(items,t.p),null,true,null)
}
function docInfo(state,draft){
 const editable=draft.r==="draft",receipt=state.Q==="receipt",nil=null
 const has=key=>state.f.h(0,key).a.a.trim().length>0
 const field=(key,label,number=false)=>{
   const controller=state.f.h(0,key)
   const decoration=state.U3(key,label)
   const validator=number?new A.aYI():new A.aYG({a:key})
   return A.aJ(nil,false,controller,decoration,editable,false,nil,nil,nil,
      new A.T("document_field_"+key,t.O),number?B.bd:nil,nil,1,nil,false,
      nil,nil,nil,nil,false,nil,nil,B.K,B.S,nil,validator)
 }
 const kind=A.fx(B.an9,state.Q,false,B.b86,B.bOn,editable?new A.aYJ(state):nil,nil,nil,t.N)
 const options=A.b([],t.FG)
 for(let m=B.mY.gh5(),it=m.gW(m);it.q();){
   const v=it.gO()
   options.push(new A.bE(v.a,docText(v.b),B.aF,nil,t.Q))
 }
 const category=A.fx(B.an7,state.z,false,options,B.bOj,editable?new A.aYK(state):nil,new A.aYL(state),nil,t.N)
 const note=A.aJ(nil,false,state.f.h(0,"expense_description"),B.aos,editable,false,nil,nil,nil,B.bOk,nil,500,2,nil,false,nil,nil,nil,nil,false,nil,nil,B.K,B.S,nil,nil)
 const currency=A.fx(state.U3("currency","Para birimi"),state.y,false,B.bdg,B.bOm,editable?new A.aYH(state):nil,nil,nil,t.ob)
 const header=docPanel("Belge bilgileri",B.fx,[
  docGrid([kind,category]),B.au,
  docGrid([field("invoice_number",receipt?"Fiş no":"Fatura no"),field("invoice_date","Tarih (GG.AA.YYYY)"),field("invoice_time","Saat")],3,168),B.au,note
 ])
 const seller=[docGrid([field("supplier_name","Satıcı / İşletme"),field("supplier_tax_id","Satıcı VKN / TCKN")]),B.au,
             docGrid([field("supplier_tax_office","Vergi dairesi"),field("supplier_person","Ad soyad / Yetkili")])]
 const buyer=docGrid([field("buyer_name","Alıcı"),field("buyer_tax_id","Alıcı VKN / TCKN"),field("buyer_tax_office","Alıcı vergi dairesi")],3,195)
 if(receipt&&!["buyer_name","buyer_tax_id","buyer_tax_office"].some(has)){
    seller.push(B.aV,docFold("buyer","Alıcı bilgileri (isteğe bağlı)",[B.au,buyer,B.au]))
 }else seller.push(B.au,buyer)
 const amount=[docGrid([field("subtotal","KDV hariç",true),field("vat_total","KDV tutarı",true),
                  field("grand_total","Genel toplam",true),currency],4,150)]
 const extras=[field("discount_total","Belge iskontosu",true),field("withholding_total","KDV tevkifatı",true),field("invoice_usd_rate","USD / TRY kuru",true)]
 if(state.y==="EUR")extras.push(field("invoice_eur_rate","EUR / TRY kuru",true))
 const extraGrid=docGrid(extras,3,172)
 if(["discount_total","withholding_total","invoice_usd_rate","invoice_eur_rate"].some(has))
   amount.push(B.au,extraGrid)
 else amount.push(B.aV,docFold("rates","İskonto, tevkifat ve kur",[B.au,extraGrid,B.au]))
 const invoice=docGrid([field("ettn","ETTN"),field("invoice_type","İşlem tipi"),field("delivery_method","Gönderim şekli")],3,194)
 if(!receipt || ["ettn","invoice_type","delivery_method"].some(has))
   seller.push(B.au,invoice)
 else seller.push(docFold("invoice","Fatura ayrıntıları",[B.au,invoice,B.au]))
 return [header,B.a3,docPanel("Satıcı ve alıcı",B.m2,seller),B.a3,docPanel("Tutarlar",B.xt,amount)]
}
function docLayout(state,draft){
 const preview=A.eY(docFold("source","Belgenin aslını görüntüle",[state.aCc(draft)]),null,null,null)
 const list=A.b([preview,B.a3,...docInfo(state,draft),B.a3,state.axM(draft),B.a3,state.axw()],t.p)
 if(state.w.some(row=>row.b!=null))list.push(B.a3,state.ayf())
 else list.push(B.a3,A.eY(docFold("cost","Stok ve maliyet bilgileri",[state.ayf()]),null,null,null))
 return list
}
