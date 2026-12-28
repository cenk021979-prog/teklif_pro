"""Explicit seller and buyer blocks only. Do not interpret card or phone numbers as IDs."""
import re
import unicodedata

NEW_FIELDS = ("supplier_tax_office", "supplier_person", "buyer_tax_office")
OFFICE = r"(?:V\s*\.?\s*D\.?|VERGI\s+DAIRESI)"
TAG = r"(?:VKN|TCKN|VKN/TCKN|TCKN/VKN|VERGI\s*(?:KIMLIK\s*)?(?:NO(?:SU)?|NUMARASI)|TC\s*KIMLIK\s*NO)"
ID = r"([0-9]{10,11})(?![0-9])"
VAT = re.compile(r"\b(?:"+TAG+"|"+OFFICE+r")\s*[.:\-#]*\s*"+ID)
VD = re.compile(r"(?<!\w)"+OFFICE+r"(?!\w)")
PERSON = re.compile(r"[A-Z]{2,}(?: [A-Z]{2,}){1,3}")
NO_PERSON = re.compile(r"\b(?:MAH|CAD|SK|SOK|LTD|STI|SAN|TIC|SUBE|PAZ|MERKEZ|ISTASYONU|MARKET|YEMEKLERI|HIZMETLERI|GIDA|RESTAURANT|PETROL|ANONIM|VERGI|DAIRESI|FIS|NO|MERSIS|KART|AKARYAKIT|INS|VKN|TCKN|SATIS|KASA|IZMIR|ISTANBUL|ANKARA)\b")
INVOICE = re.compile(r"\b(?:ETTN|E[- ]?ARSIV|E[- ]?FATURA|FATURA(?:SI)?(?:\s*(?:NO|TARIHI?|TIPI|NUMARA))?|FATURASI SONRADAN)\b")
RECEIPT = re.compile(r"\b(?:FIS\s*(?:NO|NUMARA)|SATIS FISI|EKU\s*NO|POMPA\s*NO|UTTS)\b")
SKIP = re.compile(r"\b(?:TEST FISI|IADE|IPTAL|Z RAPORU|X RAPORU|TRANSFER FISI|BILGI FISI)\b")


def fold(value):
    return "".join(c for c in unicodedata.normalize("NFD",value.upper())
                   if not unicodedata.combining(c))


def clean(value):
    return " ".join(value.split()).strip(" .:-#")


def office_name(row):
    text=fold(row)
    vd=VD.search(text)
    if not vd:
        return None
    before=clean(row[:vd.start()])
    after=clean(row[vd.end():])
    for option in (after,before):
        option=clean(re.split(r"\d|\b(?:VKN|TCKN|VERGİ NO|VERGI NO|TEL)\b",option,1,flags=re.I)[0])
        if (re.fullmatch(r"[A-Z]{2,}(?: [A-Z]{2,}){0,3}",fold(option)) and
                not re.search(r"\b(?:ALICI|SATICI|KART|TEL|YAPI|BANKASI|LTD|STI|MAH|MERSIS|NO|VKN|TCKN)\b",fold(option))):
            return "GAZİEMİR" if fold(option)=="GAZIEMIR" else option.replace("i","İ").upper()[:90]
    return None


def extract(text, receipt=False):
    rows=[" ".join(line.split()) for line in (text or "").splitlines() if line.strip()]
    fields={}
    candidates={}
    part="supplier"
    for i,row in enumerate(rows[:120]):
        if len(row)>420:
            continue
        norm=fold(row)
        if re.match(r"^(?:KREDI KARTI|BANKA KARTI|K\.KARTI|KART NO|POS SLIP|AID:|ONAY NUMARASI)",norm):
            break
        role=re.match(r"^(SAYIN|ALICI|MUSTERI|SATICI|TEDARIKCI|GONDEREN)(?=\s|[:.-]|$)",norm)
        if role:
            part="buyer" if role[1] in ("SAYIN","ALICI","MUSTERI") else "supplier"
            row=clean(row[role.end():])
            norm=fold(row)
            if not row and i+1<len(rows):
                row=rows[i+1]
                norm=fold(row)
            marker=re.search(r"\b(?:"+TAG+"|"+OFFICE+r"|TEL|ADRES)(?!\w)",norm)
            name=clean(row[:marker.start()] if marker else row)
            if name and not re.search(r"^\d|@|\b(?:VKN|TCKN|VERGI|TEL|ADRES|FATURA|VD|SAYIN|SATICI|ALICI|NO|KART|BILGILERI)\b",fold(name)):
                fields.setdefault(part+"_name",name[:255])
        if not row:
            continue
        numbers=VAT.findall(norm)
        if not numbers and VD.search(norm):
            tail=norm[VD.search(norm).end():]
            if re.fullmatch(r"[ :.-]*[A-Z]{2,}(?: [A-Z]{2,}){0,2}[ :.-]+[0-9]{10,11}",tail) and not re.search(r"TEL|TELEFON|GSM|KART",tail):
                numbers.append(re.search(r"[0-9]{10,11}$",tail)[0])
        if not numbers and re.fullmatch(r"(?:"+TAG+r"|"+OFFICE+r")\s*[.:#-]*",norm) and i+1<len(rows):
            if re.fullmatch(ID,rows[i+1]):
                numbers.append(rows[i+1])
        if numbers:
            candidates.setdefault(part+"_tax_id",set()).update(numbers)
        office=office_name(row)
        if office:
            candidates.setdefault(part+"_tax_office",set()).add(office)
        if part=="supplier" and re.match(r"^(?:YETKILI|ADI SOYADI|AD SOYAD)\s*:",norm):
            fields["supplier_person"]=clean(row.split(":",1)[1])[:150]
    for name,values in candidates.items():
        fields[name]=next(iter(values)) if len(values)==1 else None
    if (receipt and len(rows)>=2 and len(fields.get("supplier_tax_id") or "")==11
            and fields.get("supplier_tax_office") and PERSON.fullmatch(fold(rows[1]))
            and not NO_PERSON.search(fold(rows[1])) and not re.search(r"\d",rows[0])):
        fields.setdefault("supplier_person",rows[1].replace("Í","İ").replace("Ì","İ")[:150])
    return fields


