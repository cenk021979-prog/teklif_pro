// Keep all three shortcuts within the new visit's customer card.
function visitFormActions(context){
 const nil=null
 const plan=Object.assign(new A.bhY(context),{
  $0:()=>A.h1(context,"/service-requests/new?from=visit",t.X)
 })
 return new A.cQ(A.b([
  staffAction("service"),
  A.dW(B.am2,new A.T("service_form_compare_visits",t.O),
   A.p("Fiyat Karşılaştırma",nil,nil,nil,nil,nil,nil,nil,nil,nil),serviceCompareAction(context),nil),
  A.dW(B.GN,new A.T("service_form_plan",t.O),B.Bk,plan,nil)
 ],t.p),3,8,195,nil)
}
function visitPlanStack(context,widget){
 if(!widget.fromVisit)return false
 const router=A.aP(context).c
 return router!==$ && router.iE()
}
