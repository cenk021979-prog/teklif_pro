from pypdf import PdfReader
import pypdfium2 as pdf
from pathlib import Path
import sys
folder=Path(sys.argv[1])
for key,word in [('central','Merkeziuydu'),('hotel','Oteluydu'),('home','Akıllıev'),('site','Siteyönetimi'),('service','Teknikservis'),('pdks','PDKS'),('camera','Kamerasistemleri'),('editor','Özelotelmetni')]:
 f=folder/(key+'.pdf')
 d=PdfReader(f)
 assert len(d.pages)==2,(key,len(d.pages))
 p=d.pages[0]
 t=''.join(p.extract_text().split())
 assert word in t and 'dahildeğildir' in t,(key,t[-350:])
 links=[str(a.get_object()['/A']['/URI']) for a in p['/Annots'] if '/A' in a.get_object()]
 assert any('#ozellikler' in u if key=='site' else 'mailto:bilgi@gudeteknoloji.com?subject=' in u for u in links),links
 if key!='editor':assert sum('makim.com.tr' in u for u in links)>=3
 assert 'QA-101-R0' in d.pages[1].extract_text()
 pdf.PdfDocument(f)[0].render(scale=1).to_pil().save(folder/(key+'.png'))
 print(key,len(links))
