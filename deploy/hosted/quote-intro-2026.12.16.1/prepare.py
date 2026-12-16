from pathlib import Path
import shutil,sys
root=Path(__file__).resolve().parent
dst=Path(sys.argv[1]).resolve()
shutil.copytree(root.parent/'forms-2026.12.15.3/renderer',dst,dirs_exist_ok=True)
def patch(path,*pairs):
 s=path.read_text('utf8')
 for before,after in pairs:
  assert s.count(before)==1,before
  s=s.replace(before,after)
 path.write_bytes(s.encode())
shutil.copyfile(root/'cover.dart',dst/'lib/services/cover.dart')
patch(dst/'render.dart',('    quote: quote,',"""    quote: quote,
    intro: profile?['is_gude_workspace'] == true && options['kind'] != 'proforma'
        ? options['intro'] as Map? : null,"""))
patch(dst/'lib/services/quote_document_service.dart',
 ("import 'dart:typed_data';","import 'dart:typed_data';\nimport 'cover.dart';"),
 ('static Future<Uint8List> buildQuotePdf({','static Future<Uint8List> buildQuotePdf({\n    Map? intro,'),
 ('    await _appendQuote(\n      document,\n      quote: quote,',"""    if (intro != null && isGudeWorkspace && kind == QuoteDocumentKind.offer) {
      addIntro(document, intro, await _loadTheme(),companyLogo);
    }
    await _appendQuote(
      document,
      quote: quote,"""))
