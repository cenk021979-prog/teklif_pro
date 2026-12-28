"""Apply only to inactive copies of the two pinned hosted releases."""
from pathlib import Path
import datetime, json, sys
from hashlib import sha256
from build import build

VERSION="2026.12.28.3"
SOURCE=Path(__file__).resolve().parent


def stage(api,web,commit):
    if not (len(commit)==40 and all(c in "0123456789abcdef" for c in commit)):
        raise ValueError("Expected release commit")
    for dst in (api,web):
        if dst.is_symlink() or dst.name!=VERSION:
            raise ValueError("Expected inactive release copy")
    if ((api/"VERSION").read_text().splitlines()[0]!="2026.12.28.2" or
            (web/"WEB_VERSION").read_text().splitlines()[0]!="2026.12.28.1"):
        raise ValueError("Unexpected baseline")
    data=build((web/"main.dart.js").read_bytes())
    now=datetime.datetime.now(datetime.timezone.utc).isoformat()
    api_manifest=api/"RELEASE_MANIFEST.json"
    meta=json.loads(api_manifest.read_text())
    meta.update(version=VERSION,built_at=now)
    changes={"backend/staff_upload.py":(SOURCE/"staff_upload.py").read_text(encoding="utf8")}
    if (api/"backend/staff_upload.py").exists():
        raise ValueError("Already installed")

    def patch(name,h,old,new):
        raw=(api/name).read_bytes()
        if sha256(raw).hexdigest()!=h or raw.decode().count(old)!=1:
            raise ValueError(name)
        changes[name]=raw.decode().replace(old,new)
    patch("backend/production_app.py","2d8891bca6dd5bf3c72670845719c987411602dc8eb83f6e1ae90b5ec5676162",
          "    app = create_app()", "    app = create_app()\n    from staff_upload import attach as attach_staff_upload\n    attach_staff_upload(app)")
    patch("backend/app/services/document_service.py","8fcdd548288e69e720ee52d43a9b7a7c2ee22eea8621611586907a4683f1e5ed",
          "    fields, flags = await correction_service.apply_suggestions(session, machine, flags)",
          """    fields, flags = await correction_service.apply_suggestions(session, machine, flags)
    from staff_upload import annotate
    fields = annotate(fields, payload, user)""")
    for k,v in changes.items():
        compile(v,k,"exec")
    for key in ("VERSION","VERSION.env"):
        changes[key]=(api/key).read_text().replace("2026.12.28.2",VERSION)
    for k,v in changes.items():
        (api/k).write_bytes(v.encode())
        meta["files"][k]=sha256(v.encode()).hexdigest()
        print(meta["files"][k],k)
    api_manifest.write_text(json.dumps(meta,ensure_ascii=False,indent=2)+"\n")
    manifest=web/"WEB_MANIFEST.json"
    hashes=json.loads(manifest.read_text())
    web_version=f"{VERSION}\nchannel: production\nbuilt_at: {now}\nsource_commit: {commit}\n"
    for name,raw in (("WEB_VERSION",web_version.encode()),("main.dart.js",data)):
        (web/name).write_bytes(raw)
        hashes[name]=sha256(raw).hexdigest()
        print(hashes[name],"web/"+name)
    manifest.write_text(json.dumps(hashes,ensure_ascii=False,indent=2)+"\n")


if __name__=="__main__":
    stage(Path(sys.argv[1]),Path(sys.argv[2]),sys.argv[3])
