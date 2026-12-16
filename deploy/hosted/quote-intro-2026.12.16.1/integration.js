function materialize(data,s,images){
 if(!s?.enabled||!data.author?.is_gude_workspace)return null;
 const client=(data.customer?.company_name||data.quote.customer_company_name||'').slice(0,105);
 const format=(t,r)=>t.replace(/\{firma\}|\{adet\}/g,k=>k==='{firma}'?client:(r?.qty||''));
 const rows=s.rows.filter(r=>r.on).map(r=>{
   const hide=data.productImages?.[r.i]&&!images[r.i];
   return {name:r.name,qty:r.qty,text:format(r.text,r).slice(0,310),href:cleanUrl(r.href),
     image:!r.photo||hide?null:(pictures[r.asset]||images[r.i]||null)};
 });
 let ad=null;
 if(s.pick){
  const a=s.ads[s.pick]||message(s.pick);
  ad={...a,href:cleanUrl(a.href)||'mailto:bilgi@gudeteknoloji.com?subject='+encodeURIComponent(a.name+' hakkında bilgi talebi')};
 }
 return {client,code:data.quote.quote_code||'',title:s.title,intro:format(s.intro).slice(0,550),layout:s.layout,rows,ad};
}
window.teklifIntro={read:readSettings,editor,materialize};