import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/app_theme.dart';
import '../../core/branding.dart';
import '../widgets/app_shell.dart';
import 'widgets/contact_map_embed.dart';

class CompanyHomeScreen extends StatefulWidget {
  const CompanyHomeScreen({super.key});

  @override
  State<CompanyHomeScreen> createState() => _CompanyHomeScreenState();
}

class _CompanyHomeScreenState extends State<CompanyHomeScreen> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  final _aboutKey = GlobalKey();
  final _solutionsKey = GlobalKey();
  final _processKey = GlobalKey();
  final _referencesKey = GlobalKey();
  final _contactKey = GlobalKey();

  late final List<_NavItemData> _navItems = [
    _NavItemData('Hakkımızda', _aboutKey),
    _NavItemData('Çözümler', _solutionsKey),
    _NavItemData('Süreç', _processKey),
    _NavItemData('Uygulama Alanları', _referencesKey),
    _NavItemData('İletişim', _contactKey),
  ];

  Future<void> _scrollTo(GlobalKey key) async {
    final context = key.currentContext;
    if (context == null) return;
    await Scrollable.ensureVisible(
      context,
      duration: const Duration(milliseconds: 550),
      curve: Curves.easeInOutCubic,
      alignment: 0.02,
    );
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    final compact = width < 980;

    return Scaffold(
      key: _scaffoldKey,
      endDrawer: compact
          ? Drawer(
              child: SafeArea(
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    const _CompanyMark(large: true),
                    const SizedBox(height: 20),
                    for (final item in _navItems)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          item.label,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.textDark,
                          ),
                        ),
                        trailing: const Icon(
                          Icons.chevron_right,
                          color: AppTheme.textLight,
                        ),
                        onTap: () {
                          Navigator.of(context).pop();
                          Future<void>.delayed(
                            const Duration(milliseconds: 220),
                            () => _scrollTo(item.key),
                          );
                        },
                      ),
                    const Divider(height: 28),
                    FilledButton.icon(
                      onPressed: () => context.go('/login'),
                      icon: const Icon(Icons.login_rounded),
                      label: const Text('Giriş'),
                    ),
                  ],
                ),
              ),
            )
          : null,
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFFF6F8FB), Color(0xFFEAF1F8)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: Column(
          children: [
            _LandingHeader(
              compact: compact,
              navItems: _navItems,
              onNavTap: _scrollTo,
              onLoginTap: () => context.go('/login'),
              onMenuTap: () => _scaffoldKey.currentState?.openEndDrawer(),
            ),
            Expanded(
              child: SingleChildScrollView(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1240),
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        compact ? 16 : 24,
                        16,
                        compact ? 16 : 24,
                        40,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _HeroSection(
                            compact: width < 900,
                            onSolutionsTap: () => _scrollTo(_solutionsKey),
                            onContactTap: () => _scrollTo(_contactKey),
                          ),
                          const SizedBox(height: 24),
                          _SectionAnchor(
                            key: _aboutKey,
                            child: _AboutSection(compact: width < 900),
                          ),
                          const SizedBox(height: 24),
                          _SectionAnchor(
                            key: _solutionsKey,
                            child: _SolutionsSection(
                              compact: width < 900,
                              onContactTap: () => _scrollTo(_contactKey),
                            ),
                          ),
                          const SizedBox(height: 24),
                          _SectionAnchor(
                            key: _processKey,
                            child: const _ProcessSection(),
                          ),
                          const SizedBox(height: 24),
                          _SectionAnchor(
                            key: _referencesKey,
                            child: const _ReferencesSection(),
                          ),
                          const SizedBox(height: 24),
                          _SectionAnchor(
                            key: _contactKey,
                            child: _ContactSection(
                              onLoginTap: () => context.go('/login'),
                              onAboutTap: () => _scrollTo(_aboutKey),
                            ),
                          ),
                          const SizedBox(height: 24),
                          _Footer(
                            navItems: _navItems,
                            onNavTap: _scrollTo,
                            onLoginTap: () => context.go('/login'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NavItemData {
  final String label;
  final GlobalKey key;

  _NavItemData(this.label, this.key);
}

class _LandingHeader extends StatelessWidget {
  final bool compact;
  final List<_NavItemData> navItems;
  final ValueChanged<GlobalKey> onNavTap;
  final VoidCallback onLoginTap;
  final VoidCallback onMenuTap;

  const _LandingHeader({
    required this.compact,
    required this.navItems,
    required this.onNavTap,
    required this.onLoginTap,
    required this.onMenuTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      elevation: 4,
      shadowColor: AppTheme.primaryDark.withValues(alpha: 0.08),
      color: Colors.white.withValues(alpha: 0.96),
      child: SafeArea(
        bottom: false,
        child: Center(
          child: Container(
            width: double.infinity,
            constraints: const BoxConstraints(maxWidth: 1240),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // Telefonda şirket adı kısalır; Giriş/menü düğmeleri tam görünür.
                if (compact)
                  const Flexible(child: _CompanyMark(shrinkText: true))
                else
                  const _CompanyMark(),
                if (!compact)
                  // Başlık en fazla 1200 px; bağlantılar + Giriş sığmazsa
                  // taşmak yerine biraz küçülür.
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (final item in navItems)
                            Padding(
                              padding: const EdgeInsets.only(left: 8),
                              child: TextButton(
                                onPressed: () => onNavTap(item.key),
                                style: TextButton.styleFrom(
                                  foregroundColor: AppTheme.textDark,
                                  textStyle: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 14,
                                  ),
                                ),
                                child: Text(item.label),
                              ),
                            ),
                          const SizedBox(width: 16),
                          ElevatedButton.icon(
                            onPressed: onLoginTap,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppTheme.primary,
                              foregroundColor: Colors.white,
                              elevation: 2,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 22,
                                vertical: 14,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                              textStyle: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            icon: const Icon(Icons.login_rounded, size: 18),
                            label: const Text('Giriş'),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ElevatedButton(
                        onPressed: onLoginTap,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.primary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 10,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        child: const Text(
                          'Giriş',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        onPressed: onMenuTap,
                        icon: const Icon(Icons.menu_rounded, color: AppTheme.textDark),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HeroSection extends StatelessWidget {
  final bool compact;
  final VoidCallback onSolutionsTap;
  final VoidCallback onContactTap;

  const _HeroSection({
    required this.compact,
    required this.onSolutionsTap,
    required this.onContactTap,
  });

  @override
  Widget build(BuildContext context) {
    final textContent = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.security_outlined, size: 16, color: Colors.white),
              SizedBox(width: 8),
              // Telefonda sığmazsa ikinci satıra geçer.
              Flexible(
                child: Text(
                  'Zayıf Akım ve Güvenlik Teknolojileri Entegratörü',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Text(
          'Güvenlik ve bina teknolojilerinde uçtan uca çözümler.',
          style: TextStyle(
            fontSize: compact ? 30 : 44,
            height: 1.12,
            fontWeight: FontWeight.w800,
            color: Colors.white,
            letterSpacing: -1.0,
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'Kamera güvenlik (CCTV), geçiş kontrol, görüntülü interkom, akıllı ev, yangın algılama ve network altyapısında keşif, projelendirme, profesyonel montaj ve teknik servis.',
          style: TextStyle(
            fontSize: compact ? 14 : 16,
            height: 1.6,
            color: Colors.white.withValues(alpha: 0.88),
          ),
        ),
        const SizedBox(height: 24),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            FilledButton.icon(
              onPressed: onSolutionsTap,
              style: FilledButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: AppTheme.primaryDark,
                minimumSize: const Size(0, 52),
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                textStyle: const TextStyle(
                  fontFamily: AppTheme.fontFamily,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  height: 1.15,
                ),
              ),
              icon: const Icon(Icons.arrow_downward_rounded),
              label: const Text('Çözümleri İncele'),
            ),
            OutlinedButton.icon(
              onPressed: onContactTap,
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: const BorderSide(color: Colors.white60, width: 1.5),
                minimumSize: const Size(0, 52),
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                textStyle: const TextStyle(
                  fontFamily: AppTheme.fontFamily,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  height: 1.15,
                ),
              ),
              icon: const Icon(Icons.mail_outline_rounded),
              label: const Text('Bize Ulaşın'),
            ),
          ],
        ),
        const SizedBox(height: 28),
        Wrap(
          spacing: 16,
          runSpacing: 10,
          children: const [
            _HeroPill(icon: Icons.search_rounded, text: 'Yerinde Keşif & Proje'),
            _HeroPill(icon: Icons.build_rounded, text: 'Anahtar Teslim Montaj'),
            _HeroPill(icon: Icons.verified_user_rounded, text: 'Servis & Garanti'),
          ],
        ),
      ],
    );

    const visualContent = _HeroVisual();

    return Container(
      padding: EdgeInsets.all(compact ? 20 : 30),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppTheme.primaryDark, AppTheme.primary, AppTheme.secondary],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(32),
        boxShadow: [
          BoxShadow(
            color: AppTheme.primaryDark.withValues(alpha: 0.15),
            blurRadius: 36,
            offset: const Offset(0, 18),
          ),
        ],
      ),
      child: compact
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                textContent,
                const SizedBox(height: 24),
                visualContent,
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(flex: 12, child: textContent),
                const SizedBox(width: 24),
                const Expanded(flex: 11, child: visualContent),
              ],
            ),
    );
  }
}

class _HeroPill extends StatelessWidget {
  final IconData icon;
  final String text;

  const _HeroPill({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: Colors.white70),
        const SizedBox(width: 6),
        Text(
          text,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _AboutSection extends StatelessWidget {
  final bool compact;

  const _AboutSection({required this.compact});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _SectionHeading(
            eyebrow: 'Hakkımızda',
            title: 'Sahada iş yapan, teknik ve güvenilir sistem entegratörü',
            description:
                'Güde Teknoloji; sadece kutu ürün satan bir mağaza veya soyut bir yazılım şirketi değildir. Sahada keşif yapan, doğru ürünü projelendiren, standartlara uygun montajını yapıp devreye alan ve bakım garantisi sunan uçtan uca zayıf akım çözüm ortağınızdır.',
          ),
          const SizedBox(height: 20),
          AdaptiveFieldRow(
            maxColumns: 4,
            minItemWidth: compact ? 180 : 220,
            children: const [
              _InfoCard(
                icon: Icons.explore_outlined,
                title: 'Yerinde Keşif & Analiz',
                description:
                    'Mekanın fiziksel yapısına ve risk haritasına uygun, kör nokta bırakmayan mühendislik tespiti.',
              ),
              _InfoCard(
                icon: Icons.build_circle_outlined,
                title: 'Standartlara Uygun Kurulum',
                description:
                    'Düzenli borulama, etiketli kablolama, rack kabin düzeni ve profesyonel cihaz montajı.',
              ),
              _InfoCard(
                icon: Icons.hub_outlined,
                title: 'Entegre Sistem Mimarisi',
                description:
                    'Kamera, yangın, interkom ve geçiş kontrol sistemlerinin senaryolarla birbiriyle konuşması.',
              ),
              _InfoCard(
                icon: Icons.verified_outlined,
                title: 'Teknik Servis & Bakım',
                description:
                    'Hızlı arıza müdahalesi, periyodik sistem kontrolleri ve parça garantili servis güvencesi.',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SolutionsSection extends StatelessWidget {
  final bool compact;
  final VoidCallback onContactTap;

  const _SolutionsSection({required this.compact, required this.onContactTap});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _SectionHeading(
            eyebrow: 'Çözümlerimiz',
            title: 'Zayıf akım ve bina teknolojilerinde 7 uzmanlık alanımız',
            description:
                'Konutlardan fabrikalara, ticari işletmelerden sitelere kadar her yapı için anahtar teslim donanım, montaj ve entegrasyon çözümleri sunuyoruz.',
          ),
          const SizedBox(height: 20),
          const AdaptiveFieldRow(
            maxColumns: 4,
            minItemWidth: 220,
            children: [
              _SolutionCard(
                icon: Icons.videocam_outlined,
                title: 'CCTV & Kamera Sistemleri',
                description:
                    'IP ve analog HD kameralar, NVR/DVR kayıt cihazları, gece görüşü ve akıllı video analiz çözümleri.',
              ),
              _SolutionCard(
                icon: Icons.traffic_outlined,
                title: 'Geçiş Kontrol & Bariyer',
                description:
                    'Otopark kollu bariyerleri, hızlı geçiş turnikeleri, kartlı/şifreli paneller ve yüz tanıma sistemleri.',
              ),
              _SolutionCard(
                icon: Icons.doorbell_outlined,
                title: 'Görüntülü İnterkom',
                description:
                    'Villa, site ve ofisler için IP interkom, dokunmatik monitörler ve cep telefonuyla kapı yanıtlama.',
              ),
              _SolutionCard(
                icon: Icons.home_work_outlined,
                title: 'Akıllı Ev & Otomasyon',
                description:
                    'Aydınlatma, panjur ve iklimlendirme kontrolü, su baskını ve gaz kesme otomasyonu, uzaktan yönetim.',
              ),
            ],
          ),
          const SizedBox(height: 16),
          const AdaptiveFieldRow(
            maxColumns: 3,
            minItemWidth: 240,
            children: [
              _SolutionCard(
                icon: Icons.local_fire_department_outlined,
                title: 'Yangın Algılama & Alarm',
                description:
                    'Adresli ve konvansiyonel yangın santralleri, optik duman/ısı dedektörleri ve siren altyapısı.',
              ),
              _SolutionCard(
                icon: Icons.router_outlined,
                title: 'Network & PoE Veri Ağı',
                description:
                    'Yönetilebilir PoE switch\'ler, Cat6/Cat7 yapısal kablolama, fiber optik sonlandırma ve kesintisiz ağ.',
              ),
              _SolutionCard(
                icon: Icons.tv_outlined,
                title: 'Merkezi Uydu & TV (SMATV)',
                description:
                    'Merkezi uydu santralleri, multiswitch dağıtımı, headend yayın merkezleri ve kayıpsız sinyal dağıtımı.',
              ),
            ],
          ),
          const SizedBox(height: 24),
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFFF6FAFF), Color(0xFFEFF7F4)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: AppTheme.border),
            ),
            child: AdaptiveFieldRow(
              maxColumns: 2,
              minItemWidth: 280,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.primary.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: const Text(
                        'Saha & Mühendislik Hizmeti',
                        style: TextStyle(
                          color: AppTheme.primary,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'Sahanız için en doğru çözümü birlikte projelendirelim.',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.textDark,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Keşif sonrasında binanızın ihtiyacına göre kör nokta bırakmayan ekipman listesi, kablolama metrajı ve net teslim süresi sunuyoruz.',
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.6,
                        color: AppTheme.textMedium,
                      ),
                    ),
                    const SizedBox(height: 16),
                    const _BulletLine(
                      text: 'Doğru marka & model seçimiyle gereksiz maliyetten kaçınma',
                    ),
                    const _BulletLine(
                      text: 'Standartlara uygun, etiketli ve düzenli montaj işçiliği',
                    ),
                    const _BulletLine(
                      text: 'Anahtar teslim devreye alma ve kullanıcı eğitimi',
                    ),
                    const SizedBox(height: 18),
                    FilledButton.icon(
                      onPressed: onContactTap,
                      icon: const Icon(Icons.support_agent_rounded),
                      label: const Text('Keşif & İletişim'),
                    ),
                  ],
                ),
                const _TechnicalShowcase(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ProcessSection extends StatelessWidget {
  const _ProcessSection();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: AppTheme.border),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SectionHeading(
            eyebrow: 'Nasıl Çalışıyoruz?',
            title: 'Keşiften teslime 5 adımlı mühendislik disiplini',
            description:
                'Saha işlerinde tesadüfe yer bırakmıyor; her aşamayı şeffaf, standartlara uygun ve zamanında yönetiyoruz.',
          ),
          SizedBox(height: 20),
          AdaptiveFieldRow(
            maxColumns: 5,
            minItemWidth: 190,
            children: [
              _ProcessCard(
                step: '01',
                title: 'Keşif',
                description:
                    'Yerinde inceleme yaparak güvenlik risklerini, kamera açılarını ve kablolama güzergahlarını çıkarırız.',
              ),
              _ProcessCard(
                step: '02',
                title: 'Projelendirme',
                description:
                    'Doğru ekipmanları seçer, şeffaf maliyet tablosu ve iş planı hazırlarız.',
              ),
              _ProcessCard(
                step: '03',
                title: 'Kurulum',
                description:
                    'Zayıf akım standartlarına uygun borulama, kablolama ve cihaz montajı yaparız.',
              ),
              _ProcessCard(
                step: '04',
                title: 'Devreye Alma',
                description:
                    'Sistem konfigürasyonunu, senaryo testlerini yapıp eksiksiz teslim ederiz.',
              ),
              _ProcessCard(
                step: '05',
                title: 'Servis & Bakım',
                description:
                    'Periyodik kontroller, hızlı arıza müdahalesi ve parça garantisi sağlarız.',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ReferencesSection extends StatelessWidget {
  const _ReferencesSection();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: AppTheme.border),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SectionHeading(
            eyebrow: 'Uygulama Alanları',
            title: 'Farklı sektör ve bina tiplerine özel çözümler',
            description:
                'Endüstriyel tesislerden konut projelerine kadar sahadaki ihtiyaçları doğru analiz edip anahtar teslim kuruyoruz.',
          ),
          SizedBox(height: 20),
          AdaptiveFieldRow(
            maxColumns: 3,
            minItemWidth: 250,
            children: [
              _FieldApplicationCard(
                icon: Icons.location_city_rounded,
                title: 'Siteler & Toplu Konutlar',
                detail:
                    'Görüntülü IP interkom, çevre güvenlik kameraları, plaka tanıma otopark bariyerleri ve merkezi TV santralleri.',
              ),
              _FieldApplicationCard(
                icon: Icons.factory_rounded,
                title: 'Fabrikalar & Endüstriyel Tesisler',
                detail:
                    'Geniş alan çevre güvenliği, yangın algılama sistemleri, turnikeli personel geçişi ve fiber optik ağ altyapısı.',
              ),
              _FieldApplicationCard(
                icon: Icons.business_rounded,
                title: 'Ofisler & Ticari Binalar',
                detail:
                    'Kartlı geçiş kontrolü, yapısal ağ kablolaması, PoE switch ağları, hırsız alarm ve akıllı otomasyon.',
              ),
            ],
          ),
          SizedBox(height: 20),
          AdaptiveFieldRow(
            maxColumns: 3,
            minItemWidth: 240,
            children: [
              _TrustCard(
                title: 'Marka Bağımsız Entegrasyon',
                detail:
                    'Dünya standardı üreticilerle (Hikvision, Dahua vb.) tam uyumlu mühendislik ve montaj.',
              ),
              _TrustCard(
                title: 'Mühendislik Standartlarında İşçilik',
                detail:
                    'Etiketli kablolama, düzenli rack kabin montajı ve sağlam borulama altyapısı.',
              ),
              _TrustCard(
                title: 'Satış Sonrası Kesintisiz Destek',
                detail:
                    'Sözleşmeli periyodik bakım, yedek parça temini ve yetkili teknik servis garantisi.',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ContactSection extends StatelessWidget {
  final VoidCallback onLoginTap;
  final VoidCallback onAboutTap;

  const _ContactSection({required this.onLoginTap, required this.onAboutTap});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppTheme.primaryDark, AppTheme.primary],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(30),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'İletişim ve Keşif Talebi',
            style: TextStyle(
              fontSize: 30,
              fontWeight: FontWeight.w800,
              color: Colors.white,
              height: 1.15,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Projeniz için yerinde keşif talebinde bulunmak veya teknik sorularınız için bize hemen ulaşabilirsiniz.',
            style: TextStyle(
              fontSize: 14,
              height: 1.6,
              color: Colors.white.withValues(alpha: 0.88),
            ),
          ),
          const SizedBox(height: 20),
          LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 920;
              final infoColumn = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: const [
                  _ContactCard(
                    icon: Icons.location_on_outlined,
                    title: 'Adres',
                    detail: Branding.companyAddress,
                  ),
                  SizedBox(height: 12),
                  _ContactCard(
                    icon: Icons.phone_in_talk_outlined,
                    title: 'Telefon',
                    detail: Branding.companyPhoneDisplay,
                  ),
                  SizedBox(height: 12),
                  _ContactCard(
                    icon: Icons.language_outlined,
                    title: 'Web',
                    detail: Branding.website,
                  ),
                ],
              );

              final mapPanel = Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.16),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Icon(
                            Icons.map_outlined,
                            color: Colors.white,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Ofis ve Saha Merkezi',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              SizedBox(height: 4),
                              Text(
                                'İzmir ve çevre illerde saha keşif ve montaj operasyonu',
                                style: TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12,
                                  height: 1.45,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(18),
                      child: const ContactMapEmbed(height: 250),
                    ),
                  ],
                ),
              );

              if (compact) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    infoColumn,
                    const SizedBox(height: 16),
                    mapPanel,
                  ],
                );
              }

              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 5, child: infoColumn),
                  const SizedBox(width: 16),
                  Expanded(flex: 6, child: mapPanel),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _Footer extends StatelessWidget {
  final List<_NavItemData> navItems;
  final ValueChanged<GlobalKey> onNavTap;
  final VoidCallback onLoginTap;

  const _Footer({
    required this.navItems,
    required this.onNavTap,
    required this.onLoginTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppTheme.border),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 760;

          final links = Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              for (final item in navItems)
                TextButton(
                  onPressed: () => onNavTap(item.key),
                  child: Text(
                    item.label,
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
            ],
          );

          if (compact) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _CompanyMark(),
                const SizedBox(height: 16),
                links,
                const SizedBox(height: 16),
                const Text(
                  '© 2026 Güde Teknoloji. Tüm hakları saklıdır. Güvenlik ve Bina Teknolojileri.',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppTheme.textLight,
                  ),
                ),
              ],
            );
          }

          return Row(
            children: [
              const _CompanyMark(),
              const Spacer(),
              links,
            ],
          );
        },
      ),
    );
  }
}

class _CompanyMark extends StatelessWidget {
  final bool large;

  /// true: dar alanda ad ve slogan "…" ile kısalır. Yalnız genişliği sınırlı
  /// bir yerde (ör. Flexible içinde) kullanılır.
  final bool shrinkText;

  const _CompanyMark({this.large = false, this.shrinkText = false});

  @override
  Widget build(BuildContext context) {
    final texts = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text(
          Branding.companyName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: AppTheme.textDark,
            letterSpacing: -0.2,
          ),
        ),
        Text(
          Branding.companyTagline,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 12,
            color: AppTheme.textMedium,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          height: large ? 54 : 44,
          width: (large ? 54 : 44) * Branding.logoWideAspect,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppTheme.border),
          ),
          padding: const EdgeInsets.all(3),
          child: Image.asset(Branding.logoWideAsset, fit: BoxFit.contain),
        ),
        const SizedBox(width: 12),
        if (shrinkText) Flexible(child: texts) else texts,
      ],
    );
  }
}

