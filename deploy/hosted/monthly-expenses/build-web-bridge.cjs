'use strict';

const { createHash } = require('node:crypto');
const { readFileSync, writeFileSync } = require('node:fs');
const { resolve } = require('node:path');

const expectedHash = '516623bf4f6fe4940f57e434eb7f1fda0f57d19196a4c83aa03e5e3b8e172168';
const digest = bytes => createHash('sha256').update(bytes).digest('hex');

function build(source) {
  if (digest(source) !== expectedHash) throw new Error('Expected the original 2026.12.08.5 web bundle.');
  const edits = [
    [
      'aQZ:function aQZ(a){this.a=a},',
      'aQZ:function aQZ(a,openExpenses){this.a=a;this.openExpenses=openExpenses===true},',
    ],
    [
      'A.dW(B.pq,B.bNV,B.bKs,new A.aQZ(a1),f)',
      'A.dW(B.pq,B.bNV,B.bKs,new A.aQZ(a1),f),A.dW(B.pq,B.bNV,A.p("Ayl\\u0131k Giderler",f,f,f,f,f,f,f,f,f),new A.aQZ(a1,true),f)',
    ],
    [
      '$0(){return A.h1(this.a,"/documents",t.X)},',
      '$0(){if(this.openExpenses){self.location.assign("/giderler.html");return}return A.h1(this.a,"/documents",t.X)},',
    ],
  ];
  let bundle = source.toString('utf8');
  for (const [before, after] of edits) {
    const index = bundle.indexOf(before);
    if (index < 0 || bundle.indexOf(before, index + before.length) !== -1) {
      throw new Error('Expected a single web bundle insertion point: ' + before);
    }
    bundle = bundle.slice(0, index) + after + bundle.slice(index + before.length);
  }
  return Buffer.from(bundle, 'utf8');
}

module.exports = { build, digest };
if (require.main === module) {
  const [, , source, destination] = process.argv;
  if (!source || !destination || resolve(source) === resolve(destination)) {
    throw new Error('Usage: node build-web-bridge.cjs original.js output.js');
  }
  const bytes = build(readFileSync(source));
  writeFileSync(destination, bytes);
  console.log(digest(bytes));
}
