import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:intl/intl.dart';

import '../../../core/app_theme.dart';
import '../../../core/product_search.dart';
import '../../../models/product.dart';

/// Satırın arama kutusuna dışarıdan odak istemek için sinyal.
///
/// Uzun ömürlü bir FocusNode'u [RawAutocomplete]'e vermek yerine kullanılır:
/// Flutter 3.41'de RawAutocomplete, dışarıdan verilen FocusNode'a eklediği
/// dinleyiciyi dispose'da kaldırmıyor; alan yeniden yaratıldıkça dinleyici
/// sızıyor ve sonraki odak değişiminde assertion üretiyor.
class SearchFocusRequest extends ChangeNotifier {
  void request() => notifyListeners();
}

/// Teklif satırında yazarak ürün bulma alanı.
///
/// Klavye: yaz → ↑/↓ → Enter. Fare ile listeden tıklanabilir.
/// Ürün seçmeden bırakılırsa satır manuel kalem olarak kalır; seçili ürünün
/// bağlantısı ✕ ile kaldırılabilir (satırdaki değerler korunur).
class ProductSearchField extends StatefulWidget {
  final List<Product> products;
  final Product? selected;
  final ValueChanged<Product> onSelected;
  final VoidCallback onClear;
  final SearchFocusRequest? focusRequest;

  const ProductSearchField({
    super.key,
    required this.products,
    required this.selected,
    required this.onSelected,
    required this.onClear,
    this.focusRequest,
  });

  @override
  State<ProductSearchField> createState() => _ProductSearchFieldState();
}

class _ProductSearchFieldState extends State<ProductSearchField> {
  static final _price = NumberFormat('#,##0.##', 'tr_TR');

  late final TextEditingController _controller = TextEditingController(
    text: widget.selected?.selectionLabel ?? '',
  );
  final FocusNode _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocusChange);
    widget.focusRequest?.addListener(_requestFocus);
  }

  void _requestFocus() => _focus.requestFocus();

  @override
  void didUpdateWidget(covariant ProductSearchField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusRequest != widget.focusRequest) {
      oldWidget.focusRequest?.removeListener(_requestFocus);
      widget.focusRequest?.addListener(_requestFocus);
    }
    if (oldWidget.selected?.id != widget.selected?.id && !_focus.hasFocus) {
      _controller.text = widget.selected?.selectionLabel ?? '';
    }
  }

  void _onFocusChange() {
    if (_focus.hasFocus) {
      // Seçili ürün varken yazmaya başlamak etiketi değiştirir, eklemez.
      _controller.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _controller.text.length,
      );
    } else {
      // Yarım kalan arama metni satırda kafa karıştırmasın.
      _controller.text = widget.selected?.selectionLabel ?? '';
    }
  }

  @override
  void dispose() {
    widget.focusRequest?.removeListener(_requestFocus);
    _focus.removeListener(_onFocusChange);
    _focus.dispose();
    _controller.dispose();
    super.dispose();
  }

  Iterable<Product> _options(TextEditingValue value) {
    final query = value.text.trim();
    final selected = widget.selected;
    if (query.isEmpty ||
        (selected != null && query == selected.selectionLabel)) {
      return const [];
    }
    return searchProducts(widget.products, query);
  }

  String _priceLabel(Product product) {
    final price = product.listPrice ?? product.servicePriceUsd;
    if (price <= 0) return '';
    return '${_price.format(price)} ${product.priceCurrency}';
  }

  @override
  Widget build(BuildContext context) {
    return RawAutocomplete<Product>(
      textEditingController: _controller,
      focusNode: _focus,
      displayStringForOption: (product) => product.selectionLabel,
      optionsBuilder: _options,
      onSelected: widget.onSelected,
      fieldViewBuilder: (context, controller, focusNode, onFieldSubmitted) {
        return TextField(
          controller: controller,
          focusNode: focusNode,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => onFieldSubmitted(),
          decoration: InputDecoration(
            labelText: 'Ürün ara',
            hintText: 'Model, marka veya ürün adı yazın',
            prefixIcon: const Icon(Icons.search_rounded),
            suffixIcon: widget.selected == null
                ? null
                : IconButton(
                    tooltip: 'Ürün bağlantısını kaldır (manuel kalem)',
                    icon: const Icon(Icons.close_rounded, size: 18),
                    onPressed: () {
                      controller.clear();
                      widget.onClear();
                    },
                  ),
          ),
        );
      },
      optionsViewBuilder: (context, onSelected, options) {
        return Align(
          alignment: Alignment.topLeft,
          child: Material(
            elevation: 6,
            borderRadius: BorderRadius.circular(12),
            clipBehavior: Clip.antiAlias,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 320),
              child: ListView.builder(
                padding: EdgeInsets.zero,
                shrinkWrap: true,
                itemCount: options.length,
                itemBuilder: (context, index) {
                  final product = options.elementAt(index);
                  final highlighted =
                      AutocompleteHighlightedOption.of(context) == index;
                  if (highlighted) {
                    SchedulerBinding.instance.addPostFrameCallback((_) {
                      if (context.mounted) {
                        Scrollable.ensureVisible(context, alignment: 0.5);
                      }
                    });
                  }
                  final price = _priceLabel(product);
                  return InkWell(
                    onTap: () => onSelected(product),
                    child: Container(
                      color: highlighted
                          ? AppTheme.primary.withValues(alpha: 0.10)
                          : null,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  product.catalogHeadline,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.textDark,
                                  ),
                                ),
                                if (product.catalogSubtitle.isNotEmpty)
                                  Text(
                                    product.catalogSubtitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: AppTheme.textMedium,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          if (price.isNotEmpty) ...[
                            const SizedBox(width: 12),
                            Text(
                              price,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.textMedium,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        );
      },
    );
  }
}
