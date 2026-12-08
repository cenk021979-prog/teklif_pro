import { createHash } from 'node:crypto';
import { readFile, writeFile } from 'node:fs/promises';
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

const overlayFile = new URL('web-pricing.overlay.json', import.meta.url);
const sha256 = (content) => createHash('sha256').update(content).digest('hex');

export function patchPricing(source, { baseSha256, resultSha256, edits }) {
  if (sha256(source) !== baseSha256) {
    throw new Error('Pricing source does not match the hosted release baseline.');
  }

  const chunks = [];
  let cursor = 0;
  for (const { offset, remove, insert } of edits) {
    if (!Number.isSafeInteger(offset) || !Number.isSafeInteger(remove) ||
        offset < cursor || remove < 0 || offset + remove > source.length) {
      throw new Error('Invalid pricing overlay byte range.');
    }
    chunks.push(source.subarray(cursor, offset), Buffer.from(insert, 'utf8'));
    cursor = offset + remove;
  }
  chunks.push(source.subarray(cursor));

  const result = Buffer.concat(chunks);
  if (sha256(result) !== resultSha256) {
    throw new Error('Pricing overlay did not reproduce the verified release file.');
  }
  return result;
}

export async function buildRelease(sourceFile, outputFile) {
  const [source, overlay] = await Promise.all([
    readFile(sourceFile),
    readFile(overlayFile, 'utf8'),
  ]);
  const result = patchPricing(source, JSON.parse(overlay));
  await writeFile(outputFile, result, { flag: 'wx' });
}

if (typeof process !== 'undefined' && process.argv[1] &&
    pathToFileURL(resolve(process.argv[1])).href === import.meta.url) {
  const [source, output] = process.argv.slice(2);
  if (process.argv.length !== 4 || !source || !output) {
    console.error('Usage: node build-release.mjs <original web_pricing.py> <new web_pricing.py>');
    process.exitCode = 2;
  } else {
    try {
      await buildRelease(source, output);
    } catch (error) {
      console.error(error.message);
      process.exitCode = 1;
    }
  }
}
