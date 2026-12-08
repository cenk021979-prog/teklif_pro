'use strict';

const assert = require('node:assert/strict');
const { spawn } = require('node:child_process');
const { mkdtemp, readFile, rm } = require('node:fs/promises');
const { createServer } = require('node:http');
const { tmpdir } = require('node:os');
const path = require('node:path');
const { Script } = require('node:vm');
const { build } = require('./build-web-bridge.cjs');

const report = {
  totals: [{ currency: 'TRY', document_total: '25.50', advance_issued: '100.00', advance_settled: '0.00', advance_balance: '100.00' }],
  documents: [
    { id: 5, date: '2026-12-01', supplier: '<script>malicious()</script>', number: 'F-1', document_kind: 'receipt', currency: 'TRY', amount: '25.50', open_amount: '25.50' },
    { id: 6, date: '2026-12-01', entry_type: 'reversal', currency: 'TRY', amount: '-4', open_amount: '0' },
  ],
  advances: [{ id: 7, date: '2026-12-01', recipient: 'Örnek', currency: 'TRY', amount: '100.00', settled: '0', balance: '100.00' }],
};

const fixture = `<script>
sessionStorage.setItem("gude_session_token", "local-mock");
document.addEventListener("DOMContentLoaded", () => {
  const report = document.querySelector("#report");
  const advance = document.querySelector("#advance");
  let submitted = false;
  const observer = new MutationObserver(() => {
    if (!report.querySelector("table") || submitted) return;
    submitted = true;
    report.querySelector('[aria-label="5 numaralı kaydı mahsup için seç"]').click();
    document.body.dataset.selected = document.querySelector("[name=document_id]").value;
    advance.elements.recipient.value = "Örnek kişi";
    advance.elements.amount.value = "22,50";
    advance.elements.date.value = "2026-11-11";
    advance.requestSubmit();
  });
  observer.observe(report, { childList: true });
  setTimeout(() => {
    document.body.dataset.layout = JSON.stringify([document.documentElement.scrollWidth, document.documentElement.clientWidth]);
  }, 500);
});
</script>`;

async function browserRun(binary, directory, url) {
  const args = [
    '--headless=new', '--disable-gpu', '--disable-gpu-sandbox', '--no-sandbox',
    '--no-first-run', '--disable-extensions', '--disable-background-networking',
    '--window-size=360,740', '--force-device-scale-factor=1.4', '--virtual-time-budget=4000', '--dump-dom',
    '--user-data-dir=' + directory, url,
  ];
  const child = spawn(binary, args, { windowsHide: true });
  let html = '';
  let errors = '';
  child.stdout.on('data', data => { html += data; });
  child.stderr.on('data', data => { errors += data; });
  const timeout = setTimeout(() => child.kill(), 20000);
  try {
    assert.equal(await new Promise((ok, fail) => child.once('error', fail).once('close', ok)), 0, errors);
  } finally {
    clearTimeout(timeout);
  }
  return html;
}

async function main([bundlePath, browserPath]) {
  assert(bundlePath && browserPath, 'Usage: node test-web.cjs original-main.dart.js chromium-executable');
  const original = await readFile(bundlePath);
  const bundle = build(original).toString('utf8');
  new Script(bundle);
  assert.throws(() => build(Buffer.from(bundle)), /original/);
  const constructor = bundle.match(/aQZ:function (aQZ\(a,openExpenses\)\{[^}]+\}),/)[1];
  const callback = bundle.match(/A\.aQZ\.prototype=\{\s*\$0\(\)\{([^\n]+)\},\s*\$S:0/)[1];
  const destinations = [];
  new Script(`function ${constructor}; aQZ.prototype={$0(){${callback}}}; new aQZ("context").$0(); new aQZ("context",true).$0();`)
    .runInNewContext({
      self: { location: { assign: value => destinations.push(value) } },
      A: { h1: (_, value) => destinations.push(value) },
      t: { X: null },
    });
  assert.deepEqual(destinations, ['/documents', '/giderler.html']);

  const assets = {
    '/giderler.html': ['text/html; charset=utf-8', (await readFile(path.join(__dirname, 'giderler.html'), 'utf8')).replace('<head>', '<head>' + fixture)],
    '/giderler.css': ['text/css', await readFile(path.join(__dirname, 'giderler.css'))],
    '/giderler.js': ['text/javascript; charset=utf-8', await readFile(path.join(__dirname, 'giderler.js'))],
  };
  const requests = [];
  const server = createServer(async (req, res) => {
    const pathname = req.url.split('?')[0];
    if (assets[pathname]) {
      res.setHeader('content-type', assets[pathname][0]);
      res.end(assets[pathname][1]);
      return;
    }
    if (pathname.startsWith('/api/') && req.headers.authorization === 'Bearer local-mock') {
      let payload = '';
      for await (const chunk of req) payload += chunk;
      requests.push([req.url, payload]);
      res.setHeader('content-type', 'application/json');
      res.end(JSON.stringify(pathname.endsWith('/auth/me') ? { roles: ['accounting'] } : report));
      return;
    }
    res.writeHead(404).end();
  });
  const directory = await mkdtemp(path.join(tmpdir(), 'teklif-gider-ui-'));
  try {
    await new Promise((ok, fail) => server.listen(0, '127.0.0.1', ok).once('error', fail));
    const html = await browserRun(browserPath, directory, 'http://127.0.0.1:' + server.address().port + '/giderler.html');
    assert.match(html, /data-selected="5"/);
    assert.match(html, /Avans kaydedildi\./);
    assert.match(html, /Ters kayıt/);
    assert.match(html, /&lt;script&gt;malicious\(\)&lt;\/script&gt;/);
    const layout = html.match(/data-layout="\[(\d+),(\d+)\]"/);
    assert(layout, 'No viewport measurements from browser.');
    assert.equal(layout[1], layout[2], 'Page scrolls horizontally.');
    const [, payload] = requests.find(([url]) => url.endsWith('/cash-advances'));
    const posted = JSON.parse(payload);
    assert.match(posted.idempotency_key, /^[0-9a-f-]{36}$/);
    delete posted.idempotency_key;
    assert.deepEqual(posted, { recipient: 'Örnek kişi', currency: 'TRY', date: '2026-11-11', amount: '22.50' });
    assert(requests.some(([url]) => url.endsWith('/monthly-expenses?month=2026-11')));
    console.log('Web bridge, Chromium report, mock advance POST and refresh passed. Viewport ' + layout[2] + 'px.');
  } finally {
    server.close();
    await rm(directory, { recursive: true, force: true }).catch(() => {});
  }
}

module.exports = { main };
if (require.main === module) main(process.argv.slice(2)).catch(error => {
  console.error(error);
  process.exitCode = 1;
});
