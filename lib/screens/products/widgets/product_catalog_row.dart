import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/app_theme.dart';
import '../../../models/product.dart';
import '../../../widgets/products/product_image.dart';
import '../../widgets/action_menu_row.dart';

enum ProductRowAction { open, edit, deactivate, activate }

/// Katalogdaki tek ürün satırı: "Marka · Model" başlığı, kısa ürün adı,
/// kategori, fiyat ve stok/durum bilgisi. Dahili SKU/hash kullanıcıya
/// gösterilmez.
///
/// Etkileşim: tek tık → detay, çift tık → düzenle, sağ tık ve ⋮ → menü.
/// Yıkıcı bir işlem tek tıkla tetiklenmez; "Pasife Al" onay ister (üst ekran).
class ProductCatalogRow extends StatelessWidget {
  static final _money = NumberFormat('#,##0.00', 'tr_TR');
  static final _qty = NumberFormat('#,##0.##', 'tr_TR');

  /// Bu genişliğin altında satır dikey (mobil/dar pencere) düzene geçer.
  static const wideBreakpoint = 760.0;

  final Product product;
  final ValueChanged<ProductRowAction> onAction;

  const ProductCatalogRow({
    super.key,
    required this.product,
    required this.onAction,
  });

  List<PopupMenuEntry<ProductRowAction>> _menuItems() => [
    const PopupMenuItem(
      value: ProductRowAction.open,
      child: ActionMenuRow(
        icon: Icons.visibility_outlined,
        label: 'Ürünü Göster',
      ),
    ),
    const PopupMenuItem(
      value: ProductRowAction.edit,
      child: ActionMenuRow(icon: Icons.edit_outlined, label: 'Düzenle'),
    ),
    if (product.isActive)
      const PopupMenuItem(
        value: ProductRowAction.deactivate,
        child: ActionMenuRow(
          icon: Icons.visibility_off_outlined,
          label: 'Pasife Al',
          color: Color(0xFFEF4444),
        ),
      )
    else
      const PopupMenuItem(
        value: ProductRowAction.activate,
        child: ActionMenuRow(
          icon: Icons.check_circle_outline,
          label: 'Aktif Yap',
        ),
      ),
  ];

  Future<void> _showContextMenu(BuildContext context, Offset position) async {
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
    final selected = await showMenu<ProductRowAction>(
      context: context,
      position: RelativeRect.fromRect(
        position & const Size(1, 1),
        Offset.zero & overlay.size,
      ),
      items: _menuItems(),
    );
    if (selected != null) onAction(selected);
  }

  String get _categoryText => product.taxonomyPath.isNotEmpty
      ? product.taxonomyPath
      : (product.category ?? '').trim();

  bool get _hasImage =>
      resolveProductImage(productImageSources(product)) != null;

  Widget _image() =>
      ProductImage(product: product, size: 44, showPlaceholder: false);

  Widget _title({int? maxLines}) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        product.catalogHeadline,
        maxLines: maxLines,
        overflow: maxLines == null ? null : TextOverflow.ellipsis,
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          color: AppTheme.textDark,
        ),
      ),
      if (product.catalogSubtitle.isNotEmpty)
        Text(
          product.catalogSubtitle,
          maxLines: maxLines,
          overflow: maxLines == null ? null : TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 12, color: AppTheme.textMedium),
        ),
    ],
  );

  Widget _meta(IconData icon, String text, {Color? color}) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 13, color: color ?? AppTheme.textLight),
      const SizedBox(width: 4),
      Flexible(
        child: Text(
          text,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 12, color: color ?? AppTheme.textMedium),
        ),
      ),
    ],
  );

  List<Widget> _priceMeta() => [
    _meta(
      Icons.payments_outlined,
      'Servis: ${_money.format(product.servicePriceUsd)} ${product.priceCurrency}',
    ),
    _meta(
      Icons.storefront_outlined,
      'Site: ${_money.format(product.sitePriceUsd)} ${product.priceCurrency}',
    ),
    if (product.listPrice != null)
      _meta(
        Icons.sell_outlined,
        'Liste: ${_money.format(product.listPrice)} ${product.priceCurrency}',
      ),
  ];

  Widget _stockMeta() {
    if (!product.trackInventory) {
      return _meta(Icons.inventory_2_outlined, 'Stok takibi kapalı');
    }
    return _meta(
      product.isLowStock
          ? Icons.warning_amber_outlined
          : Icons.inventory_outlined,
      'Stok: ${_qty.format(product.stockQuantity)}',
      color: product.isLowStock ? const Color(0xFFEF4444) : null,
    );
  }

  Widget _badges() => Wrap(
    spacing: 6,
    runSpacing: 4,
    children: [
      _Badge(
        label: product.isActive ? 'Aktif' : 'Pasif',
        color: product.isActive ? AppTheme.success : AppTheme.textLight,
      ),
      if (product.isLowStock)
        const _Badge(label: 'Kritik Stok', color: Color(0xFFEF4444)),
    ],
  );

  Widget _menuButton() => PopupMenuButton<ProductRowAction>(
    icon: const Icon(Icons.more_vert_rounded, size: 20),
    tooltip: 'Ürün işlemleri',
    padding: EdgeInsets.zero,
    onSelected: onAction,
    itemBuilder: (_) => _menuItems(),
  );

  Widget _wide() {
    final image = _hasImage;
    return Row(
      children: [
        if (image) ...[_image(), const SizedBox(width: 12)],
        Expanded(flex: 5, child: _title(maxLines: 1)),
        const SizedBox(width: 12),
        Expanded(
          flex: 3,
          child: Text(
            _categoryText,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, color: AppTheme.textMedium),
          ),
        ),
        const SizedBox(width: 12),
        SizedBox(
          width: 180,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: _priceMeta(),
          ),
        ),
        const SizedBox(width: 12),
        SizedBox(
          width: 120,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [_stockMeta(), const SizedBox(height: 4), _badges()],
          ),
        ),
      ],
    );
  }

  Widget _narrow() {
    final image = _hasImage;
    final description = (product.offerDescription ?? '').trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (image) ...[_image(), const SizedBox(width: 10)],
            Expanded(child: _title()),
          ],
        ),
        if (_categoryText.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            _categoryText,
            style: const TextStyle(fontSize: 12, color: AppTheme.textMedium),
          ),
        ],
        if (description.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            description,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, color: AppTheme.textMedium),
          ),
        ],
        const SizedBox(height: 6),
        Wrap(
          spacing: 10,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [..._priceMeta(), _stockMeta(), _badges()],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    // Çift tık yalnız satır gövdesinde dinlenir. ⋮ menü düğmesi bunun dışında
    // tutulur; aksi halde çift-tık zaman aşımı yüzünden dokunuşu gecikirdi.
    return Card(
      margin: EdgeInsets.zero,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= wideBreakpoint;
          return Row(
            crossAxisAlignment: wide
                ? CrossAxisAlignment.center
                : CrossAxisAlignment.start,
            children: [
              Expanded(
                child: InkWell(
                  borderRadius: const BorderRadius.horizontal(
                    left: Radius.circular(16),
                  ),
                  onTap: () => onAction(ProductRowAction.open),
                  onDoubleTap: () => onAction(ProductRowAction.edit),
                  onSecondaryTapUp: (details) =>
                      _showContextMenu(context, details.globalPosition),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
                    child: wide ? _wide() : _narrow(),
                  ),
                ),
              ),
              _menuButton(),
              const SizedBox(width: 4),
            ],
          );
        },
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  final String label;
  final Color color;

  const _Badge({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}