class _HeroVisual extends StatelessWidget {
  const _HeroVisual();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: const Color(0xFF10B981).withValues(alpha: 0.25),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.5)),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.circle, size: 8, color: Color(0xFF10B981)),
                    SizedBox(width: 6),
                    Text(
                      'CANLI ENTEGRASYON',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              // Dar ekranda "…" ile kısalır.
              const Expanded(
                child: Text(
                  'Saha Sistem Mimarisi',
                  textAlign: TextAlign.right,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          // 2x3 Grid of real security & building technology subsystems
          const Row(
            children: [
              Expanded(
                child: _SystemCard(
                  icon: Icons.videocam_outlined,
                  name: 'IP CCTV & NVR',
                  detail: '4K Kamera İzleme',
                ),
              ),
              SizedBox(width: 10),
              Expanded(
                child: _SystemCard(
                  icon: Icons.traffic_outlined,
                  name: 'Geçiş Kontrol',
                  detail: 'Bariyer & Turnike',
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Row(
            children: [
              Expanded(
                child: _SystemCard(
                  icon: Icons.doorbell_outlined,
                  name: 'IP İnterkom',
                  detail: 'Villa / Site Paneli',
                ),
              ),
              SizedBox(width: 10),
              Expanded(
                child: _SystemCard(
                  icon: Icons.router_outlined,
                  name: 'PoE & Network',
                  detail: 'Gigabit Veri Ağı',
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Row(
            children: [
              Expanded(
                child: _SystemCard(
                  icon: Icons.local_fire_department_outlined,
                  name: 'Yangın Algılama',
                  detail: 'Adresli Santral',
                ),
              ),
              SizedBox(width: 10),
              Expanded(
                child: _SystemCard(
                  icon: Icons.home_work_outlined,
                  name: 'Akıllı Bina',
                  detail: 'Aydınlatma & Senaryo',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SystemCard extends StatelessWidget {
  final IconData icon;
  final String name;
  final String detail;

  const _SystemCard({
    required this.icon,
    required this.name,
    required this.detail,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: Colors.white, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  detail,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.75),
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TechnicalShowcase extends StatelessWidget {
  const _TechnicalShowcase();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF0F2640), Color(0xFF1B4D8C)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.precision_manufacturing_outlined, color: Colors.white, size: 22),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Saha Teslim Standardı',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const _TechnicalRow(label: 'Montaj Standartı', value: 'Korumalı Spiral & Kanal'),
          const _TechnicalRow(label: 'Kablolama', value: 'Halogen-Free & Etiketli'),
          const _TechnicalRow(label: 'Kabin Düzeni', value: '19" Rack & Patch Panel'),
          const _TechnicalRow(label: 'Garanti', value: '2 Yıl İşçilik & Cihaz'),
        ],
      ),
    );
  }
}

class _TechnicalRow extends StatelessWidget {
  final String label;
  final String value;

  const _TechnicalRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 2,
            child: Text(label, style: const TextStyle(color: Colors.white70, fontSize: 13)),
          ),
          const SizedBox(width: 8),
          Flexible(
            flex: 3,
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}

class _FieldApplicationCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String detail;

  const _FieldApplicationCard({
    required this.icon,
    required this.title,
    required this.detail,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FBFD),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppTheme.primary.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(icon, color: AppTheme.primary, size: 28),
          ),
          const SizedBox(height: 16),
          Text(
            title,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: AppTheme.textDark,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            detail,
            style: const TextStyle(
              fontSize: 13,
              height: 1.55,
              color: AppTheme.textMedium,
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String description;

  const _InfoCard({
    required this.icon,
    required this.title,
    required this.description,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FBFD),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: AppTheme.primary.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: AppTheme.primary),
          ),
          const SizedBox(height: 14),
          Text(
            title,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: AppTheme.textDark,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            description,
            style: const TextStyle(
              fontSize: 13,
              height: 1.55,
              color: AppTheme.textMedium,
            ),
          ),
        ],
      ),
    );
  }
}

class _SolutionCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String description;

  const _SolutionCard({
    required this.icon,
    required this.title,
    required this.description,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFFDFEFF), Color(0xFFF2F7FC)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [AppTheme.primary, AppTheme.secondary],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(15),
            ),
            child: Icon(icon, color: Colors.white),
          ),
          const SizedBox(height: 14),
          Text(
            title,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: AppTheme.textDark,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            description,
            style: const TextStyle(
              fontSize: 13,
              height: 1.55,
              color: AppTheme.textMedium,
            ),
          ),
        ],
      ),
    );
  }
}

class _ProcessCard extends StatelessWidget {
  final String step;
  final String title;
  final String description;

  const _ProcessCard({
    required this.step,
    required this.title,
    required this.description,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FBFD),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: AppTheme.primary.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              step,
              style: const TextStyle(
                color: AppTheme.primary,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            title,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: AppTheme.textDark,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            description,
            style: const TextStyle(
              fontSize: 13,
              height: 1.55,
              color: AppTheme.textMedium,
            ),
          ),
        ],
      ),
    );
  }
}

