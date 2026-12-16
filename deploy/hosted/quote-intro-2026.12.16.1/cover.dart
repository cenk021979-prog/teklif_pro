import 'dart:convert';
import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

const ink = PdfColor.fromInt(0xff10304b);
const teal = PdfColor.fromInt(0xff076184);
const soft = PdfColor.fromInt(0xff405c73);
const ice = PdfColor.fromInt(0xff98efdf);

pw.Widget copy(String text, double size, {PdfColor color=ink, bool bold=false}) =>
 pw.Text(text, style: pw.TextStyle(color:color,fontSize:size,lineSpacing:2,
 fontWeight:bold?pw.FontWeight.bold:pw.FontWeight.normal));
pw.Widget gap(double h)=>pw.SizedBox(height:h);
pw.Widget linked(String? link,pw.Widget child){
 final uri=Uri.tryParse(link??'');
 if(uri==null||!((uri.scheme=='https'&&uri.host.isNotEmpty&&uri.userInfo.isEmpty)||
 (uri.scheme=='mailto'&&uri.path=='bilgi@gudeteknoloji.com')))return child;
 return pw.UrlLink(destination:uri.toString(),child:child);
}
pw.Widget card(Map r,bool wide){
 final children=<pw.Widget>[];
 final image=r['image'] as String?;
 if(image!=null&&image.startsWith('data:image/')&&image.length<500000){
  final mem=pw.MemoryImage(base64Decode(image.substring(image.indexOf(',')+1)));
  children.add(linked(r['href'],pw.Container(width:wide?111:148,height:wide?85:104,alignment:pw.Alignment.center,
    child:pw.Image(mem,fit:pw.BoxFit.contain))));
 }
 final info=pw.Column(crossAxisAlignment:pw.CrossAxisAlignment.start,children:[
  linked(r['href'],copy(r['name'],12,bold:true,color:teal)),gap(3),
  copy(r['qty'],9.5,bold:true),gap(4),copy(r['text'],9.5,color:soft),
  if(r['href']!='')copy('Ürünü inceleyin',8,color:teal,bold:true)
 ]);
 return wide?pw.Row(children:[...children,if(children.isNotEmpty)pw.SizedBox(width:14),pw.Expanded(child:info)]):
  pw.Column(crossAxisAlignment:pw.CrossAxisAlignment.start,children:[...children,gap(8),info]);
}
void addIntro(pw.Document doc,Map v,pw.ThemeData theme,Uint8List? logo){
 final rows=v['rows'] as List;
 final ad=v['ad'] as Map?;
 final wide=v['layout']=='list';
 doc.addPage(pw.MultiPage(pageTheme:pw.PageTheme(theme:theme,margin:const pw.EdgeInsets.all(34)),maxPages:rows.length+4,
  footer:(_)=>pw.Padding(padding:const pw.EdgeInsets.only(top:10),child:pw.Row(mainAxisAlignment:pw.MainAxisAlignment.spaceBetween,children:[
    linked('https://www.gudeteknoloji.com.tr/',copy('www.gudeteknoloji.com.tr',9,color:teal)),
    linked('mailto:bilgi@gudeteknoloji.com',copy('bilgi@gudeteknoloji.com',9,color:teal))])),
  build:(_)=>[
   pw.Row(children:[
    if(logo!=null)linked('https://www.gudeteknoloji.com.tr/',pw.Image(pw.MemoryImage(logo),width:80,height:44,fit:pw.BoxFit.contain)),
    pw.SizedBox(width:10),pw.Expanded(child:pw.Column(crossAxisAlignment:pw.CrossAxisAlignment.end,children:[
     copy(v['client'],12,bold:true,color:teal),copy(v['code'],9,color:soft)]))
   ]),
   pw.Divider(color:teal),gap(9),copy('GÜDE TEKNOLOJİ    /    SİSTEM ÖNERİSİ',9,bold:true,color:PdfColor.fromInt(0xff99510a)),
   gap(7),copy(v['title'],20,bold:true),gap(7),copy(v['intro'],11,color:soft),gap(13),
   if(wide)for(final r in rows)pw.Container(padding:const pw.EdgeInsets.symmetric(vertical:7),child:card(r,true))
   else for(int i=0;i<rows.length;i+=3)pw.Container(padding:const pw.EdgeInsets.only(bottom:15),child:
     pw.Row(crossAxisAlignment:pw.CrossAxisAlignment.start,children:[
       for(final r in rows.skip(i).take(3))pw.Expanded(child:pw.Padding(padding:const pw.EdgeInsets.only(right:10),child:card(r,false)))
     ])),
   if(ad!=null)pw.Container(margin:const pw.EdgeInsets.only(top:12),padding:const pw.EdgeInsets.all(16),
    decoration:pw.BoxDecoration(color:ink,borderRadius:pw.BorderRadius.circular(9)),
    child:pw.Column(crossAxisAlignment:pw.CrossAxisAlignment.start,children:[
      copy('GÜDE TEKNOLOJİ    /    '+ad['name'],9,color:ice,bold:true),gap(6),
      linked(ad['href'],copy(ad['title'],14,color:PdfColors.white,bold:true)),gap(6),
      copy(ad['text'],10.5,color:PdfColors.white),gap(9),
      linked(ad['href'],copy(ad['action'],10.5,color:ice,bold:true)),gap(4),
      copy('Bu ek hizmet teklif bedeline dahil değildir.',9,color:PdfColors.white)
    ]))
  ]));
}