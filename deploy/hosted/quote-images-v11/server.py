"""Apply the 2026.12.16.2 API delta to a staging copy only."""
from pathlib import Path
import hashlib

BASE = {
    'models/quote.py':'9cdb6c4ea2b88bcc594c43a96ce70975d8c70e40d34772ed1fd7f48a2284c1d7',
    'schemas/quote.py':'356e13cfc763b0cc03a36efd3c528d68ae666612b30fd2083e3666e5b2858e10',
    'services/quote_service.py':'5cc771324a2af52d5189ede724ed9b355e816848e301397bf5b58b22e9b01282',
}
def replace(s, before, after, count=1):
    if s.count(before) != count:
        raise ValueError('anchor '+before)
    return s.replace(before, after)


def patch(root):
    files = {}
    for key, digest in BASE.items():
        target = root/'app'/key
        raw = target.read_bytes()
        if hashlib.sha256(raw).hexdigest() != digest:
            raise ValueError(key)
        s = raw.decode().replace("\r\n", "\n")
        if key.startswith("models"):
            pos = s.index('\n', s.index('class QuoteItem('))
            s = s[:pos] + '\n    show_image: Mapped[bool] = mapped_column(Boolean, nullable=False, default=True, server_default="1")' + s[pos:]
        elif key.startswith("schemas"):
            pos = s.index('\n',s.index('class QuoteItemBase('))
            s = s[:pos] + '\n    show_image: bool = True' + s[pos:]
        else:
            for mark, extra, count in [
                ('        _norm_money(item_dict.get("total_price")),','        bool(item_dict.get("show_image", True)),',1),
                ('                "total_price": item.total_price,','                "show_image": bool(getattr(item, "show_image", True)),',1),
                ('            "total_price": round_money(native_total * rate_try),','            "show_image": bool(item.show_image),',1),
                ('            total_price=item_data["total_price"],','            show_image=item_data["show_image"],',2),
                ('                vat_rate=item.vat_rate,','                show_image=item.show_image,',1),
                ('            total_price=item.total_price,','            show_image=item.show_image,',1),
            ]:
                s = replace(s,mark,mark+'\n'+extra,count)
            s = replace(s, """        items_to_calc = [
            QuoteItemCreate(**it) if isinstance(it, dict) else it
            for it in items_payload
        ]""", """        def row_key(line):
            return ("code", line.product_code) if line.product_code else ("text", line.description)

        hidden = {row_key(line) for line in source.items if not line.show_image}
        items_to_calc = []
        for it in items_payload:
            line = QuoteItemCreate(**it) if isinstance(it, dict) else it
            if "show_image" not in line.model_fields_set and row_key(line) in hidden:
                line = line.model_copy(update={"show_image": False})
            items_to_calc.append(line)""")
        files[target] = s.encode()
    migration = (Path(__file__).parent/'0024_quote_item_show_image.py').read_text()
    target = root/'alembic/versions/0028_quote_item_show_image.py'
    if target.exists():
        raise ValueError(target)
    files[target] = migration.replace("0024_quote_item_show_image","0028_quote_item_show_image").replace("0023_service_result_follow_up","0027_photo_capture_time").encode()
    for dest, content in files.items():
        compile(content, str(dest), "exec")
        dest.write_bytes(content)
    return list(files)
