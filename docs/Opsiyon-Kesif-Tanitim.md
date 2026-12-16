# Teklif Pro • Teklifte seçenekler ve keşif

16 Aralık 2026 · Ürün kararı için araştırma · 2026.12.16.2 temel sürümü

## Karar önerisi

Bir fiyat satırını teklife eklerken varsayılan **Dahil** olsun. İhtiyaç halinde satır detayından **Opsiyon** veya **Keşif bekliyor** seçilebilsin. **Hizmet tanıtımı** bugünkü kapak editöründe kalsın. Fiyat satırı ile tanıtımı ayırmak, müşterinin hangi bedeli kabul ettiğini açık tutar.

| Kapsam | Müşteri ne görür? | Ana toplama etkisi | Kabulden sonra |
|---|---|---|---|
| Dahil | Miktar, birim, net birim fiyat ve tutar | Mevcut kur ve KDV kurallarıyla dahil | Onaylanan kapsam aktarılır |
| Opsiyon | Ayrı bölümde net fiyat ve “Ana toplama dahil değildir” | Seçilene kadar yok | Seçim revizyona işlenip müşteri kabul edince aktarılır |
| Keşif bekliyor | “Keşif sonrası ayrıca fiyatlandırılacaktır” | Fiyat ve tutar boş kalır | Keşiften sonra ayrı revizyonla fiyatlandırılır |
| Ek hizmet tanıtımı | İsteğe bağlı açıklama, görsel ve bağlantı | Yok | Faturaya, stok çıkışına veya iş emrine aktarılmaz |

### Gerçek satışlardan üç ayrım

- **Folkart Time.** Sekiz okuyucu ve toplam 300 USD yıllık lisans dahil. Erişim noktası opsiyoneldir. Adet, lisans sayısı ve fiyatı birbirinden bağımsız tutulur.
- **TYROON.** NVR ve disk keşfi bekler. “0 USD” veya “ücretsiz” ibaresi kullanılmaz. Metrajı değişken ve 1 metre fiyatı toplama dahil edilmiş kablo farklıdır. Bu satırda tahmini miktar ve ölçüm notu korunur.
- **The Port.** Plaka okuma sistemi ve lisansları teslim kapsamındadır. Kapaktaki site yönetimi yalnız tanıtımdır. Bilgi talebi bağlantısına tıklamak hizmet siparişi oluşturmaz.

## İncelenen ürünler

[Jobber](https://help.getjobber.com/en/articles/optional-line-items-on-quotes/) müşteri portalında seçimlerle toplamı güncelliyor. Teklif Pro’da statik PDF’den otomatik onay çıkarmak yerine satışçı müşteri tercihlerini kaydedip yeni tutarı onaya sunabilir.

[Odoo](https://www.odoo.com/documentation/master/applications/sales/sales/sales_quotations/optional_products.html) isteğe bağlı bir bölümde başlangıç miktarını sıfır yapabiliyor. Bizde gerçek öneri adedini ve metre bilgisini kaybetmemek için miktarı koruyan ayrı bir kapsam alanı daha uygun.

[Salesforce CPQ](https://help.salesforce.com/s/articleView?id=000383673&language=en_US&type=1) opsiyona indirim uygulasa da opsiyon toplamını ana tekliften ayırıyor. Bizde de fiyatlı bir opsiyon indirim ve alt sınır kontrolünden geçmeli. Henüz onaylanmadığı için ana kâr hesabına katılmamalı.

## Uygulama ve geçiş

1. İlk sürümde müşteriye tek geçerli toplam gösterin. Opsiyonları aşağıda kendi para birimlerinde ayrı fiyatlandırın. Keşif ve tanıtım tutar alanı üretmesin. PDF, e-posta, Excel ve yazdırma aynı seçimi kullansın. İskonto, liste, maliyet, yönetici uyarısı ve marj paylaşılmasın.
2. Kalem kapsamını sunucuda ve revizyonun anlık görüntüsünde saklayın. Eski satırlar “Dahil” olarak okunsun. Yeni kapsamları anlamayan istemcinin satırı sessizce ana toplama çevirmesi engellensin. Yeni türleri bütün çıkış yolları hazır olunca etkinleştirin.
3. Satışçı opsiyonu dahil ederse teklif toplamı, kur, KDV ve alt sınırlar yeniden hesaplansın. Kabul edilen teklif değişmeden kalsın. Ek talep ayrı ve bağlantılı bir teklife alınsın. Birbirinin alternatifi olan iki ürün aynı anda otomatik seçilmesin.
4. Grup ara toplamlarını teklif satırlarından üretin. Bir defalık bedellerle yıllık lisansların farkını belirtin. İlk yıl lisansı zaten dahilse genel toplama tekrar eklemeyin. Keşif ve opsiyonlar ana donanım/işçilik ara toplamına karışmasın.

## 4B ve 4D için sonraki kararlar

**Kârlılık.** Yönetici yetkisi sunucuda denetlensin. Alış bilgisi eksik kalemlerin maliyeti sıfır kabul edilmesin. KDV hariç net satıştan, aynı para birimi ve tarihli kurla doğrulanmış maliyet düşülsün. Maliyete eklenen oran ile satış marjı ayrı adlandırılsın. Örneğin 100 USD alış ve 150 USD satışta kazanç 50 USD, maliyete eklenen oran %50, marj %33,33. Eksik maliyet varsa toplam kazanç tahmini olarak etiketlensin ve eksik satırlar sayılsın. Maliyet geçmişi sonradan değişse dahi eski teklifin hesap dayanağı korunmalı.

**Satış takibi.** En güncel aktif revizyon üzerinden Taslak, Yanıt bekliyor, Kabul edildi, Reddedildi ve Süresi doldu filtreleri kullanılsın. Son işlemler yalnız bir sıralama olsun. Bugün aranacaklar için takip tarihi gerekir. Geçerlilik tarihi otomatik arama tarihi sayılmasın. Montaj ve faturalama görevleri yalnız ilgili iş kaydıyla eşleşiyorsa çıkarılsın. Fatura taslağını kesinleşmiş fatura saymayın. Yetkisiz kullanıcılar firma dışı veya finansal verileri görmemeli.

## Kabul deneyleri

- Aynı teklifte dahil, opsiyon ve keşif satırları varken PDF, Excel ve faturada ana tutarı karşılaştırın.
- Opsiyon teklif revizyonuna katıldığında tutar ve KDV yalnız bir kez artsın. Eski revizyonun çıktısı sabit kalsın.
- Kopya teklif, şablon, revizyon, toplu indirim ve Excel aktarımı kapsamı korusun.
- Keşif bekleyen satırda müşteriye sıfır bedel gösterilmesin. Dahil olan 1 m kablo satırı kaybolmasın.
- Yalnızca teklif hazırlayan ekip indirim alanına ulaşsın. Paylaşım ve müşteri ekranında iç veri bulunmasın.
