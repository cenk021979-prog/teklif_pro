from pathlib import Path
from pypdf import PdfReader
for path in Path('.').glob('*-*.pdf'):
    doc = PdfReader(path)
    assert len(doc.pages) == 1, path
    text = ' '.join(' '.join(p.extract_text().split()) for p in doc.pages)
    for part in ['Yalı Mah. 6436 Sok. No: 37/A, Karşıyaka, İzmir', 'www.gudeteknoloji.com.tr', 'Güvenlik ve Bina Teknolojileri', 'Örnek Hazırlayan', '555 000 0000', 'bilgi@gudeteknoloji.com', 'Teslimatta montaj yapılır.', 'Gece görüş mesafesi 30 m']:
        assert part.replace(' ', '') in text.replace(' ', ''), (path, part, text)
    assert ('Teknikürünvehizmetdökümü' in text.replace(' ', '')) == path.name.startswith('teknik'), path
    assert '%20KDViçerir' not in text.replace(' ', ''), path
    for amount in ['120,00', '720,00']:
        assert (amount in text) == ('-true' in path.name), (path, amount)
    assert '600,00' in text, path
    print(path.name, len(doc.pages), 'OK')

p=Path('multipage.pdf')
doc=PdfReader(p)
assert len(doc.pages)>2
alltext=''.join(pg.extract_text().replace(' ','') for pg in doc.pages)
assert 'TEST-120' in alltext and 'PROFORMA' in alltext
assert 'Karşıyaka' not in alltext and 'BinaTeknolojileri' not in alltext
assert 'ÖrnekHazırlayan' not in alltext and 'gudeteknoloji' not in alltext
print('multipage',len(doc.pages),'OK')
