"""Only run against a NEW copy of the 2026.12.28.1 API release."""
from pathlib import Path
from hashlib import sha256
import sys,json,datetime

SRC = Path(__file__).resolve().parent
VERSION = "2026.12.28.2"
MODULES = ("receipt_reader","receipt_rules","fuel_receipt","retail_receipt","receipt_vat","receipt_rotation")
INPUTS = {
    "production_app.py":"f4f1a849af48c7861ae50a5365baf3be8b72744341632db3af0abb665a2814fe",
    "local_ocr.py":"4d019225c2e75947a8c08d58a7c9065b99f69d9c1a4c8fc6053d7f9fceaac191",
    "app/services/document_extract.py":"a65cca3e258b3bb8640ee38b1ed5c30386c41e93b9c891d315ff8b9c54c29e52",
    "invoice_workflow.py":"932cac8458c032899c8dacf29af794a1e8014acc87dc4c83066c8a5773aea24d",
    "web_library.py":"2cb416f65ed28de012501be6377906ad546e201e9c07067be7c0628d0e024a7a"
}


def stage(root):
    if root.name != VERSION or root.is_symlink() or (root/"VERSION").read_text().splitlines()[0] != "2026.12.28.1":
        raise ValueError("Expected inactive release copy")
    backend = root/"backend"
    for name,digest in INPUTS.items():
        if sha256((backend/name).read_bytes()).hexdigest()!=digest:
            raise ValueError(name)
    changes = {f"backend/{name}.py":(SRC/f"{name}.py").read_text(encoding="utf8") for name in MODULES}
    if any((root/key).exists() for key in changes):
        raise ValueError("module already exists")

    def patch(name, before, after):
        path = "backend/"+name
        text = changes.get(path,(root/path).read_text(encoding="utf8"))
        if text.count(before)!=1:
            raise ValueError((name,before))
        changes[path]=text.replace(before,after)

    patch("production_app.py","install_invoice(); install_library()",
          "install_invoice(); install_library()\n    import receipt_reader\n    receipt_reader.install()")
    patch("local_ocr.py","                    texts.append(_page_text(engine(np.asarray(image))))\n            count = 1",
          "                    from receipt_rotation import oriented\n                    texts.append(oriented(engine, image, _page_text))\n            count = 1")
    # Keep earlier and foreign invoice rates. Guard both ends of monetary tokens.
    patch("app/services/document_extract.py",r"%\s*(\d{1,2})\b|\b(\d{1,2})\s*%",
          r"%\s*(\d{1,2})\b(?![.,]\d)|(?<![\d.,])\b(\d{1,2})\s*%")
    patch("invoice_workflow.py","            kind = direction(draft.fields or {})",
          """            if (draft.fields or {}).get('document_kind') == 'receipt' and draft.fields.get('currency') == 'TRY':
                from receipt_vat import validate_receipt
                problems = validate_receipt(draft.fields)
                if problems:
                    raise HTTPException(422, ' '.join(problems[:3]))
            kind = direction(draft.fields or {})""")
    patch("web_library.py","        baseline = DraftFields.model_validate(draft.extracted_fields or {})",
          """        if machine.get('document_kind') == 'receipt':
            from receipt_rules import apply
            machine, flags = await apply(session, machine, flags)
        baseline = DraftFields.model_validate(draft.extracted_fields or {})""")
    patch("web_library.py","            if fields.get(key)==baseline.get(key) and value not in (None,'',[]):",
          """            if (fields.get(key)==baseline.get(key) and (value not in (None,'',[]) or
                    (machine.get('document_kind') == 'receipt' and key in ('lines','vat_total','subtotal','grand_total','discount_total','withholding_total')))):""")
    for key,text in changes.items():
        compile(text,key,'exec')
    for name in ("VERSION","VERSION.env"):
        changes[name]=(root/name).read_text().replace("2026.12.28.1",VERSION)
    file=root/"RELEASE_MANIFEST.json"
    manifest=json.loads(file.read_text())
    manifest.update(version=VERSION,built_at=datetime.datetime.now(datetime.timezone.utc).isoformat())
    for key,text in changes.items():
        raw=text.encode()
        (root/key).write_bytes(raw)
        digest=sha256(raw).hexdigest()
        manifest["files"][key]=digest
        print(digest+"  "+key)
    file.write_text(json.dumps(manifest,indent=2,ensure_ascii=False)+"\n",encoding="utf8")


if __name__=="__main__":
    stage(Path(sys.argv[1]))
