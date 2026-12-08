import { createHash } from 'node:crypto';
import { mkdir, readFile, writeFile } from 'node:fs/promises';
import { join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

import { patchCompanyApplications } from './patch-company-applications.mjs';

const sha256 = (content) => createHash('sha256').update(content).digest('hex');

function patchBackend(source, overlay) {
  if (sha256(source) !== overlay.baseSha256) {
    throw new Error('Backend source does not match the hosted release baseline.');
  }

  const chunks = [];
  let cursor = 0;
  for (const { offset, remove, insert } of overlay.edits) {
    if (!Number.isSafeInteger(offset) || !Number.isSafeInteger(remove)
        || offset < cursor || remove < 0 || offset + remove > source.length) {
      throw new Error('Invalid backend overlay byte range.');
    }
    chunks.push(source.subarray(cursor, offset));
    for (const part of insert) {
      if (typeof part === 'string') {
        chunks.push(Buffer.from(part, 'utf8'));
        continue;
      }
      const { from, length } = part;
      if (!Number.isSafeInteger(from) || !Number.isSafeInteger(length)
          || from < 0 || length < 0 || from + length > source.length) {
        throw new Error('Invalid backend overlay copy range.');
      }
      chunks.push(source.subarray(from, from + length));
    }
    cursor = offset + remove;
  }
  chunks.push(source.subarray(cursor));

  const patched = Buffer.concat(chunks);
  if (sha256(patched) !== overlay.resultSha256) {
    throw new Error('Backend overlay did not reproduce the verified release file.');
  }
  return patched;
}

export async function buildRelease({ backend, web, output }) {
  const [backendSource, webSource, backendOverlay, archiveModule] = await Promise.all([
    readFile(backend),
    readFile(web),
    readFile(new URL('production-accounts.overlay.json', import.meta.url), 'utf8'),
    readFile(new URL('company_application_archive.py', import.meta.url)),
  ]);
  const patchedBackend = patchBackend(backendSource, JSON.parse(backendOverlay));
  const patchedWeb = patchCompanyApplications(webSource);
  const backendOutput = join(output, 'backend');
  const webOutput = join(output, 'web');

  await mkdir(output);
  await Promise.all([mkdir(backendOutput), mkdir(webOutput)]);
  await Promise.all([
    writeFile(join(backendOutput, 'production_accounts.py'), patchedBackend),
    writeFile(join(backendOutput, 'company_application_archive.py'), archiveModule),
    writeFile(join(webOutput, 'main.dart.js'), patchedWeb),
  ]);
}

if (typeof process !== 'undefined' && process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const [backend, web, output] = process.argv.slice(2);
  if (process.argv.length !== 5 || !backend || !web || !output) {
    console.error('Usage: node build-release.mjs <production_accounts.py> <main.dart.js> <new-output-directory>');
    process.exitCode = 2;
  } else {
    try {
      await buildRelease({ backend, web, output });
    } catch (error) {
      console.error(error.message);
      process.exitCode = 1;
    }
  }
}
