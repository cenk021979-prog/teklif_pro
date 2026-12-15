"""Run after test_products.cjs. Requires pypdf."""
import re
from pypdf import PdfReader

def check(name, expected):
    pages = PdfReader(name).pages
    photos = sum(page.get_contents().get_data().count(b' Do') for page in pages)
    assert photos == expected, (name, photos)
    texts = [page.extract_text().replace(' ', '') for page in pages]
    for i, page in enumerate(texts, 1):
        assert f'Sayfa{i}/{len(pages)}' in page, (name, i)
    if expected == 120:
        text = '\n'.join(texts)
        assert [int(n) for n in re.findall(r'Malzeme(\d+)satır', text)] == list(range(1,121)), name
        assert text.count('Tekniközellik') == expected, name
        assert ('%20' in text) == ('-true.' in name), name
    print(f'{name} {len(pages)} pages, {photos} images')

check('qa-output.pdf', 2)
for style in ['kurumsal', 'teknik', 'sade']:
    for vat in ['true', 'false']:
        check(f'{style}-{vat}.pdf', 120)
