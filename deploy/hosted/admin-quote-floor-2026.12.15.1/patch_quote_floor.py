"""Reproduce the hosted .9 quote warning changes from the verified web bundle."""

import argparse
import hashlib
from pathlib import Path


BASE_SHA256 = "87a0f41c0feb93a954196b10a6907eb68242a4c1a4519286fe5630b236bb7934"
RESULT_SHA256 = "cb97b217a305f337aea975b20364f116de56bec1d4c89ffa3ac9bbdcc6ff6f8e"


def replace_once(source, old, new):
    if source.count(old) != 1:
        raise ValueError(f"Expected one compiled widget anchor {old[:75]!r}")
    return source.replace(old, new, 1)


def patch_quote_floor(source):
    # Keep warnings on the result of the specific successful write. The list
    # and revision responses intentionally keep their established contracts.
    for endpoint, response_var, callback in [
        ('er("/quotes/",a,t.z)', 'c', 'c_'),
        ('jm("/quotes/"+a,b,t.z)', 'd', 'b3'),
    ]:
        anchor = f'return A.d($.aM().{endpoint},$async${callback})\ncase 3:q=p.P_({response_var}.a)'
        source = replace_once(source, anchor, anchor + f'''
var warnings=J.x({response_var}.a,"pricing_warnings")
if(Array.isArray(warnings))q.savedPricingWarnings=warnings.filter(function(line){{return typeof line==="string"&&line.trim().length>0}})''')

    # Hand the warning to the detail page state. The form navigates here upon
    # success and the detail page reloads its revisions straight away. Holding
    # the warning in this page keeps it visible across that reload and confines
    # it to this visit, without storing pricing information in browser history.
    anchor = 'if(r){n=A.al(14)\nj=A.c2(B.vR,1)\nB.f.G(b3,A.b([B.au,A.ax('
    panel = '''var justSaved=b0.e
if(justSaved!=null&&justSaved.a===b2.a&&justSaved.savedPricingWarnings!=null){
a7.savedWarningQuoteId=b2.a
a7.savedPricingWarnings=justSaved.savedPricingWarnings
justSaved.savedPricingWarnings=null}
if(a7.savedWarningQuoteId===b2.a&&a7.savedPricingWarnings.length){
var warningLines=A.b([],p)
for(var warning of a7.savedPricingWarnings)warningLines.push(A.p(warning,a8,a8,a8,a8,a8,a8,a8,a8,a8))
b3.unshift(new A.bO("Teklif kaydedildi · Fiyat uyarısı",a8,B.pn,warningLines,a8,!0,a8),B.au)}
'''
    source = replace_once(source, anchor, panel + anchor)

    # Previously both the inline form error and the snackbar discarded the
    # specific validation detail. Keep the fields, recoverability text and all
    # original behaviour for any other error.
    source = replace_once(source, 'bbN:function bbN(a){this.a=a},',
                          'bbN:function bbN(a,b){this.a=a;this.pricingDetail=b},')
    anchor = 'if(m.c!=null){m.p(new A.bbN(m))\nm.c.T(t.q).f.b6(A.dF("Teklif kaydedilemedi"))}'
    source = replace_once(source, anchor, '''if(m.c!=null){var error=A.a6(d),response=error instanceof A.hQ?error.b:null
var detail=response&&response.c===422&&t.f.b(response.a)?response.a.h(0,"detail"):null
if(typeof detail!=="string"||!detail.trim())detail=null
m.p(new A.bbN(m,detail))
m.c.T(t.q).f.b6(A.dF(detail||"Teklif kaydedilemedi"))}''')
    anchor = r'$0(){return this.a.go="Teklif kaydedilemedi. Girdi\u011finiz alanlar korunuyor; kayd\u0131 kontrol edip yeniden deneyin."}'
    return replace_once(source, anchor, anchor.replace('this.a.go=', 'this.a.go=this.pricingDetail||'))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("baseline", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    if args.baseline.resolve() == args.output.resolve():
        raise SystemExit("Choose a separate output file to preserve the .9 bundle.")
    baseline = args.baseline.read_bytes()
    if hashlib.sha256(baseline).hexdigest() != BASE_SHA256:
        raise SystemExit("The hosted .9 main.dart.js checksum differs from the expected baseline.")
    result = patch_quote_floor(baseline.decode("utf-8")).encode("utf-8")
    if hashlib.sha256(result).hexdigest() != RESULT_SHA256:
        raise SystemExit("The generated file differs from the verified release.")
    args.output.write_bytes(result)
    print(hashlib.sha256(result).hexdigest(), args.output)


if __name__ == "__main__":
    main()
