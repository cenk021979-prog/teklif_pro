# Servis ve Satış · Fiş / Fatura Yükle

2026.12.28.3 için API tabanı 2026.12.28.2, web tabanı 2026.12.28.1. API ve web sürümlerini ayrı kopyalarda hazırlayın. Ortak depo, önceki web derlemesinin üzerine uygulanan değişiklikleri içerir.

- Ana işlem düğmesinin altında Fotoğraf çek veya Galeriden veya dosyadan seç ile belge yüklenir. Not isteğe bağlıdır. 15 MB sınırı vardır. Desteklenen dosyalar JPEG, PNG, WebP, HEIC/HEIF, PDF ve e-Fatura XML. Kamera ve fotoğraf seçimi tarayıcı desteğine bağlıdır.
- Mevcut oturumun yetkili olduğu bölümle POST /api/v1/staff-documents çağrılır. Yönetici de iki bölümden yükleyebilir. Yalnızca teslim bilgisi döner. Mevcut muhasebe arşiv yetkileri değişmez. Gönderen, bölüm, not ve okunan gider bilgileri taslağa yazılır. Muhasebeye veya stoğa otomatik hareket yapılmaz.
- Uygulamanın dosya denetimi, fiş okumaları, taslak saklama ve bulut arşivi kullanılır. Yüklemenin kabul edilmesi belgedeki tutarların onaylandığı anlamına gelmez. Aynı dosyayı tekrar iletmek gerektiğinde aynı gönderim kimliği ile tekrar deneyin.
- API ve web sürümlerinin etkin olmayan 2026.12.28.3 kopyalarına `python -B stage.py API WEB COMMIT` uygulayın. Hazırlanan API backend dizini PYTHONPATH üzerinde ilk sıradayken sanal ortamda `python -B check_staff.py` çalıştırın. Test yalnızca geçici arşiv, örnek okuma, bellek veritabanı ve örnek roller kullanır.
- Yerel Flutter kabuğu ile `node test_web.cjs KABUK_DIZINI MAIN_DART_JS` çalıştırın. Her iki yol mutlak olmalı. EDGE_PATH ve PW_MODULE ortam değişkenleriyle Edge ve Playwright yolları belirtilebilir. Tarayıcı testi çevrimdışıdır.
- Önce API, sağlık yanıtından sonra web yayına alınır. Gerekirse önce web sonra API bağlantısını eski sürümüne döndürüp API servisini yeniden başlatın. Şema değişikliği yoktur.
