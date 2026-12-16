const assert=require('node:assert/strict');
const fs=require('node:fs'),path=require('node:path'),vm=require('node:vm');
const A={nd:Number,a5:()=>({b:{r:['sales']}})};
const editor=vm.runInNewContext('({'+fs.readFileSync(path.join(__dirname,'sales.js'),'utf8')+'})',{A,t:{},queueMicrotask});
const ctrl=value=>({a:{a:value}});
const row={a:ctrl('KD'),b:ctrl('Kamera'),d:ctrl('Adet'),e:ctrl('99'),gAu(){return +this.e.a.a}};
const product={a:1,c:'inventory',b:'Kamera',k3:true};
assert.ok(editor.salesEligible(row,product));
for(const b of ['YAZILIM','İŞÇİLİK','Yıllık lisans','Kargo','Nakliye','Montaj','Eğitim','DEVREYE ALMA'])
  assert.ok(!editor.salesEligible(row,{...product,b}),b);
assert.ok(!editor.salesEligible(row,null));
assert.ok(!editor.salesEligible(row,{...product,c:'service'}));
assert.ok(!editor.salesEligible(row,{...product,k3:false}));
let calls=0;
Object.assign(editor,{cx:12,c:{},k4:{c:50},gyC:()=>40,aRy:r=>r.x==='EUR'?50:1,
 II(range){calls++;Object.assign(range,{min:'100',max:'150',waiting:false});this.salesActive--}});
(async()=>{
 for(let i=0;i<20;i++)editor.salesRange(row,product);
 await Promise.resolve();assert.equal(calls,1);
 for(const [x,equal] of [['USD',100],['TRY',4000],['EUR',80]]){
  row.x=x;
  row.e=ctrl(equal);assert.equal(editor.salesRange(row,product),'');
  row.e=ctrl(equal-.01);assert.match(editor.salesRange(row,product),/Alt sınırın altında/);
  row.e=ctrl(equal*2);assert.match(editor.salesRange(row,product),/Üst sınırın üzerinde/);
 }
 editor.cx++;editor.salesRange(row,product);await Promise.resolve();assert.equal(calls,2);
 editor.k4.c++;editor.salesRange(row,product);await Promise.resolve();assert.equal(calls,3);
 console.log('PASS protected lines, currency thresholds, repeated SKU, customer and exchange rate changes');
})().catch(e=>{console.error(e);process.exitCode=1});