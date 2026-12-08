'use strict';
const fs = require('node:fs');
const {createHash} = require('node:crypto');
const baseHash='d69472ace39a7df5647da0d5c2faf03f02a073f50912872782697327e7d93096';
const hash=bytes=>createHash('sha256').update(bytes).digest('hex');
const edits=[];
function add(before,after){edits.push([before,after]);}
add("RS:function RS(a,b){this.c=a","RS:function RS(a,b,historyOnly){this.historyOnly=historyOnly===true\nthis.c=a");
add("A.RS.prototype={\nU(){return new A.XR","A.RS.receiptText = function receiptText(row) {\n  const read = key => J.x(row, key);\n  const value = (v, precision=6) => Number.isFinite(Number(v)) ? Number(v).toLocaleString('tr-TR',{useGrouping:false,maximumFractionDigits:precision}) : String(v);\n  const date = v => String(v).replace(/^(\\d{4})-(\\d{2})-(\\d{2})(?:T.*)?$/, '$3.$2.$1');\n  const sources = {invoice:'fatura', TCMB:'TCMB'};\n  const source = k => sources[k] || k;\n  const pieces = [];\n  const number = read('invoice_number'), invoiceDate=read('invoice_date'), supplier=read('supplier');\n  if (number || invoiceDate || supplier) pieces.push([number && 'Fatura '+number, invoiceDate && date(invoiceDate), supplier].filter(Boolean).join(' · '));\n  else if (read('incoming_invoice_id') != null) pieces.push('Fatura #'+read('incoming_invoice_id'));\n  const currency=read('currency'), native=read('net_unit_cost'), usd=read('unit_cost_usd');\n  if (native != null && currency) pieces.push('Net birim alış '+value(native)+' '+currency);\n  if (usd != null) pieces.push('Stok birimi başına '+value(usd)+' USD');\n  for (const [name,field,sourceKey,dateKey] of [['USD/TRY','invoice_usd_rate','rate_source','rate_date'],['EUR/TRY','invoice_eur_rate','eur_rate_source','eur_rate_date']]) {\n    const rate=read(field);\n    if (rate != null) pieces.push(name+' '+value(rate)+[read(sourceKey) && source(read(sourceKey)),read(dateKey) && date(read(dateKey))].filter(Boolean).map((x,i)=>i?' '+x:' · '+x).join(''));\n  }\n  if (usd == null) pieces.push('USD birim maliyeti kayıtlı değil.');\n  return pieces.join(' · ');\n};\nA.RS.prototype={\nU(){return new A.XR");
add("q=a.p2\nif(B.k.E(q==null?\"\":q).length!==0)B.f.G(n,A.b([B.aJ,new A.bO(","var receiptViewer=A.a5(a0,!0,t.d).b\nif(receiptViewer&&(B.f.n(receiptViewer.r,\"admin\")||B.f.n(receiptViewer.r,\"accounting\")))B.f.G(n,A.b([B.aJ,new A.RS(a.a,new A.T(\"product_purchases_\"+A.m(a.a),t.O),true)],r))\nq=a.p2\nif(B.k.E(q==null?\"\":q).length!==0)B.f.G(n,A.b([B.aJ,new A.bO(");
add("return A.d($.aM().dK(\"/pricing/products/\"+o.a.c,t.z),$async$oJ)","if(o.a.historyOnly){o.historyLoading=true\nreturn A.d($.aM().dK(\"/pricing/products/\"+o.a.c+\"/purchases?limit=25\"+(o.historyCursor==null?\"\":\"&before_id=\"+encodeURIComponent(o.historyCursor)),t.z),$async$oJ)}\nreturn A.d($.aM().dK(\"/pricing/products/\"+o.a.c,t.z),$async$oJ)");
add("Eh(){var s=0,r=A.l(t.H),q,p=2,o=[],n=[],m=this,l,k,j,i,h,g","Eh(){if(this.a.historyOnly){if(!this.historyLoading)return this.oJ();return}\nvar s=0,r=A.l(t.H),q,p=2,o=[],n=[],m=this,l,k,j,i,h,g");
add("u(a){var s=this,r=null,q=s.e,p=t.p,o=A.b([],p),n=q==null\nif(!n)o.push","u(a){var s=this,r=null,q=s.e,p=t.p,o=A.b([],p),n=q==null\nif(s.a.historyOnly){\n  const title='Faturalı stok girişleri';\n  const label=text=>A.p(text,r,r,r,r,r,r,r,r,r);\n  if(s.historyRows && s.historyRows.length) {\n    for(const row of s.historyRows){\n      const amount=J.x(row,'quantity'), reversal=J.x(row,'kind')==='purchase_reversal';\n      const description=(reversal?'Ters kayıt':'Stok girişi')+' · Miktar '+String(amount)+'\\n'+A.RS.receiptText(row);\n      o.push(label(description));\n    }\n  } else if(q!=null) o.push(label('Faturalı stok girişi bulunmuyor.'));\n  if(s.f!=null) o.push(label(s.f));\n  if(s.historyCursor!=null || s.f!=null) o.push(A.c3(label(s.f!=null?'Tekrar dene':'Daha eski girişleri göster'),r,r,r,r,s.gaWq(),r,r));\n  if(q==null && s.f==null) o.push(label('Stok girişleri yükleniyor…'));\n  return new A.bO(title,r,B.pi,o,r,!0,r);\n}\nif(!n)o.push");
add("s.e=r\nr=r.h(0,\"official_list_usd\")","s.e=r\nif(s.a.historyOnly){s.historyLoading=false;s.f=null;s.historyRows=(s.historyRows||[]).concat(r.h(0,\"movements\")||[]);s.historyCursor=r.h(0,\"next_before_id\");return}\nr=r.h(0,\"official_list_usd\")");
add("A.bnn.prototype={\n$0(){return this.a.f=A.cc(this.b)}","A.bnn.prototype={\n$0(){this.a.historyLoading=false;return this.a.f=A.cc(this.b)}");
add("b.push(A.p(o+\": \"+n+m+k+j,e,e,e,e,e,e,e,e,e))}s=a.d","b.push(A.p(o+\": \"+n+m+k+j+\"\\n\"+A.RS.receiptText(l),e,e,e,e,e,e,e,e,e))}s=a.d");
add("B.qG=s([B.bvS,B.bvN,B.bw7,B.bva,B.bvR,B.bvC],t.Wy)","B.qG=s([B.bvS,B.bvN,B.bw7,B.bva,B.bvR,B.bvC,new A.ae(\"invoice_eur_rate\",\"Faturadaki EUR/TRY kuru (varsa)\")],t.Wy)");
add("for(s=0;s<6;++s){r=B.qG[s].a\nl.j(0,r,A.jf(k.h(0,r).a.a))}","for(s=0;s<B.qG.length;++s){r=B.qG[s].a\nl.j(0,r,r===\"invoice_eur_rate\"&&p.y!==\"EUR\"?null:A.jf(k.h(0,r).a.a))}");
add("for(q=0;q<6;++q){p=B.qG[q]\nn=p.a\nm.push","for(q=0;q<B.qG.length;++q){p=B.qG[q]\nn=p.a\nif(n===\"invoice_eur_rate\"&&i.y!==\"EUR\")continue\nm.push");
add("Bo\\u015fsa maliyet \\xd7 2 kullan\\u0131l\\u0131r.","USD liste fiyatını yönetici belirler. Diğer para birimleri ürün kartında düzenlenir.");
add("Tedarik\\xe7i liste fiyat\\u0131 (USD, varsa)","Onaylı liste fiyatı (USD)");
add("+\" \\xb7 Son kullan\\u0131c\\u0131 \"+A.m(J.x(p.h(q,\"retail\"),\"min_usd\"))+\"\\u2013\"+A.m(J.x(p.h(q,\"retail\"),\"max_usd\"))+\" \\xb7 Bayi \"+A.m(J.x(p.h(q,\"dealer\"),\"min_usd\"))+\"\\u2013\"+A.m(J.x(p.h(q,\"dealer\"),\"max_usd\"))","");
add("Maliyet: iskonto sonras\\u0131 net TL / miktar / stok \\xe7arpan\\u0131 / faturadaki USD kuru. D\\xfczenledikten sonra tasla\\u011f\\u0131 kaydedin.","USD birim alış maliyeti, iskonto sonrası net tutar, stok miktarı ve belge kuruyla hesaplanır.");
add("A.af([\"customer_id\",f],t.N,j),j),$async$II)","A.af([\"customer_id\",f,\"preserve_native_list\",\"true\",\"quote_usd_rate\",\"\"+n.gyC(),\"quote_eur_rate\",\"\"+(n.k4==null?0:n.k4.c)],t.N,j),j),$async$II)");
add("A.baT.prototype={\n$0(){var s,r,q=this,p=A.de","A.baT.prototype={\n$0(){if(J.x(this.b.a,\"preserve_native_list\")===!0)return;var s,r,q=this,p=A.de");
function build(source){
 if(hash(source)!==baseHash)throw Error('Unexpected source version');
 let text=source.toString('utf8');
 for(const [find,replacement] of edits){
    const index=text.indexOf(find);
    if(index<0 || text.indexOf(find,index+find.length)>=0)throw Error('Expected one occurrence: '+find.slice(0,95));
    text=text.slice(0,index)+replacement+text.slice(index+find.length);
 }
 return Buffer.from(text,'utf8');
}
module.exports={build,baseHash};
if(require.main===module){
 const [, ,input,output]=process.argv;
 if(!input||!output)throw Error('Usage: node build-receipt-ui.cjs input.js output.js');
 const bytes=build(fs.readFileSync(input));
 fs.writeFileSync(output,bytes);
 console.log(hash(bytes));
}
