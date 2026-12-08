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
import '../widgets/app_bar.dart';
import '../widgets/app_drawer.dart';
import '../widgets/destructive_confirm_dialog.dart';
import 'widgets/catalog_import_preview_dialog.dart';
import 'widgets/product_catalog_row.dart';

part 'widgets/catalog_filter_card.dart';

enum _ProductSort { newest, name, servicePrice, sitePrice, stock }

class ProductsScreen extends StatefulWidget {
  const ProductsScreen({super.key});

  @override
  State<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends State<ProductsScreen> {
  final _date = DateFormat('dd.MM.yyyy HH:mm');
  final _searchController = TextEditingController();
  Timer? _searchDebounce;
  bool _filtersOpen = false;
  ProductProvider? _inactiveCatalog;

  ProductProvider get _currentCatalog => _selectedStatus == 'inactive'
      ? _inactiveCatalog!
      : context.read<ProductProvider>();

  void _refreshInactiveView() {
    if (mounted && _selectedStatus == 'inactive') setState(() {});
  }

  void _selectStatus(String value) {
    final previous = _selectedStatus;
    _selectedStatus = value;
    if (value == previous) return;
    if (value == 'inactive') {
      _inactiveCatalog ??= ProductProvider(
        service: ProductService(includeInactive: true),
      )..addListener(_refreshInactiveView);
      _inactiveCatalog!.load();
      _inactiveCatalog!.search(_query);
    } else if (previous == 'inactive') {
      final shared = context.read<ProductProvider>();
      if (shared.searchQuery != _query) shared.search(_query);
    }
  }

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
    _inactiveCatalog?.dispose();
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
      _currentCatalog.search('');
    } else {
      _searchDebounce = Timer(const Duration(milliseconds: 300), () {
        if (mounted) _currentCatalog.search(next);
      });
    }
  }

  Future<void> _handleRowAction(
    Product product,
    ProductRowAction action,
  ) async {
    if (action == ProductRowAction.open || action == ProductRowAction.edit) {
      context.read<ProductProvider>().selectInactiveProduct(product);
    }
    switch (action) {
      case ProductRowAction.open:
        context.push('/products/${product.id}');
      case ProductRowAction.edit:
        context.go('/products/${product.id}/edit');
      case ProductRowAction.deactivate:
        await _confirmDeactivate(product);
      case ProductRowAction.activate:
        await context.read<ProductProvider>().update(product.id, {
          'is_active': true,
        });
        if (mounted) {
          context.read<ProductProvider>().load();
          _inactiveCatalog?.load();
          _inactiveCatalog?.search(_query);
        }
    }
  }

  /// Ürün silinmez; pasife alınır. Geçmiş tekliflerdeki ürün kayıtları
  /// ve referanslar bozulmaz.
  Future<void> _confirmDeactivate(Product product) async {
    final confirmed = await showDestructiveConfirmDialog(
      context,
      title: 'Ürünü Pasife Al',
      message:
          '${product.selectionLabel} pasife alınacak. Yeni tekliflerde '
          'seçilemez; geçmiş teklifler etkilenmez.',
      confirmLabel: 'Pasife Al',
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
          mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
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
              const SnackBar(
                content: Text('Katalog Excel dosyası kaydedilemedi'),
              ),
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
          mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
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
      Navigator.of(
        context,
        rootNavigator: true,
      ).pop(); // dismiss loading dialog

      final applied = await CatalogImportPreviewDialog.show(
        context,
        previewReport: previewReport,
        filename: file.name,
      );

      if (applied == true && mounted) {
        // Refresh the catalog
        if (_selectedStatus == 'inactive') {
          context.read<ProductProvider>().load();
        }
        final provider = _currentCatalog;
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

  void _clearAll() {
    _searchController.clear();
    _clearFilters();
  }

  void _clearFilters() {
    setState(() {
      _selectedType = 'all';
      _selectStatus('all');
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
        (a, b) =>
            normalizeProductSearch(a.catalogName)
                .compareTo(normalizeProductSearch(b.catalogName)),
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
    final shared = context.watch<ProductProvider>();
    final provider = _selectedStatus == 'inactive' ? _inactiveCatalog! : shared;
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
                    open: _filtersOpen,
                    onToggle: () =>
                        setState(() => _filtersOpen = !_filtersOpen),
                    onTypeChanged: (value) =>
                        setState(() => _selectedType = value),
                    onStatusChanged: (value) =>
                        setState(() => _selectStatus(value)),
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
                  if (filteredItems.isEmpty && !_hasActiveFilters)
                    _EmptyState(
                      icon: Icons.inventory_2_outlined,
                      message: 'Henüz ürün eklenmedi',
                      actionLabel: 'Ürün Ekle',
                      onAction: () => context.go('/products/new'),
                    )
                  else if (filteredItems.isEmpty)
                    _FilteredEmptyState(
                      hasActiveFilters: _hasActiveFilters,
                      onClear: _clearAll,
                    )
                  else
                    ...List.generate(filteredItems.length, (index) {
                      final product = filteredItems[index];
                      return Padding(
                        padding: EdgeInsets.only(
                          bottom: index == filteredItems.length - 1 ? 88 : 8,
                        ),
                        child: ProductCatalogRow(
                          key: ValueKey('product-row-${product.id}'),
                          product: product,
                          onAction: (action) =>
                              _handleRowAction(product, action),
                        ),
                      );
                    }),
                ],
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
                label: const Text('Aramayı ve filtreleri temizle'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
