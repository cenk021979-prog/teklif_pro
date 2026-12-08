import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import { Script } from 'node:vm';
import { installCompanyArchive, patchCompanyApplications } from './patch-company-applications.mjs';

function deferred() {
  let resolve, reject;
  const promise = new Promise((yes, no) => { resolve = yes; reject = no; });
  return { promise, resolve, reject };
}

const flush = () => new Promise(resolve => setImmediate(resolve));
const row = (id, name = 'Örnek Firma') => ({ h: (_, key) => ({ id, company_name: name })[key] });

// The production bridge speaks a small subset of the Dart2JS Future/State API.
// Each test uses a new state and manually settles the dialog, HTTP and GET.
function fixture() {
  const dialog = deferred(), deletion = deferred(), refresh = deferred();
  const messages = [], deletes = [], busy = new Set();
  const A = {
    S0: function () {}, ArchiveCompanyAction: function () {},
    ArchiveCompanyCommitted: function (state, id) { Object.assign(this, { state, id }); },
    aQb: function (_, id) { this.$0 = () => busy.add(id); },
    aQd: function (_, id) { this.$0 = () => busy.delete(id); },
    aQa: function (state, error) { this.$0 = () => { state.e = String(error); }; },
    a6: value => value, aL: value => value,
    fX: (...args) => { messages.push(args); return dialog.promise; },
    h: callback => ((status, value) => {
      try { callback(status, value); } catch (error) { callback(1, error); }
    }),
    l: deferred, j: (value, result) => result.resolve(value),
    k: (resume, result) => { resume(0, null); return result.promise; },
    d: (promise, resume) => promise.then(value => resume(0, value), error => resume(1, error)),
  };
  installCompanyArchive(A, () => ({}), () => ({ nL: path => {
    deletes.push(path);
    return deletion.promise;
  } }));
  const application = row('request-1'), other = row('request-2', 'İkinci Firma');
  const state = Object.assign(new A.S0(), {
    c: {}, d: [application, other], e: null, archivedApplicationIds: new Set(),
    f: { n: (_, id) => busy.has(id) }, p: callback => callback.$0(),
    reloads: 0, BV() { this.reloads++; return refresh.promise; },
  });
  const action = Object.assign(new A.ArchiveCompanyAction(), { state, application });
  return { dialog, deletion, refresh, deletes, messages, busy, state, action, application, other };
}

for (const value of [false, null]) {
  test('cancel or dismiss sends no DELETE (' + value + ')', async () => {
    const f = fixture(), done = f.action.$0();
    const [, cancel, confirm, message] = f.messages[0];
    assert.equal(cancel, 'Vazgeç');
    assert.equal(confirm, 'Sil');
    for (const word of ['Örnek Firma', 'erişimi kapatılacak', 'kayıtları korunacak']) {
      assert.ok(message.includes(word));
    }
    f.dialog.resolve(value);
    await done;
    assert.equal(f.deletes.length, 0);
    assert.equal(f.busy.size, 0);
    assert.equal(f.state.d.length, 2);
  });
}

test('repeated clicks send one DELETE, await refresh and suppress stale results', async () => {
  const f = fixture(), done = f.action.$0();
  await f.action.$0();
  assert.equal(f.messages.length, 1);
  assert.equal(f.deletes.length, 0);
  f.dialog.resolve(true);
  await flush();
  assert.deepEqual(f.deletes, ['/account-requests/request-1']);
  assert.deepEqual(f.state.d, [f.application, f.other]);
  await f.action.$0();
  f.deletion.resolve(null);
  await flush();
  assert.deepEqual(f.state.d, [f.other]);
  assert.equal(f.state.reloads, 1);
  assert.equal(f.busy.size, 1);
  const oldResult = [f.application, f.other];
  f.state.excludeArchivedApplications(oldResult);
  assert.deepEqual(oldResult, [f.other]);
  f.refresh.resolve();
  await done;
  assert.equal(f.busy.size, 0);
  await f.action.$0();
  assert.equal(f.deletes.length, 1);
});

