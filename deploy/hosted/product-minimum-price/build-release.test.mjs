import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { readFile } from 'node:fs/promises';
import { test } from 'node:test';
import { patchPricing } from './build-release.mjs';

const sha256 = (content) => createHash('sha256').update(content).digest('hex');
const source = Buffer.from('ürün\nfiyat\n');
const expected = Buffer.from('ürün\nasgari fiyat\n');
const overlay = {
  baseSha256: sha256(source),
  resultSha256: sha256(expected),
  edits: [{ offset: Buffer.byteLength('ürün\n'), remove: 0, insert: 'asgari ' }],
};

test('overlay applies UTF-8 byte offsets and preserves the remaining source', () => {
  assert.deepEqual(patchPricing(source, overlay), expected);
});

test('overlay rejects a changed baseline', () => {
  assert.throws(() => patchPricing(Buffer.from('değişti'), overlay), /baseline/);
});

test('overlay rejects overlapping and out-of-bounds edit ranges', () => {
  for (const edits of [
    [{ offset: 3, remove: 2, insert: '' }, { offset: 4, remove: 0, insert: '' }],
    [{ offset: source.length, remove: 1, insert: '' }],
  ]) {
    assert.throws(() => patchPricing(source, { ...overlay, edits }), /byte range/);
  }
});

test('overlay rejects a result that differs from the verified file', () => {
  assert.throws(() => patchPricing(source, { ...overlay, edits: [] }), /verified release/);
});

const fixture = process.env.TEKLIFPRO_PRICING_FIXTURE;
test('release overlay reproduces the verified hosted pricing file', { skip: !fixture }, async () => {
  const source = await readFile(fixture);
  const overlay = JSON.parse(await readFile(new URL('web-pricing.overlay.json', import.meta.url), 'utf8'));
  assert.equal(sha256(patchPricing(source, overlay)), overlay.resultSha256);
});
