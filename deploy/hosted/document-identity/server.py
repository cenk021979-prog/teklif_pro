"""Only apply on the inactive 2026.12.28.4 API copy."""
from hashlib import sha256
from pathlib import Path
import datetime,json,sys

VERSION="2026.12.28.4"
INPUTS={
 "invoice_workflow.py":"d8d67c70b558c9bfb9c664bddc60e1f38d8d2f287d33b2a80204ff3a09123a49",
 "receipt_reader.py":"09ce6e3b5eb74b2b36a74c59aa033fea467526c886b446efcb1265ad24a24129",
 "web_library.py":"20c29ce464af8f6f40a5119dac9dcfdcfb9236ee34398950bcd634315bbaa26b",
 "app/services/document_extract.py":"26cb0afadd6050f868328065d0607a318848bd23bfd2ee83f4b30978c5f026ad",
 "app/services/document_service.py":"d3843a488eedeaf1c820f85758f16edbc10ad2b9e63a507d40c564041e5a7ee7",
 "app/services/correction_service.py":"9d01ab148ab14cebf4cedadb59416c9913e0bc1a2c1e19650bbb5dec98278e85"
}


def stage(root):
    if root.is_symlink() or root.name!=VERSION or (root/"VERSION").read_text().splitlines()[0]!="2026.12.28.3":
        raise ValueError("Invalid release copy")
    backend=root/"backend"
    texts={}
    for name,digest in INPUTS.items():
        raw=(backend/name).read_bytes()
        if sha256(raw).hexdigest()!=digest:
            raise ValueError(name)
        texts[name]=raw.decode()
    texts["document_identity.py"]=Path(__file__).with_name("document_identity.py").read_text(encoding="utf8")

    def patch(name,a,b):
        if texts[name].count(a)!=1:
            raise ValueError((name,a))
        texts[name]=texts[name].replace(a,b)
    wf="invoice_workflow.py"
    patch(wf,"    class WebFields(schemas.DraftFields):","""    class WebFields(schemas.DraftFields):
        supplier_tax_office: str | None = Field(default=None,max_length=90)
        supplier_person: str | None = Field(default=None,max_length=150)
        buyer_tax_office: str | None = Field(default=None,max_length=90)""")
    patch(wf,"def cost_preview(fields, rates=None):","""def draft_direction(draft, fields):
    from document_identity import retail_allowed
    if retail_allowed(draft,fields,current_company_tax_id.get()):
        return 'purchase'
    return direction(fields)


def cost_preview(fields, rates=None):""")
    patch(wf,"kind = direction(draft.fields or {})","kind = draft_direction(draft,draft.fields or {})")
    patch(wf,"'direction': direction(fields)","'direction': draft_direction(draft,fields)")
    patch(wf,"            if kind != 'purchase':","""            if kind != 'purchase' and (draft.fields or {}).get('document_kind')=='receipt':
                raise HTTPException(422, 'Fişin satıcı vergi numarasını ve varsa alıcı bilgisini kontrol edin. Faturaları fatura olarak kaydedin.')
            if kind != 'purchase':""")
    patch("receipt_reader.py","            enrich(result, result.text)","""            enrich(result, result.text)
        if content_type!='application/xml' and result.text:
            import document_identity
            document_identity.enrich(result)""")
    patch("app/services/document_extract.py",'    fields["invoice_number"] = text("cbc:ID")',
          '    from document_identity import xml_parties\n    xml_parties(root,fields,_NS)\n    fields["invoice_number"] = text("cbc:ID")')
    patch("app/services/correction_service.py",'rule.target_value != fields.get("supplier_name"):', 'not fields.get("supplier_name"):')
    ds="app/services/document_service.py"
    patch(ds,"    fields = annotate(fields, payload, user)","""    from document_identity import fill_approved
    fields, flags = await fill_approved(session,fields,flags)
    fields = annotate(fields, payload, user)""")
    patch(ds,"    old_fields = draft.fields or {}","""    old_fields = draft.fields or {}
    from document_identity import preserve
    preserve(old_fields,payload.fields,new_fields)""")
    patch("web_library.py","        fields = payload.fields.model_dump(mode='json')","""        from document_identity import fill_approved, preserve
        machine,flags=await fill_approved(session,machine,flags)
        fields = preserve(original_fields,payload.fields,payload.fields.model_dump(mode='json'))""")
    for name,value in texts.items():
        compile(value,name,"exec")
    changes={"backend/"+name:value for name,value in texts.items()}
    for name in ("VERSION","VERSION.env"):
        changes[name]=(root/name).read_text().replace("2026.12.28.3",VERSION)
    path=root/"RELEASE_MANIFEST.json"
    meta=json.loads(path.read_bytes())
    meta.update(version=VERSION,built_at=datetime.datetime.now(datetime.timezone.utc).isoformat())
    for k,v in changes.items():
        (root/k).write_bytes(v.encode())
        meta["files"][k]=sha256(v.encode()).hexdigest()
    path.write_text(json.dumps(meta,indent=2,ensure_ascii=False)+"\n",encoding="utf8")
    print("Staged",VERSION,len(changes))


if __name__=="__main__":
    stage(Path(sys.argv[1]))
