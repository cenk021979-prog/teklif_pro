import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/app_theme.dart';
import '../../core/browser_file_download.dart';
import '../../core/desktop_file_saver.dart';
import '../../core/file_reader_helper.dart';
import '../../core/product_search.dart';
import '../../models/product.dart';
import '../../providers/auth_provider.dart';
import '../../providers/product_provider.dart';
import '../../services/product_excel_service.dart';
import '../../services/product_service.dart';
import '../../widgets/products/product_image.dart';
import '../widgets/action_menu_row.dart';
import '../widgets/app_bar.dart';
import '../widgets/app_drawer.dart';
import '../widgets/destructive_confirm_dialog.dart';
import '../widgets/app_shell.dart';
import 'widgets/catalog_import_preview_dialog.dart';

enum _ProductSort { newest, name, servicePrice, sitePrice, stock }

class ProductsScreen extends StatefulWidget {
  const ProductsScreen({super.key});

  @override
  State<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends State<ProductsScreen> {
  final _money = NumberFormat('#,##0.00', 'tr_TR');
  final _qty = NumberFormat('#,##0.##', 'tr_TR');
  final _date = DateFormat('dd.MM.yyyy HH:mm');
  final _searchController = TextEditingController();
  Timer? _searchDebounce;

  String _query = '';
  String _selectedType = 'all';
  String _selectedStatus = 'all';
  String _selectedCategory = 'all';
  String _selectedSubCategory = 'all';
  String _selectedDeviceType = 'all';
  _ProductSort _sort = _ProductSort.newest;

  @override
  void initState() {
    super.initState();
    _searchController.addListener(_handleSearchChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        final provider = context.read<ProductProvider>();
        provider.search('');
        provider.load();
      }
    });
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController
      ..removeListener(_handleSearchChanged)
      ..dispose();
    super.dispose();
  }

  void _handleSearchChanged() {
    final next = _searchController.text.trim();
    if (next == _query) {
      return;
    }
    setState(() => _query = next);
    _searchDebounce?.cancel();
    if (next.isEmpty) {
      context.read<ProductProvider>().search('');
    } else {
      _searchDebounce = Timer(const Duration(milliseconds: 300), () {
        if (mounted) context.read<ProductProvider>().search(next);
      });
    }
  }

  Future<void> _confirmDelete(Product product) async {
    final confirmed = await showDestructiveConfirmDialog(
      context,
      title: 'Ürünü Sil',
      message:
          '${product.name} ürün kaydını silmek istediğinizden emin misiniz?',
    );
    if (!confirmed || !mounted) {
      return;
    }
    await context.read<ProductProvider>().delete(product.id);
  }

  Future<void> _exportCatalogExcel({
    required bool onlyFiltered,
    required List<Product> allProducts,
    required List<Product> filteredProducts,
  }) async {
    final targetProducts = onlyFiltered ? filteredProducts : allProducts;
    if (targetProducts.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Dışa aktarılacak ürün bulunamadı.')),
      );
      return;
    }

    final auth = context.read<AuthProvider>();
    final companyName = auth.user?.companyName;
    try {
      final subtitle = onlyFiltered
          ? 'Filtrelenmiş Liste • ${_date.format(DateTime.now())} • Toplam: ${targetProducts.length} Ürün'
          : null;
      final bytes = ProductExcelService.buildCatalogXlsx(
        products: targetProducts,
        companyName: companyName,
        subtitle: subtitle,
      );
      final filename = ProductExcelService.safeCatalogFileName(
        isFiltered: onlyFiltered,
        count: targetProducts.length,
      );

      if (kIsWeb) {
        final downloaded = await downloadFile(
          bytes,
          filename,
          mimeType:
              'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                downloaded
                    ? 'Katalog Excel dosyası indirildi: $filename'
                    : 'Katalog Excel dosyası indirilemedi',
              ),
            ),
          );
        }
      } else {
        final savedPath = await DesktopFileSaver.saveFileToDownloads(
          bytes,
          filename,
        );
        if (mounted) {
          if (savedPath != null) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Katalog Excel dosyası kaydedildi: $savedPath'),
                action: SnackBarAction(
                  label: 'Aç',
                  onPressed: () => DesktopFileSaver.openFile(savedPath),
                ),
                duration: const Duration(seconds: 6),
              ),
            );
          } else {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Katalog Excel dosyası kaydedilemedi')),
            );
          }
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Excel oluşturulurken hata oluştu: $e')),
        );
      }
    }
  }

  Future<void> _downloadImportTemplate() async {
    try {
      final bytes = ProductExcelService.buildTemplateXlsx();
      const filename = ProductExcelService.templateFileName;

      if (kIsWeb) {
        final downloaded = await downloadFile(
          bytes,
          filename,
          mimeType:
              'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                downloaded
                    ? 'Aktarım şablonu indirildi: $filename'
                    : 'Aktarım şablonu indirilemedi',
              ),
            ),
          );
        }
      } else {
        final savedPath = await DesktopFileSaver.saveFileToDownloads(
          bytes,
          filename,
        );
        if (mounted) {
          if (savedPath != null) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Aktarım şablonu kaydedildi: $savedPath'),
                action: SnackBarAction(
                  label: 'Aç',
                  onPressed: () => DesktopFileSaver.openFile(savedPath),
                ),
                duration: const Duration(seconds: 6),
              ),
            );
          } else {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Aktarım şablonu kaydedilemedi')),
            );
          }
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Şablon oluşturulurken hata oluştu: $e')),
        );
      }
    }
  }

  Future<void> _importCatalogExcel() async {
    try {
      final file = await FileReaderHelper.pickExcelFile();
      if (file == null) return;

      if (!mounted) return;
      // Show loading indicator dialog while analyzing
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => const Center(
          child: Card(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 16),
                  Text('Excel dosyası inceleniyor ve önizleme hazırlanıyor...'),
                ],
              ),
            ),
          ),
        ),
      );

      final b64 = base64Encode(file.bytes);
      final productService = ProductService();
      final previewReport = await productService.importPreview(
        fileBytesBase64: b64,
        filename: file.name,
      );

      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).pop(); // dismiss loading dialog

      final applied = await CatalogImportPreviewDialog.show(
        context,
        previewReport: previewReport,
        filename: file.name,
      );

      if (applied == true && mounted) {
        // Refresh the catalog
        final provider = context.read<ProductProvider>();
        await provider.load();
        if (_query.isNotEmpty) {
          await provider.search(_query);
        }
      }
    } catch (e) {
      if (mounted) {
        // Dismiss loading if still showing
        Navigator.of(context, rootNavigator: true).maybePop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Excel dosyası okunurken hata oluştu: $e')),
        );
      }
    }
  }

  void _clearFilters() {
    _searchController.clear();
    setState(() {
      _query = '';
      _selectedType = 'all';
      _selectedStatus = 'all';
      _selectedCategory = 'all';
      _selectedSubCategory = 'all';
      _selectedDeviceType = 'all';
      _sort = _ProductSort.newest;
    });
  }

  bool get _hasActiveFilters =>
      _query.isNotEmpty ||
      _selectedType != 'all' ||
      _selectedStatus != 'all' ||
      _selectedCategory != 'all' ||
      _selectedSubCategory != 'all' ||
      _selectedDeviceType != 'all' ||
      _sort != _ProductSort.newest;

  int get _activeFilterCount {
    var count = 0;
    if (_query.isNotEmpty) count++;
    if (_selectedType != 'all') count++;
    if (_selectedStatus != 'all') count++;
    if (_selectedCategory != 'all') count++;
    if (_selectedSubCategory != 'all') count++;
    if (_selectedDeviceType != 'all') count++;
    if (_sort != _ProductSort.newest) count++;
    return count;
  }

  List<String> _categories(List<Product> items) {
    final values =
        items
            .map((item) => item.category?.trim() ?? '')
            .where((item) => item.isNotEmpty)
            .toSet()
            .toList()
          ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return values;
  }

  List<String> _subCategoriesFor(List<Product> items) {
    final source = _selectedCategory == 'all'
        ? items
        : items.where((p) => (p.category?.trim() ?? '') == _selectedCategory);
    final values =
        source
            .map((p) => p.subCategory?.trim() ?? '')
            .where((s) => s.isNotEmpty)
            .toSet()
            .toList()
          ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return values;
  }

  List<String> _deviceTypesFor(List<Product> items) {
    final source = items.where((p) {
      if (_selectedCategory != 'all' &&
          (p.category?.trim() ?? '') != _selectedCategory) {
        return false;
      }
      if (_selectedSubCategory != 'all' &&
          (p.subCategory?.trim() ?? '') != _selectedSubCategory) {
        return false;
      }
      return true;
    });
    final values =
        source
            .map((p) => p.deviceType?.trim() ?? '')
            .where((s) => s.isNotEmpty)
            .toSet()
            .toList()
          ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return values;
  }

  bool _matchesQuery(Product product) {
    if (_query.isEmpty) {
      return true;
    }

    return matchesProductSearch(product, _query);
  }

  List<Product> _filteredProducts(List<Product> items) {
    final filtered = items.where((product) {
      if (!_matchesQuery(product)) {
        return false;
      }

      if (_selectedType != 'all' && product.productType != _selectedType) {
        return false;
      }

      if (_selectedCategory != 'all' &&
          (product.category?.trim() ?? '') != _selectedCategory) {
        return false;
      }

      if (_selectedSubCategory != 'all' &&
          (product.subCategory?.trim() ?? '') != _selectedSubCategory) {
        return false;
      }

      if (_selectedDeviceType != 'all' &&
          (product.deviceType?.trim() ?? '') != _selectedDeviceType) {
        return false;
      }

      if (_selectedStatus == 'active' && !product.isActive) {
        return false;
      }

      if (_selectedStatus == 'inactive' && product.isActive) {
        return false;
      }

      if (_selectedStatus == 'low_stock' && !product.isLowStock) {
        return false;
      }

      if (_selectedStatus == 'tracked' && !product.trackInventory) {
        return false;
      }

      return true;
    }).toList();

    if (_sort == _ProductSort.newest) {
      filtered.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    } else if (_sort == _ProductSort.name) {
      filtered.sort(
        (a, b) => normalizeProductSearch(
          a.catalogName,
        ).compareTo(normalizeProductSearch(b.catalogName)),
      );
    } else if (_sort == _ProductSort.servicePrice) {
      filtered.sort((a, b) => b.servicePriceUsd.compareTo(a.servicePriceUsd));
    } else if (_sort == _ProductSort.sitePrice) {
      filtered.sort((a, b) => b.sitePriceUsd.compareTo(a.sitePriceUsd));
    } else {
      filtered.sort((a, b) => b.stockQuantity.compareTo(a.stockQuantity));
    }

    return filtered;
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<ProductProvider>();
    final categories = _categories(provider.items);
    final subCategories = _subCategoriesFor(provider.items);
    final deviceTypes = _deviceTypesFor(provider.items);
    final searchResults = provider.searchQuery == _query
        ? provider.searchItems
        : null;
    final filteredItems = _filteredProducts(searchResults ?? provider.items);

    return Scaffold(
      appBar: AppOperationAppBar(
        title: 'Ürün Kataloğu (${filteredItems.length})',
        parentTitle: 'Panel',
        parentRoute: '/panel',
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert),
            tooltip: 'Katalog İşlemleri',
            onSelected: (action) {
              if (action == 'export_all') {
                _exportCatalogExcel(
                  onlyFiltered: false,
                  allProducts: provider.items,
                  filteredProducts: filteredItems,
                );
              } else if (action == 'export_filtered') {
                _exportCatalogExcel(
                  onlyFiltered: true,
                  allProducts: provider.items,
                  filteredProducts: filteredItems,
                );
              } else if (action == 'download_template') {
                _downloadImportTemplate();
              } else if (action == 'import_excel') {
                _importCatalogExcel();
              }
            },
            itemBuilder: (context) => [
              const PopupMenuItem(
                value: 'import_excel',
                child: ListTile(
                  dense: true,
                  leading: Icon(
                    Icons.file_upload_outlined,
                    color: Colors.indigo,
                  ),
                  title: Text('Excel\'den Ürün Aktar (.xlsx)'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              const PopupMenuDivider(),
              const PopupMenuItem(
                value: 'export_all',
                child: ListTile(
                  dense: true,
                  leading: Icon(
                    Icons.table_chart_outlined,
                    color: AppTheme.primary,
                  ),
                  title: Text('Kataloğu Excel\'e Aktar (.xlsx)'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              if (filteredItems.length != provider.items.length)
                PopupMenuItem(
                  value: 'export_filtered',
                  child: ListTile(
                    dense: true,
                    leading: const Icon(
                      Icons.filter_alt_outlined,
                      color: AppTheme.primary,
                    ),
                    title: Text(
                      'Filtrelenenleri Excel\'e Aktar (${filteredItems.length} ürün)',
                    ),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              const PopupMenuDivider(),
              const PopupMenuItem(
                value: 'download_template',
                child: ListTile(
                  dense: true,
                  leading: Icon(
                    Icons.file_download_outlined,
                    color: Colors.teal,
                  ),
                  title: Text('Excel Aktarım Şablonu İndir'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ],

          ),
        ],
      ),
      endDrawer: const AppDrawer(currentRoute: '/products'),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.go('/products/new'),
        icon: const Icon(Icons.inventory_2_outlined),
        label: const Text('Yeni Ürün'),
      ),
      body: provider.loading && provider.items.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : provider.error != null && provider.items.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(provider.error!, textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: provider.load,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Tekrar Dene'),
                    ),
                  ],
                ),
              ),
            )
          : provider.items.isEmpty && _query.isEmpty
          ? _EmptyState(
              icon: Icons.inventory_2_outlined,
              message: 'Henüz ürün eklenmedi',
              actionLabel: 'Ürün Ekle',
              onAction: () => context.go('/products/new'),
            )
          : RefreshIndicator(
              onRefresh: () async {
                await provider.load();
                if (_query.isNotEmpty) await provider.search(_query);
              },
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                children: [
                  _FilterCard(
                    searchController: _searchController,
                    totalCount: provider.items.length,
                    filteredCount: filteredItems.length,
                    selectedType: _selectedType,
                    selectedStatus: _selectedStatus,
                    selectedCategory: _selectedCategory,
                    selectedSubCategory: _selectedSubCategory,
                    selectedDeviceType: _selectedDeviceType,
                    sort: _sort,
                    categories: categories,
                    subCategories: subCategories,
                    deviceTypes: deviceTypes,
                    activeFilterCount: _activeFilterCount,
                    hasActiveFilters: _hasActiveFilters,
                    onTypeChanged: (value) =>
                        setState(() => _selectedType = value),
                    onStatusChanged: (value) =>
                        setState(() => _selectedStatus = value),
                    onCategoryChanged: (value) => setState(() {
                      _selectedCategory = value;
                      _selectedSubCategory = 'all';
                      _selectedDeviceType = 'all';
                    }),
                    onSubCategoryChanged: (value) => setState(() {
                      _selectedSubCategory = value;
                      _selectedDeviceType = 'all';
                    }),
                    onDeviceTypeChanged: (value) =>
                        setState(() => _selectedDeviceType = value),
                    onSortChanged: (value) => setState(() => _sort = value),
                    onClear: _clearFilters,
                  ),
                  const SizedBox(height: 14),
                  if (provider.searching || provider.loading)
                    const LinearProgressIndicator(),
                  if (provider.searchError != null && _query.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                        'Sunucuda arama yapılamadı. Yüklenen katalog gösteriliyor. '
                        '${provider.searchError}',
                        style: const TextStyle(color: AppTheme.danger),
                      ),
                    ),
                  if (filteredItems.isEmpty)
                    _FilteredEmptyState(
                      hasActiveFilters: _hasActiveFilters,
                      onClear: _clearFilters,
                    )
                  else
                    ...List.generate(filteredItems.length, (index) {
                      final product = filteredItems[index];
                      return Padding(
                        padding: EdgeInsets.only(
                          bottom: index == filteredItems.length - 1 ? 88 : 10,
                        ),
                        child: Card(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(24),
                            onTap: () =>
                                context.push('/products/${product.id}'),
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  ProductImage(product: product),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Wrap(
                                          spacing: 8,
                                          runSpacing: 8,
                                          crossAxisAlignment:
                                              WrapCrossAlignment.center,
                                          children: [
                                            Text(
                                              product.catalogName,
                                              style: const TextStyle(
                                                fontSize: 15,
                                                fontWeight: FontWeight.w700,
                                                color: AppTheme.textDark,
                                              ),
                                            ),
                                            _ChipLabel(label: product.sku),
                                            if (product.taxonomyPath.isNotEmpty)
                                              _ChipLabel(
                                                label: product.taxonomyPath,
                                                color: const Color(0xFF0F766E),
                                              )
                                            else if ((product.category ?? '')
                                                .isNotEmpty)
                                              _ChipLabel(
                                                label: product.category!,
                                                color: const Color(0xFF0F766E),
                                              ),
                                          ],
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          [
                                            product.typeLabel,
                                            if ((product.brand ?? '')
                                                .isNotEmpty)
                                              product.brand!,
                                            'Birim: ${product.unit}',
                                          ].join(' • '),
                                          style: const TextStyle(
                                            fontSize: 12,
                                            color: AppTheme.textMedium,
                                          ),
                                        ),
                                        const SizedBox(height: 8),
                                        if ((product.offerDescription ?? '')
                                            .trim()
                                            .isNotEmpty) ...[
                                          Text(
                                            product.offerDescription!,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 12,
                                              color: AppTheme.textMedium,
                                            ),
                                          ),
                                          const SizedBox(height: 8),
                                        ],
                                        Wrap(
                                          spacing: 10,
                                          runSpacing: 6,
                                          children: [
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
                                            if ((product.supplier ?? '')
                                                .isNotEmpty)
                                              _meta(
                                                Icons.local_shipping_outlined,
                                                product.supplier!,
                                              ),
                                            _meta(
                                              Icons.percent_outlined,
                                              'KDV %${_qty.format(product.vatRate)}',
                                            ),
                                            if (product.trackInventory)
                                              _meta(
                                                product.isLowStock
                                                    ? Icons
                                                          .warning_amber_outlined
                                                    : Icons.inventory_outlined,
                                                'Stok: ${_qty.format(product.stockQuantity)}',
                                                color: product.isLowStock
                                                    ? const Color(0xFFEF4444)
                                                    : AppTheme.textMedium,
                                              )
                                            else
                                              _meta(
                                                Icons.inventory_2_outlined,
                                                'Stok takibi kapalı',
                                              ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      PopupMenuButton<String>(
                                        icon: const Icon(
                                          Icons.more_vert_rounded,
                                        ),
                                        tooltip: 'Ürün işlemleri',
                                        onSelected: (selected) {
                                          if (selected == 'show') {
                                            context.push(
                                              '/products/${product.id}',
                                            );
                                          } else if (selected == 'edit') {
                                            context.go(
                                              '/products/${product.id}/edit',
                                            );
                                          } else if (selected == 'delete') {
                                            _confirmDelete(product);
                                          }
                                        },
                                        itemBuilder: (_) => const [
                                          PopupMenuItem(
                                            value: 'show',
                                            child: ActionMenuRow(
                                              icon: Icons.visibility_outlined,
                                              label: 'Ürünü Göster',
                                            ),
                                          ),
                                          PopupMenuItem(
                                            value: 'edit',
                                            child: ActionMenuRow(
                                              icon: Icons.edit_outlined,
                                              label: 'Düzenle',
                                            ),
                                          ),
                                          PopupMenuItem(
                                            value: 'delete',
                                            child: ActionMenuRow(
                                              icon: Icons.delete_outline,
                                              label: 'Sil',
                                              color: Color(0xFFEF4444),
                                            ),
                                          ),
                                        ],
                                      ),
                                      _StatusBadge(
                                        label: product.isActive
                                            ? 'Aktif'
                                            : 'Pasif',
                                        color: product.isActive
                                            ? AppTheme.success
                                            : AppTheme.textLight,
                                      ),
                                      if (product.isLowStock) ...[
                                        const SizedBox(height: 8),
                                        const _StatusBadge(
                                          label: 'Kritik Stok',
                                          color: Color(0xFFEF4444),
                                        ),
                                      ],
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                ],
              ),
            ),
    );
  }

  Widget _meta(IconData icon, String text, {Color? color}) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 14, color: color ?? AppTheme.textLight),
      const SizedBox(width: 4),
      Flexible(
        child: Text(
          text,
          style: TextStyle(fontSize: 12, color: color ?? AppTheme.textMedium),
        ),
      ),
    ],
  );
}

class _FilterCard extends StatelessWidget {
  final TextEditingController searchController;
  final int totalCount;
  final int filteredCount;
  final String selectedType;
  final String selectedStatus;
  final String selectedCategory;
  final String selectedSubCategory;
  final String selectedDeviceType;
  final _ProductSort sort;
  final List<String> categories;
  final List<String> subCategories;
  final List<String> deviceTypes;
  final int activeFilterCount;
  final bool hasActiveFilters;
  final ValueChanged<String> onTypeChanged;
  final ValueChanged<String> onStatusChanged;
  final ValueChanged<String> onCategoryChanged;
  final ValueChanged<String> onSubCategoryChanged;
  final ValueChanged<String> onDeviceTypeChanged;
  final ValueChanged<_ProductSort> onSortChanged;
  final VoidCallback onClear;

  const _FilterCard({
    required this.searchController,
    required this.totalCount,
    required this.filteredCount,
    required this.selectedType,
    required this.selectedStatus,
    required this.selectedCategory,
    required this.selectedSubCategory,
    required this.selectedDeviceType,
    required this.sort,
    required this.categories,
    required this.subCategories,
    required this.deviceTypes,
    required this.activeFilterCount,
    required this.hasActiveFilters,
    required this.onTypeChanged,
    required this.onStatusChanged,
    required this.onCategoryChanged,
    required this.onSubCategoryChanged,
    required this.onDeviceTypeChanged,
    required this.onSortChanged,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final summaryColor = filteredCount == 0
        ? AppTheme.danger
        : AppTheme.textMedium;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Ürün Bul',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.textDark,
                    ),
                  ),
                ),
                if (hasActiveFilters)
                  _ChipLabel(
                    label: '$activeFilterCount aktif filtre',
                    color: const Color(0xFF0F766E),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '$filteredCount sonuç gösteriliyor • toplam $totalCount ürün',
              style: TextStyle(fontSize: 13, color: summaryColor),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: searchController,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                labelText: 'Ürün ara',
                hintText: 'Örn: hikvision dış kamera — sözcük sırası önemsiz',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: searchController.text.isEmpty
                    ? null
                    : IconButton(
                        onPressed: onClear,
                        icon: const Icon(Icons.close_rounded),
                        tooltip: 'Filtreleri temizle',
                      ),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Ürün Türü',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppTheme.textMedium,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _FilterChipButton(
                  label: 'Tümü',
                  selected: selectedType == 'all',
                  onSelected: () => onTypeChanged('all'),
                ),
                _FilterChipButton(
                  label: 'Stoklu Ürün',
                  selected: selectedType == 'inventory',
                  onSelected: () => onTypeChanged('inventory'),
                ),
                _FilterChipButton(
                  label: 'Hizmet',
                  selected: selectedType == 'service',
                  onSelected: () => onTypeChanged('service'),
                ),
                _FilterChipButton(
                  label: 'Sarf Malzeme',
                  selected: selectedType == 'consumable',
                  onSelected: () => onTypeChanged('consumable'),
                ),
                _FilterChipButton(
                  label: 'Yedek Parça',
                  selected: selectedType == 'spare_part',
                  onSelected: () => onTypeChanged('spare_part'),
                ),
              ],
            ),
            if (categories.isNotEmpty) ...[
              const SizedBox(height: 16),
              const Text(
                'Kategori',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textMedium,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _FilterChipButton(
                    label: 'Tümü',
                    selected: selectedCategory == 'all',
                    onSelected: () => onCategoryChanged('all'),
                  ),
                  for (final category in categories)
                    _FilterChipButton(
                      label: category,
                      selected: selectedCategory == category,
                      onSelected: () => onCategoryChanged(category),
                    ),
                ],
              ),
            ],
            if (subCategories.isNotEmpty) ...[
              const SizedBox(height: 16),
              const Text(
                'Alt Kategori',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textMedium,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _FilterChipButton(
                    label: 'Tümü',
                    selected: selectedSubCategory == 'all',
                    onSelected: () => onSubCategoryChanged('all'),
                  ),
                  for (final sub in subCategories)
                    _FilterChipButton(
                      label: sub,
                      selected: selectedSubCategory == sub,
                      onSelected: () => onSubCategoryChanged(sub),
                    ),
                ],
              ),
            ],
            if (deviceTypes.isNotEmpty) ...[
              const SizedBox(height: 16),
              const Text(
                'Cihaz Tipi',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textMedium,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _FilterChipButton(
                    label: 'Tümü',
                    selected: selectedDeviceType == 'all',
                    onSelected: () => onDeviceTypeChanged('all'),
                  ),
                  for (final dt in deviceTypes)
                    _FilterChipButton(
                      label: dt,
                      selected: selectedDeviceType == dt,
                      onSelected: () => onDeviceTypeChanged(dt),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 16),
            LayoutBuilder(
              builder: (context, constraints) {
                final compact = constraints.maxWidth < 760;

                final statusItems = const [
                  DropdownMenuItem<String>(
                    value: 'all',
                    child: Text('Tüm durumlar'),
                  ),
                  DropdownMenuItem<String>(
                    value: 'active',
                    child: Text('Sadece aktif'),
                  ),
                  DropdownMenuItem<String>(
                    value: 'inactive',
                    child: Text('Sadece pasif'),
                  ),
                  DropdownMenuItem<String>(
                    value: 'low_stock',
                    child: Text('Kritik stok'),
                  ),
                  DropdownMenuItem<String>(
                    value: 'tracked',
                    child: Text('Stok takibi açık'),
                  ),
                ];

                final sortItems = const [
                  DropdownMenuItem<_ProductSort>(
                    value: _ProductSort.newest,
                    child: Text('Sıralama: Yeni eklenen'),
                  ),
                  DropdownMenuItem<_ProductSort>(
                    value: _ProductSort.name,
                    child: Text('Sıralama: Ada göre'),
                  ),
                  DropdownMenuItem<_ProductSort>(
                    value: _ProductSort.servicePrice,
                    child: Text('Sıralama: Servis fiyatı'),
                  ),
                  DropdownMenuItem<_ProductSort>(
                    value: _ProductSort.sitePrice,
                    child: Text('Sıralama: Site fiyatı'),
                  ),
                  DropdownMenuItem<_ProductSort>(
                    value: _ProductSort.stock,
                    child: Text('Sıralama: Stok miktarı'),
                  ),
                ];

                final fields = [
                  _FilterDropdown(
                    label: 'Durum',
                    value: selectedStatus,
                    items: statusItems,
                    onChanged: onStatusChanged,
                  ),
                  _FilterDropdown<_ProductSort>(
                    label: 'Sıralama',
                    value: sort,
                    items: sortItems,
                    onChanged: onSortChanged,
                  ),
                ];

                if (compact) {
                  return Column(
                    children: [
                      for (var i = 0; i < fields.length; i++) ...[
                        fields[i],
                        if (i != fields.length - 1) const SizedBox(height: 12),
                      ],
                    ],
                  );
                }

                return Row(
                  children: [
                    for (var i = 0; i < fields.length; i++) ...[
                      Expanded(child: fields[i]),
                      if (i != fields.length - 1) const SizedBox(width: 12),
                    ],
                  ],
                );
              },
            ),
            if (hasActiveFilters) ...[
              const SizedBox(height: 14),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: onClear,
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Filtreleri Temizle'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _FilterDropdown<T> extends StatelessWidget {
  final String label;
  final T value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T> onChanged;

  const _FilterDropdown({
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<T>(
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: items,
      onChanged: (value) {
        if (value != null) {
          onChanged(value);
        }
      },
    );
  }
}

class _FilterChipButton extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onSelected;

  const _FilterChipButton({
    required this.label,
    required this.selected,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return AppSelectablePill(
      label: label,
      selected: selected,
      onTap: onSelected,
    );
  }
}

class _ChipLabel extends StatelessWidget {
  final String label;
  final Color? color;

  const _ChipLabel({required this.label, this.color});

  @override
  Widget build(BuildContext context) {
    final accent = color ?? AppTheme.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: accent,
        ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  final String label;
  final Color color;

  const _StatusBadge({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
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

class _EmptyState extends StatelessWidget {
  final IconData icon;
  final String message;
  final String actionLabel;
  final VoidCallback onAction;

  const _EmptyState({
    required this.icon,
    required this.message,
    required this.actionLabel,
    required this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: AppTheme.primary.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Icon(icon, size: 32, color: AppTheme.primary),
          ),
          const SizedBox(height: 16),
          Text(
            message,
            style: const TextStyle(color: AppTheme.textMedium, fontSize: 15),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: onAction,
            icon: const Icon(Icons.add, size: 18),
            label: Text(actionLabel),
            style: FilledButton.styleFrom(minimumSize: const Size(160, 44)),
          ),
        ],
      ),
    );
  }
}

class _FilteredEmptyState extends StatelessWidget {
  final bool hasActiveFilters;
  final VoidCallback onClear;

  const _FilteredEmptyState({
    required this.hasActiveFilters,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          children: [
            Container(
              width: 68,
              height: 68,
              decoration: BoxDecoration(
                color: AppTheme.primary.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(22),
              ),
              child: const Icon(
                Icons.search_off_rounded,
                size: 30,
                color: AppTheme.primary,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Filtrelerle eşleşen ürün bulunamadı',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: AppTheme.textDark,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              hasActiveFilters
                  ? 'Arama metnini veya seçili filtreleri değiştirerek tekrar deneyin.'
                  : 'Henüz gösterilecek ürün bulunmuyor.',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: AppTheme.textMedium),
            ),
            if (hasActiveFilters) ...[
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: onClear,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Filtreleri Temizle'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