def enrich(result):
    if not result.text or result.source_kind=="ubl_xml":
        return
    receipt=result.fields.get("document_kind")=="receipt"
    values=extract(result.text,receipt)
    if values.get("buyer_tax_id") and not values.get("supplier_tax_id") and result.fields.get("supplier_tax_id")==values["buyer_tax_id"]:
        values["supplier_tax_id"]=None
    for key,value in values.items():
        if value:
            result.fields[key]=value
            result.flags[key]={"level":"uncertain","reason":"Belgeden okundu. Aslıyla karşılaştırın."}
        else:
            result.fields[key]=None
            result.flags[key]={"level":"missing","reason":"Belgedeki taraf bilgilerini kontrol edin."}
    if receipt:
        for k in ("ettn","buyer_name","buyer_tax_id","invoice_type","delivery_method"):
            if k not in values and not result.fields.get(k):
                result.flags.pop(k,None)


def xml_parties(root,fields,ns):
    for key,node in (("supplier","AccountingSupplierParty"),("buyer","AccountingCustomerParty")):
        party=root.find("cac:"+node+"/cac:Party",ns)
        if party is None:
            continue
        def val(path):
            return (party.findtext(path,default="",namespaces=ns) or "").strip()
        person=" ".join(s for s in (val("cac:Person/cbc:FirstName"),val("cac:Person/cbc:FamilyName")) if s)
        name=val("cac:PartyName/cbc:Name") or val("cac:PartyLegalEntity/cbc:RegistrationName") or person
        office=val("cac:PartyTaxScheme/cac:TaxScheme/cbc:Name")
        if office:
            fields[key+"_tax_office"]=office[:90]
        if name:
            fields[key+"_name"]=name[:255]
        if key=="supplier" and person:
            fields["supplier_person"]=person[:150]
        numbers={i.text.strip() for i in party.findall("cac:PartyIdentification/cbc:ID",ns)
                 if (i.get("schemeID") or "").upper() in ("VKN","TCKN") and re.fullmatch(ID,(i.text or "").strip())}
        if not numbers and re.fullmatch(ID,val("cac:PartyTaxScheme/cbc:CompanyID")):
            numbers.add(val("cac:PartyTaxScheme/cbc:CompanyID"))
        if numbers:
            fields[key+"_tax_id"]=next(iter(numbers)) if len(numbers)==1 else None


def retail_allowed(draft,fields,company):
    if (fields.get("document_kind")!="receipt" or fields.get("buyer_tax_id")
            or not re.fullmatch(ID,company or "") or fields.get("supplier_tax_id")==company
            or not re.fullmatch(ID,fields.get("supplier_tax_id") or "")
            or draft.source_kind=="ubl_xml" or draft.content_type=="application/xml"):
        return False
    original=draft.extracted_fields or {}
    raw=fold(draft.extracted_text or "")
    if original.get("buyer_tax_id") or original.get("ettn") or fields.get("ettn"):
        return False
    if INVOICE.search(raw) or SKIP.search(raw):
        return False
    if re.search(r"\b(?:ALICI|MUSTERI)\s*[:.-]?\s*(?:"+TAG+r")\s*[:.-]?\s*\d",raw):
        return False
    if "buyer_tax_id" in extract(raw,True):
        return False
    return original.get("document_kind")=="receipt" or bool(RECEIPT.search(raw) and "TOPLAM" in raw)


def preserve(previous,payload,fields):
    for k in NEW_FIELDS:
        if k not in payload.model_fields_set and k in previous:
            fields[k]=previous[k]
    return fields

async def fill_approved(session,fields,flags):
    """Only missing attributes, from one active confirmed purchase for the exact seller."""
    from sqlalchemy import select
    from app.models.documents import DocumentDraft
    from app.models.accounting import IncomingInvoice
    from app.services import correction_service as cs
    tax=fields.get("supplier_tax_id")
    if not tax or not await cs.suggestions_enabled(session):
        return fields,flags
    key="vkn:"+tax
    rule=await cs._rule(session,key,"supplier_name","")
    if not rule or not rule.is_enabled:
        return fields,flags
    query=(select(DocumentDraft.fields).join(IncomingInvoice,IncomingInvoice.source_draft_id==DocumentDraft.id)
           .where(IncomingInvoice.supplier_tax_id==tax,IncomingInvoice.is_active==True,
                  IncomingInvoice.reversed_at.is_(None),DocumentDraft.status=="confirmed")
           .order_by(DocumentDraft.confirmed_at.desc(),DocumentDraft.id.desc()).limit(1))
    prev=await session.scalar(query)
    if not prev or prev.get("supplier_tax_id")!=tax:
        return fields,flags
    out,notes=dict(fields),dict(flags)
    for k in ("supplier_name","supplier_tax_office","supplier_person"):
        if not out.get(k) and prev.get(k) and not (notes.get(k) or {}).get("reason","").startswith("Belgedeki taraf"):
            out[k]=prev[k]
            notes[k]={"level":"suggested","reason":"Aynı satıcının son onaylı belgesinden önerildi. Kontrol edin."}
    return out,notes
