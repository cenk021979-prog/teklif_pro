import re

def customer_export(bundle):
    start = bundle.index('s=A.et("A1",r,2)')
    end = bundle.index('et(a,b,c){var s,r,q=A.a0',start)
    x = bundle[start:end]
    # Do not export internal prices even in hidden or empty-looking cells.
    x = x[:x.index('("    "+A.et("F7"')] + x[x.index('("    "+A.et("H7"'):]
    def cell(col):
        return x.rindex('("    "+', 0, x.index('("'+col+'"+p)'))
    x = x[:cell("F")] + x[cell("H"):]
    assert 'A.m(a8.Q)' not in x and 'A.m(j)' in x
    x = re.sub(r'"([HIJ])(?=[3457]"|"\+)',lambda m:'"'+dict(H='F',I='G',J='H')[m[1]],x)
    x = x[:x.index('  <col min="7"')] + r'  <col min="7" max="7" width="28.0" customWidth="1"/>\n  <col min="8" max="8" width="18.0" customWidth="1"/>\n'+x[x.index('</cols>'):]
    return bundle[:start]+x+bundle[end:]