class _TrustCard extends StatelessWidget {
  final String title;
  final String detail;

  const _TrustCard({required this.title, required this.detail});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FBFD),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.verified_outlined, color: AppTheme.primary),
          const SizedBox(height: 12),
          Text(
            title,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: AppTheme.textDark,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            detail,
            style: const TextStyle(
              fontSize: 13,
              height: 1.55,
              color: AppTheme.textMedium,
            ),
          ),
        ],
      ),
    );
  }
}

class _ContactCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String detail;

  const _ContactCard({
    required this.icon,
    required this.title,
    required this.detail,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: Colors.white, size: 24),
          const SizedBox(height: 14),
          Text(
            title,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            detail,
            style: TextStyle(
              fontSize: 13,
              height: 1.55,
              color: Colors.white.withValues(alpha: 0.88),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionHeading extends StatelessWidget {
  final String eyebrow;
  final String title;
  final String description;

  const _SectionHeading({
    required this.eyebrow,
    required this.title,
    required this.description,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: AppTheme.primary.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            eyebrow,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppTheme.primary,
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          title,
          style: const TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w800,
            color: AppTheme.textDark,
            height: 1.2,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          description,
          style: const TextStyle(
            fontSize: 14,
            height: 1.6,
            color: AppTheme.textMedium,
          ),
        ),
      ],
    );
  }
}

class _SectionAnchor extends StatelessWidget {
  final Widget child;

  const _SectionAnchor({super.key, required this.child});

  @override
  Widget build(BuildContext context) => child;
}

class _BulletLine extends StatelessWidget {
  final String text;

  const _BulletLine({required this.text});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 4),
            child: Icon(
              Icons.check_circle_rounded,
              size: 16,
              color: AppTheme.secondary,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 13,
                color: AppTheme.textDark,
                height: 1.45,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
