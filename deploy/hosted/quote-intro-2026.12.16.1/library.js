// Private to the quote output module. No calls to external image hosts.
const site='https://www.gudeteknoloji.com.tr/';
const promos={
 site:['Site yönetimi','Aidat, bakım ve misafir geçişi tek uygulamada','Sakinler aidatlarını telefondan takip eder ve arızaları fotoğrafla bildirir. Yönetim tahsilatları izler, bakım işlerini ekibe atar. Uyumlu kapılarda süreli misafir bağlantısı da oluşturulabilir.','Özellikleri inceleyin',site+'#ozellikler'],
 pdks:['PDKS','Vardiya başında kimler giriş yaptı?','Personelinizin giriş ve çıkışlarını günlük olarak takip edin. Mevcut kart ve QR okuyucularınızın personel devam takibine uygunluğunu birlikte değerlendirelim.','PDKS tanıtımı isteyin'],
 service:['Teknik servis','Kamera kayıtlarınız gerektiğinde hazır mı?','Görüntü kalitesini, kayıt süresini ve disk durumunu düzenli kontrol etmek için tesisinize uygun bir bakım planı hazırlayalım. Ziyaret sıklığını ve hizmet kapsamını birlikte belirleyelim.','Bakım planı isteyin'],
 camera:['Kamera sistemleri','Giriş ve otopark için kamera planı','İhtiyacınız olan görüş alanlarını birlikte belirleyelim. Kamera yerleşimini, ağ altyapısını ve kayıt kapasitesini tesisinize göre planlayalım.','Kamera keşfi isteyin'],
 central:['Merkezi uydu','Tek çatıdan tüm dairelere uydu yayını','Her daire için ayrı anten kurmadan, ortak çanak antenlerden alınan yayınları dairelere dağıtmayı planlayalım. Blok sayısını, TV prizlerini ve mevcut kabloları yerinde inceleyelim.','Merkezi uydu keşfi isteyin'],
 hotel:['Otel uydu sistemleri','Tüm odalarda aynı kanal sırası','Misafirleriniz hangi odada kalırsa kalsın aradığı kanalı aynı sırada bulabilsin. Yerli ve yabancı kanalların merkezi dağıtımını oda sayısına, televizyonlara ve mevcut kablo altyapısına göre planlayalım.','Otel TV çözümü isteyin'],
 home:['Akıllı ev ürünleri','Evinizden çıkarken tek dokunuş yeter','Uyumlu akıllı anahtarlar, perde modülleri ve termostatlarla ışıkları kapatan, perdeleri indiren ve sıcaklığı ayarlayan bir “Evden çıktım” senaryosu kuralım. Ürünleri evinizin tesisatına göre seçelim.','Akıllı ev tanıtımı isteyin']
};
const makim='https://makim.com.tr/gecis-kontrol-sistemleri/';
const catalog=[
 [/T250ECO/,'Makim T250 ECO','Üç kollu turnike iki yönde çalışır. Paslanmaz çelik gövdesindeki LED oklar geçiş yönünü gösterir.',makim+'t-250-eco-elektromekanik-turnike','eco'],
 [/T150MSWG/,'Makim T150 MSWG','Motorlu kanat iki yöne açılır. Geniş geçişlerde açık kalma süresi ihtiyaca göre ayarlanır.',makim+'t-150-mswg-turnike-%28motorlu%29','vip'],
 [/SC500/,'Makim SC500','Kart ve QR kodla geçiş sağlar. 4 inç renkli ekran ve Türkçe sesli menü kullanıcıya yol gösterir.',makim+'sc500-proximity-kart-okuyucu','qr'],
 [/DS2CD1643G2LIZSU$/,'Hikvision 1643','4 MP motorlu varifokal lensli IP kamera. Görüş açısı sahaya göre ayarlanır.','https://www.hikvision.com/content/dam/hikvision/products/S000000001/S000000002/S000000003/S000000004/OFR010251/M000071379/SM000047205/Data_Sheet/DS-2CD1643G2-LIZSU_Datasheet_20231220.pdf','car'],
 [/EAP650$/,'TP-Link EAP650','İç mekânda çift bant Wi-Fi 6 bağlantısı sunar.','https://www.omadanetworks.com/tr/business-networking/omada-wifi-ceiling-mount/eap650/v2/','ap']
];
const fold=v=>String(v||'').toLocaleLowerCase('tr-TR').replace(/ı/g,'i').normalize('NFD').replace(/[\u0300-\u036f]/g,'');
function product(row,i){
 const code=String(row.product_code||''),txt=String(row.description||'').trim(),parts=txt.split(/\n|•/);
 const id=fold(code.split('|')[2]||code).toUpperCase().replace(/[^A-Z0-9]/g,'');
 const match=catalog.find(c=>c[0].test(id));
 const name=match?.[1]||parts[0].slice(0,60)||'Ürün';
 const text=match?.[2]||parts.slice(1).join(' ').trim()||parts[0].slice(60);
 const material=/kablo|lisans|montaj|iscilik|sarf|buat|yazilim|network switch|poe.switch/.test(fold(code+' '+parts[0]));
 return {i,name,text:text.slice(0,190),href:match?.[3]||'',photo:true,on:!!match||!material,asset:match?.[4],qty:Number(row.quantity).toLocaleString('tr-TR')+' '+(row.unit||'Adet')};
}
function suggest(data){
 const q=data.quote,items=fold(q.items.map(x=>x.description+' '+x.product_code).join(' ')),who=fold((data.customer?.company_name||'')+' '+q.title);
 const included={home:/akilli ev|akilli anahtar/.test(items),central:/merkezi uydu|multiswitch/.test(items),hotel:/otel uydu|headend|otel tv/.test(items),site:/site yonetim/.test(items),pdks:/pdks|personel devam/.test(items),camera:/kamera|ds-2cd/.test(items),service:/periyodik bakim|bakim sozlesme/.test(items)};
 let pick='';
 if(/otel|hotel|resort/.test(who)&&!included.hotel)pick='hotel';
 else if(/villa|mustakil/.test(who)&&!included.home)pick='home';
 else if(/apartman|site |sitesi|rezidans|residan|residen|konut/.test(who))pick=included.site?'central':'site';
 else if(included.camera)pick='service';
 else if(/fabrika|personel|sanayi|uretim/.test(who)&&/turnike|sc500|okuyucu/.test(items))pick='pdks';
 else if(/turnike|gecis/.test(items))pick='site';
 else if(/kayar kapi|bariyer/.test(items))pick='camera';
 return {included,pick:included[pick]?'':pick};
}
function cleanUrl(u){
 if(!u)return '';
 try{const x=new URL(u);return x.protocol==='https:'&&!x.username&&!x.password&&x.href.length<600?x.href:''}catch{return ''}
}
function message(k){
 const a=promos[k];
 return {title:a[1],text:a[2],action:a[3],href:a[4]||'',name:a[0]};
}
function initial(data){
 const rows=data.quote.items.map(product);
 let count=0;
 rows.forEach(r=>{if(r.on)r.on=++count<=3});
 return {enabled:false,layout:'gallery',title:(data.quote.title||'Sistem önerisi').slice(0,90),intro:'{firma} için hazırladığımız çözümün kapsamını ve teklif kalemlerini aşağıda inceleyebilirsiniz.',rows,pick:suggest(data).pick,ads:{}};
}