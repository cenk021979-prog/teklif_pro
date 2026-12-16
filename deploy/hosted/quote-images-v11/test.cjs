// Run the complete v10 browser regression with a hidden duplicate, plus a
// hidden embedded-only row. Preserve the baseline runner and its assertions.
const path = require("node:path");
const fs = require("node:fs");
const suite = path.join(__dirname, "../quote-intro-2026.12.16.1/test.cjs");
let source = fs.readFileSync(suite, "utf8").replaceAll("\r\n","\n");
function patch(anchor, replacement) {
  if (source.split(anchor).length !== 2) throw Error(anchor);
  source = source.replace(anchor, () => replacement);
}
patch("const asset=", `
testQuote.items[1].show_image=false;
testQuote.items.push({...first,product_code:'MAKIM-T250-ECO',show_image:false});
const asset=`);
patch("quote-print-data-v10.js","quote-print-data-v11.js");
patch("const original=await viewer",`
assert.equal(await modal.locator('img').count(),2,'hidden catalogue and embedded photos absent');
const original=await viewer`);

patch("assert.equal(await selection(),'0,1,3');\\nawait change(3,0,false);".replace('\\n','\n'),`
assert.equal(await selection(),'0,3');
assert(await page.evaluate(()=>{
 const d=window.__lastData;
 if(d.intro.rows[1].image)return false;
 const settings=window.teklifIntro.read(d);
 settings.rows.forEach(r=>{r.on=r.photo=true});
 const doc=window.teklifIntro.materialize(d,settings,d.productImages);
 return !!doc.rows[0].image&&!doc.rows[1].image&&!doc.rows.at(-1).image;
}));
await change(2,2);
await page.waitForFunction(()=>window.__testRenders.at(-1).at(-1)==='0,1,3');
assert(await page.evaluate(()=>!!window.__lastData.intro.rows[1].image));
console.log('PASS hidden defaults, repeated SKU, embedded fallback, explicit restore');
await change(3,0,false);`);
const runner = path.join(process.cwd(), 'run-image-tests.cjs');
fs.writeFileSync(runner, source, {flag:'wx'});
require(runner);
