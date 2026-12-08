import 'dart:async';
import 'dart:convert';
import 'dart:html' as html;
import 'dart:js_interop';
import 'dart:typed_data';
import 'package:intl/date_symbol_data_local.dart';
import 'lib/models/customer.dart';
import 'lib/models/quote.dart';
import 'lib/models/user.dart';
import 'lib/services/pdf/quote_pdf_style.dart';
import 'lib/services/pdf/quote_document_kind.dart';
import 'lib/services/quote_document_service.dart';

@JS('JSON.stringify')
external JSString encodeOptions(JSObject value);

@JS('teklifRenderQuotePdf')
external set exportRenderer(JSFunction fn);

Future<ByteData> asset(String path) async {
  final url = Uri.parse(path);
  final target = Uri.base.resolveUri(url);
  if (target.origin != Uri.base.origin)
    throw ArgumentError('Logo veya yazı tipi aynı sunucuda olmalı.');
  final response = await html.HttpRequest.request(
    target.toString(),
    responseType: 'arraybuffer',
  );
  return ByteData.view(response.response as ByteBuffer);
}

Future<JSUint8Array> render(JSObject input) async {
  final options =
      jsonDecode(encodeOptions(input).toDart) as Map<String, dynamic>;
  Map<String, dynamic> map(Object? v) => Map<String, dynamic>.from(v as Map);
  final raw = map(options['quote']);
  final quote = Quote.fromJson(raw);
  final profile = options['author'] == null ? null : map(options['author']);
  final author = profile == null
      ? null
      : User(
          id: 0,
          fullName: profile['full_name'] ?? '',
          phone: profile['phone'],
          email: profile['email'] ?? '',
          companyName: profile['company_name'],
        );
  final logoPath = options['brandLogoUrl'] as String?;
  final logo = logoPath == null || logoPath.isEmpty
      ? null
      : (await asset(logoPath)).buffer.asUint8List();
  final pdf = await QuoteDocumentService.buildQuotePdf(
    quote: quote,
    customer: options['customer'] == null
        ? null
        : Customer.fromJson(map(options['customer'])),
    user: author,
    isGudeWorkspace: profile?['is_gude_workspace'] == true,
    companyLogo: logo,
    showVat: options['showVat'] as bool?,
    style: QuotePdfStyle.fromString(options['style'] as String?),
    kind: options['kind'] == 'proforma'
        ? QuoteDocumentKind.proforma
        : QuoteDocumentKind.offer,
  );
  return pdf.toJS;
}

void main() {
  initializeDateFormatting('tr_TR');
  QuoteDocumentService.loadAsset = (path) => asset('/assets/$path');
  exportRenderer = ((JSObject input) => render(input).toJS).toJS;
}