test('server error retains the selected row, displays the error and permits retry', async () => {
  const f = fixture(), done = f.action.$0();
  f.dialog.resolve(true);
  await flush();
  f.deletion.reject(new Error('Arşivleme reddedildi'));
  await done;
  assert.match(f.state.e, /Arşivleme reddedildi/);
  assert.equal(f.state.reloads, 0);
  assert.deepEqual(f.state.d, [f.application, f.other]);
  assert.equal(f.busy.size, 0);
  await f.action.$0();
  assert.equal(f.messages.length, 2);
});

test('refresh failure keeps confirmed removal and surfaces the error', async () => {
  const f = fixture(), done = f.action.$0();
  f.dialog.resolve(true);
  await flush();
  f.deletion.resolve(null);
  await flush();
  f.refresh.reject(new Error('Liste yenilenemedi'));
  await done;
  assert.deepEqual(f.state.d, [f.other]);
  assert.match(f.state.e, /yenilenemedi/);
  assert.equal(f.busy.size, 0);
});

test('unmounting during confirmation sends no request', async () => {
  const f = fixture(), done = f.action.$0();
  f.state.c = null;
  f.dialog.resolve(true);
  await done;
  assert.equal(f.deletes.length, 0);
});

test('generator rejects unreviewed input', () => {
  assert.throws(() => patchCompanyApplications(Buffer.from('unexpected')), /checksum/);
});

const base = process.env.TEKLIFPRO_FRONTEND_FIXTURE;
test('reviewed binary retains the platform gate and existing Wrap, then parses', { skip: !base }, () => {
  const original = readFileSync(base), result = patchCompanyApplications(original);
  assert.equal(patchCompanyApplications(original.toString()), result);
  const sections = result.slice(result.indexOf('A.S0.prototype={'), result.indexOf('A.aQ9.prototype={'));
  assert.match(sections, /new A\.aQg\(e,m\),d\)\)\nf\.push\(A\.bud\(B\.bIy.+new A\.ArchiveCompanyAction\(e,m\),d\)\)\nB\.f\.G\(r,A\.b\(\[l,new A\.n_/);
  assert.match(result, /s\.excludeArchivedApplications\(r\)\ns\.d=r/);
  assert.ok(result.includes('if(e===!0)B.f.G(g,A.b([B.a6u,B.au],h))'));
  assert.ok(result.includes('B.a6u=new A.JW(null)'));
  assert.ok(result.includes('J.e(a.h(0,"can_approve_registrations"),!0)'));
  assert.equal((result.match(/new A\.ArchiveCompanyAction\(e,m\)/g) || []).length, 1);
  new Script(result);
  console.log('Patched main.dart.js SHA-256', createHash('sha256').update(result).digest('hex'));
});

test('full Dart runtime runs the installed callback after bootstrap', { skip: !base, timeout: 3000 }, async () => {
  const result = patchCompanyApplications(readFileSync(base));
  const main = 'var s=A.bqV\nif(typeof dartMainRunner';
  assert.ok(result.includes(main));
  const script = new Script(result.replace(main, 'globalThis.testLib={A,B,t,$};' + main));
  const context = { dartMainRunner() {}, console, setTimeout, queueMicrotask };
  context.self = context;
  script.runInNewContext(context);
  // Keep just the Flutter dialog, HTTP transport and GET refresh synthetic.
  const inspect = new Script(`(function () {
    const {A,t,$} = testLib, state = new A.S0(A.b1(t.N));
    const item = A.af(['id','test-1','company_name','Örnek'], t.N, t.z);
    const action = new A.ArchiveCompanyAction(state, item);
    state.d = A.b([item], t.H7);
    state.p = cb => cb.$0();
    state.c = {};
    let path = null;
    function completed(type, value) {
      const future = A.l(type);
      A.j(value, future);
      return future.a;
    }
    A.fX = () => completed(t.y, true);
    $.aM = () => ({ nL(target) { path = target; return completed(t.z, null); } });
    state.BV = () => completed(t.H, null);
    action.$0();
    return () => ({ registered: action.$C, locked: state.f.n(0,'test-1'), count: state.d.length, path });
  })()`).runInNewContext(context);
  for (let i = 0; i < 30 && inspect().count; i++) {
    await new Promise(resolve => setTimeout(resolve, 5));
  }
  const outcome = inspect();
  assert.equal(outcome.registered, '$0');
  assert.equal(outcome.path, '/account-requests/test-1');
  assert.equal(outcome.count, 0);
  assert.equal(outcome.locked, false);
});
