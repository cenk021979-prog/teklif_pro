"""Upgrade only the two quote-entry widgets in the hosted Flutter baseline."""

def _one(text, old, new):
    if text.count(old) != 1:
        raise ValueError(f"Expected one quote form anchor: {old[:90]!r}")
    return text.replace(old, new, 1)


def _replace_section(text, first, last, update):
    if text.count(first) != 1 or text.count(last) != 1:
        raise ValueError("Quote widget boundary mismatch")
    start = text.index(first)
    end = text.index(last, start)
    return text[:start] + update(text[start:end]) + text[end:]


def _chooser(section):
    # A field-view builder receives the autocomplete's StatefulElement.
    # Keep its state on this picker only; keyboard navigation, selection and
    # the text filter continue to use the native autocomplete implementation.
    section = _one(section, 'aR1(){return this.e.fK()}', '''aR1(){this.e.fK()
this.uxRevealCustomers()},
uxRevealCustomers(){var raw=this.uxCustomerAutocomplete
if(raw==null||!this.e.gbH())return
raw.y=this.aNq(this.gCo().a)
raw.z=null
raw.vq(0)
raw.q6()}''')
    section = _one(section, 's.srl(A.ds(B.V,0,s.a.a.length,!1))}else{',
                   's.srl(A.ds(B.V,0,s.a.a.length,!1))\nq.uxRevealCustomers()}else{')
    section = _one(section, 'if(s)return B.z2', 'if(s)return this.a.c')
    section = _one(section, 'n=t.p\nreturn s?A.a3(A.b([q,B.aV,new A.c9(B.es,o,o,p,o)],n)',
                   r'''var choose=A.c3(A.p(n.a.d==null?"Firma se\xe7":"De\u011fi\u015ftir",o,o,o,o,o,o,o,o,o),o,o,o,o,n.gLj(),o,o)
p=A.bV(B.M,A.b([choose,p],t.p),B.at,o,B.M,4,8)
n=t.p
return s?A.a3(A.b([q,B.aV,new A.c9(B.es,o,o,p,o)],n)''')
    section = _one(section, '$4(a,b,c,d){var s=null\nreturn A.fE',
                   '$4(a,b,c,d){var s=null,owner=this.a\nowner.uxCustomerAutocomplete=a.ok\nvar input=A.fE')
    section = _one(section, r'"Firma ad\u0131 yaz\u0131n"', r'"Firma ad\u0131, kod veya telefon"')
    section = _one(section, '"Firma",!0,!0,!1,s,B.xJ', 'owner.a.d==null?"Firma":"Seçili firma",!0,!0,!1,s,B.xJ')
    section = _one(section, 'B.S,s,B.i4,s,s)},', '''B.S,s,B.i4,s,s)
return A.EV(B.eZ,input,s,s,new A.aWq(owner.gLj()),s,s,s)},''')
    return section


def _lines(section):
    # Clone decoration constants before removing an icon; the original
    # constants may also be used by forms outside quote entry.
    section = _one(section, 'A.agc.prototype={', '''A.agc.prototype={
uxPlainField(decoration){var plain=Object.assign(Object.create(Object.getPrototypeOf(decoration)),decoration)
plain.k1=null
return plain},''')
    for field in ('aol', 'aoo'):
        section = _one(section, f'i.{"a" if field == "aol" else "b"},B.{field},',
                       f'i.{"a" if field == "aol" else "b"},j.uxPlainField(B.{field}),')
    for controller, decoration in [('c', 'Hn'), ('d', 'xQ'), ('r', 'xR')]:
        old = f'a.{controller},B.{decoration},'
        if section.count(old) != 2:
            raise ValueError('Quote numeric field contract changed')
        section = section.replace(old, f'a.{controller},this.uxPlainField(B.{decoration}),')
    if section.count('A.cq(B.hD,s,s,s)') != 2:
        raise ValueError('Quote price decoration contract changed')
    section = section.replace('A.cq(B.hD,s,s,s)', 's')
    section = _one(section, ',l,B.aml,l', ',l,l,l')
    # Right-align numeric content, leaving the unit and description unchanged.
    for closure in ('bbX', 'bc_', 'bc1', 'bc3', 'bc6', 'bc8'):
        section = _one(section, f'B.K,B.S,s,new A.{closure}()', f'B.l4,B.S,s,new A.{closure}()')
    section = _one(section, 'B.K,B.S,l,A.bHi()', 'B.l4,B.S,l,A.bHi()')
    section = _one(section, 'l,l,B.bEN,l,l,l)', 'l,l,B.bEN,B.l4,l,l)')
    # Keep enabled callbacks, authorization, delete confirmation and advanced
    # fields intact. Suppress move buttons only at their respective boundaries.
    section = _one(section, 'e=A.b([A.cN(l,l,l,B.ald', 'e=A.b([],f)\nif(j.Q!=null)e.push(A.cN(l,l,l,B.ald')
    section = _one(section, r'ta\u015f\u0131"),A.cN(l,l,l,B.alm', r'ta\u015f\u0131"))'+'\nif(j.as!=null)e.push(A.cN(l,l,l,B.alm')
    section = _one(section, r'ta\u015f\u0131"),A.btK(B.amj', r'ta\u015f\u0131"))'+'\ne.push(A.btK(B.amj')
    section = _one(section, r'\xfcr\xfcn olu\u015ftur")],f)', r'\xfcr\xfcn olu\u015ftur"))')
    section = _one(section, 'A.btK(B.kc,j.z,l,l)', 'A.btK(B.kc,j.z,l,"Kalemi sil")')
    section = _one(section, 'if(k>=860){m=k>=1100', 'if(k>=860){')
    section = _one(section, 'A.aE(j.a5g(),5,l),B.bT,new A.aD(128,l,r,l)',
                   'A.aE(j.a5g(),3,l),B.bT,A.aE(g,3,l),B.bT,new A.aD(128,l,r,l)')
    section = _one(section, '''e=A.aE(g,4,l)
i=A.G(j.afO(i,j.at),t.l7)
i=A.b([e,B.bT,A.aE(A.az(i,B.P,l,B.r,B.v,0,l),5,l)],f)
if(m)B.f.G(i,A.b([B.bT,new A.ad(B.ago,o,l)],f))''',
                   '''i=A.G(j.afO(i,j.at),t.l7)
i=A.b([A.aE(A.az(i,B.P,l,B.r,B.v,0,l),3,l),B.bT,A.aE(new A.c9(B.es,l,l,o,l),1,l)],f)''')
    section = _one(section, 'if(!m)B.f.G(k,A.b([B.c7,new A.c9(B.es,l,l,o,l)],f))\n', '')
    return section


def patch_quote(text):
    result = _replace_section(text, 'A.T5.prototype={', 'A.aWq.prototype={', _chooser)
    return _replace_section(result, 'A.agc.prototype={', 'A.bca.prototype={', _lines)
