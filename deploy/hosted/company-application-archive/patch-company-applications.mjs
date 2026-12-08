import { createHash } from 'node:crypto';
import { readFileSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

export const supportedFrontendSha256 =
  'da8f7cf979babff552f1c359e0e213ccb75804d9b3392398949e41590d756964';

// This bridge runs inside the reviewed Dart2JS bundle. A is the Flutter/Dart
// library, t is its type table, and $.aM() is the application's API client.
// Keep all new behavior on the account-requests widget and its own callbacks.
export function installCompanyArchive(A, getTypes, getClient) {
  A.ArchiveCompanyCommitted.prototype = {
    $0() {
      const state = this.state;
      state.archivedApplicationIds.add(this.id);
      state.excludeArchivedApplications(state.d);
    },
    $S: 0
  };

  A.S0.prototype.excludeArchivedApplications = function (items) {
    if (!items || this.archivedApplicationIds.size === 0) return;
    for (let i = items.length - 1; i >= 0; i--) {
      if (this.archivedApplicationIds.has(items[i].h(0, "id"))) items.splice(i, 1);
    }
  };

  A.ArchiveCompanyAction.prototype = {
    $0() {
      // Dart fills its types and singletons after installing widget prototypes.
      const t = getTypes();
      const state = this.state;
      const application = this.application;
      const id = application.h(0, "id");
      const future = A.l(t.H);
      let phase = "confirm";

      // Use Flutter's own Future, await, setState, dialog and error adapters.
      // Results from a dismissed dialog are false and only true may send DELETE.
      const resume = A.h(function (error, result) {
        if (error === 1) {
          if (state.c != null) state.p(new A.aQa(state, A.a6(result)));
          phase = "unlock";
        }
        switch (phase) {
          case "confirm": {
            if (state.c == null || state.f.n(0, id) || state.archivedApplicationIds.has(id)) {
              return A.j(null, future);
            }
            state.p(new A.aQb(state, id));
            phase = "delete";
            const company = A.aL(application.h(0, "company_name"));
            const message = company + " listeden kaldırılacak ve firma kullanıcılarının erişimi kapatılacak. Firmanın mevcut kayıtları korunacak.";
            return A.d(A.fX(state.c, "Vazgeç", "Sil", message, "Firmayı arşivle?"), resume);
          }
          case "delete":
            if (result === true && state.c != null) {
              phase = "refresh";
              return A.d(getClient().nL("/account-requests/" + encodeURIComponent(id), t.z), resume);
            }
            break;
          case "refresh":
            if (state.c != null) {
              state.p(new A.ArchiveCompanyCommitted(state, id));
              phase = "unlock";
              return A.d(state.BV(), resume);
            }
            break;
        }
        if (state.c != null) state.p(new A.aQd(state, id));
        return A.j(null, future);
      });
      return A.k(resume, future);
    },
    $S: 0
  };
}

function replaceOnce(source, anchor, value) {
  const index = source.indexOf(anchor);
  if (index === -1 || source.indexOf(anchor, index + anchor.length) !== -1) {
    throw Error('Missing or ambiguous account-requests bundle anchor');
  }
  return source.slice(0, index) + value + source.slice(index + anchor.length);
}

export function patchCompanyApplications(input) {
  if (createHash('sha256').update(input).digest('hex') !== supportedFrontendSha256) {
    throw Error('Unsupported Teklif Pro frontend checksum');
  }
  let source = input.toString();
  const stateConstructor = 'S0:function S0(a){var _=this\n_.e=_.d=null';
  source = replaceOnce(source, stateConstructor,
    'ArchiveCompanyAction:function ArchiveCompanyAction(state,application){this.state=state;this.application=application},\n' +
    'ArchiveCompanyCommitted:function ArchiveCompanyCommitted(state,id){this.state=state;this.id=id},\n' +
    stateConstructor + '\n_.archivedApplicationIds=new Set()');
  const closureClasses = 'A.aQd,A.aQf,A.aQg,A.aQw';
  source = replaceOnce(source, closureClasses,
    'A.aQd,A.aQf,A.aQg,A.ArchiveCompanyAction,A.ArchiveCompanyCommitted,A.aQw');
  const install = installCompanyArchive.toString().replaceAll('\r\n', '\n');
  source = replaceOnce(source, 'A.aQ9.prototype={',
    ';(' + install + ')(A,()=>t,()=>$.aM());\nA.aQ9.prototype={');
  const loadedList = 's.d=r\ns.e=null},\n$S:0}\nA.aQ8.prototype=';
  source = replaceOnce(source, loadedList, 's.excludeArchivedApplications(r)\n' + loadedList);

  // Append to the existing Wrap immediately after the conditional block button.
  // Reuse Flutter's outlined button and the bundle's existing "Sil" text.
  const blockButton = 'f.push(A.bud(B.bK7,o.n(0,m.h(0,"id"))?d:new A.aQg(e,m),d))';
  source = replaceOnce(source, blockButton, blockButton + '\n' +
    'f.push(A.bud(B.bIy,o.n(0,m.h(0,"id"))?d:new A.ArchiveCompanyAction(e,m),d))');
  return source;
}

if (typeof process !== 'undefined' && process.argv[1] &&
    pathToFileURL(resolve(process.argv[1])).href === import.meta.url) {
  const [input, output] = process.argv.slice(2);
  if (!input || !output || resolve(input) === resolve(output)) {
    throw Error('Usage: node patch-company-applications.mjs <original main.dart.js> <new main.dart.js>');
  }
  writeFileSync(output, patchCompanyApplications(readFileSync(input)));
}
