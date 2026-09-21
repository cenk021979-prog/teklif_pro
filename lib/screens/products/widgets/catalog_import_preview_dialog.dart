import 'package:flutter/material.dart';

import '../../../core/app_theme.dart';
import '../../../services/product_service.dart';


class CatalogImportPreviewDialog extends StatefulWidget {
  final Map<String, dynamic> previewReport;
  final String filename;

  const CatalogImportPreviewDialog({
    super.key,
    required this.previewReport,
    required this.filename,
  });

  static Future<bool?> show(
    BuildContext context, {
    required Map<String, dynamic> previewReport,
    required String filename,
  }) {
    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => CatalogImportPreviewDialog(
        previewReport: previewReport,
        filename: filename,
      ),
    );
  }

  @override
  State<CatalogImportPreviewDialog> createState() =>
      _CatalogImportPreviewDialogState();
}

class _CatalogImportPreviewDialogState
    extends State<CatalogImportPreviewDialog> {
  final ProductService _productService = ProductService();

  String _filterState = 'ALL';
  bool _isApplying = false;
  String? _errorMessage;

  late List<Map<String, dynamic>> _allRows;
  late int _totalRows;
  late int _eklenecekCount;
  late int _guncellenecekCount;
  late int _atlanacakCount;
  late int _hataliCount;
  late int _cakisanCount;

  @override
  void initState() {
    super.initState();
    final rawList = widget.previewReport['rows'] as List? ?? [];
    _allRows = rawList.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    _totalRows = (widget.previewReport['total_rows'] as num?)?.toInt() ?? _allRows.length;
    _eklenecekCount =
        (widget.previewReport['eklenecek_count'] as num?)?.toInt() ?? 0;
    _guncellenecekCount =
        (widget.previewReport['guncellenecek_count'] as num?)?.toInt() ?? 0;
    _atlanacakCount =
        (widget.previewReport['atlanacak_count'] as num?)?.toInt() ?? 0;
    _hataliCount =
        (widget.previewReport['hatali_count'] as num?)?.toInt() ?? 0;
    _cakisanCount =
        (widget.previewReport['cakisan_count'] as num?)?.toInt() ?? 0;
  }

  List<Map<String, dynamic>> get _filteredRows {
    if (_filterState == 'ALL') return _allRows;
    if (_filterState == 'ERRORS') {
      return _allRows
          .where((r) => r['status'] == 'HATALI' || r['status'] == 'ÇAKIŞAN')
          .toList();
    }
    return _allRows.where((r) => r['status'] == _filterState).toList();
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'EKLENECEK':
        return const Color(0xFF2E7D32); // Dark Green
      case 'GÜNCELLENECEK':
        return const Color(0xFFE65100); // Dark Orange
      case 'ATLANACAK':
        return Colors.grey.shade600;
      case 'HATALI':
        return Colors.red.shade700;
      case 'ÇAKIŞAN':
        return Colors.purple.shade700;
      default:
        return Colors.blueGrey;
    }
  }

  Color _statusBgColor(String status) {
    switch (status) {
      case 'EKLENECEK':
        return const Color(0xFFE8F5E9);
      case 'GÜNCELLENECEK':
        return const Color(0xFFFFF3E0);
      case 'ATLANACAK':
        return Colors.grey.shade100;
      case 'HATALI':
        return Colors.red.shade50;
      case 'ÇAKIŞAN':
        return Colors.purple.shade50;
      default:
        return Colors.grey.shade100;
    }
  }

  Future<void> _applyImport() async {
    final applicableRows = _allRows
        .where((r) => r['status'] == 'EKLENECEK' || r['status'] == 'GÜNCELLENECEK')
        .toList();

    if (applicableRows.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Kataloğa aktarılacak yeni veya değişen ürün bulunamadı.'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    setState(() {
      _isApplying = true;
      _errorMessage = null;
    });

    try {
      final res = await _productService.importApply(items: _allRows);
      if (!mounted) return;

      if (res['success'] == true) {
        final added = res['added_count'] ?? 0;
        final updated = res['updated_count'] ?? 0;
        final unchanged = res['unchanged_count'] ?? 0;

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Katalog aktarımı başarılı! Yeni: $added, Güncellenen: $updated, Değişmeyen: $unchanged',
            ),
            backgroundColor: AppTheme.success,
            duration: const Duration(seconds: 4),
          ),
        );
        Navigator.of(context).pop(true);
      } else {
        setState(() {
          _isApplying = false;
          _errorMessage = res['message'] ?? 'İçe aktarma uygulanamadı.';
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isApplying = false;
        _errorMessage = 'Aktarım sırasında sunucu hatası oluştu: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final applicableCount = _eklenecekCount + _guncellenecekCount;

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: 1050,
          maxHeight: 750,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header
            Container(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
              decoration: BoxDecoration(
                color: AppTheme.primary.withValues(alpha: 0.04),
                borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
                border: Border(bottom: BorderSide(color: Colors.grey.shade200)),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppTheme.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.table_chart_rounded,
                      color: AppTheme.primary,
                      size: 26,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Katalog Excel İçe Aktarma Önizlemesi',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Dosya: ${widget.filename} • Toplam $_totalRows satır analiz edildi',
                          style: TextStyle(
                            fontSize: 13,
                            color: Colors.grey.shade600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: _isApplying ? null : () => Navigator.of(context).pop(false),
                    tooltip: 'Kapat',
                  ),
                ],
              ),
            ),

            // Summary Badges
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 12),
              child: Wrap(
                spacing: 12,
                runSpacing: 8,
                children: [
                  _buildSummaryBadge(
                    label: 'Eklenecek',
                    count: _eklenecekCount,
                    color: const Color(0xFF2E7D32),
                    bgColor: const Color(0xFFE8F5E9),
                    icon: Icons.add_circle_outline,
                    filterKey: 'EKLENECEK',
                  ),
                  _buildSummaryBadge(
                    label: 'Güncellenecek',
                    count: _guncellenecekCount,
                    color: const Color(0xFFE65100),
                    bgColor: const Color(0xFFFFF3E0),
                    icon: Icons.edit_note_rounded,
                    filterKey: 'GÜNCELLENECEK',
                  ),
                  _buildSummaryBadge(
                    label: 'Atlanacak (Aynı)',
                    count: _atlanacakCount,
                    color: Colors.grey.shade700,
                    bgColor: Colors.grey.shade100,
                    icon: Icons.check_circle_outline,
                    filterKey: 'ATLANACAK',
                  ),
                  if (_hataliCount > 0)
                    _buildSummaryBadge(
                      label: 'Hatalı',
                      count: _hataliCount,
                      color: Colors.red.shade700,
                      bgColor: Colors.red.shade50,
                      icon: Icons.error_outline,
                      filterKey: 'ERRORS',
                    ),
                  if (_cakisanCount > 0)
                    _buildSummaryBadge(
                      label: 'Çakışan',
                      count: _cakisanCount,
                      color: Colors.purple.shade700,
                      bgColor: Colors.purple.shade50,
                      icon: Icons.warning_amber_rounded,
                      filterKey: 'ERRORS',
                    ),
                ],
              ),
            ),

            // Error Message Banner if any
            if (_errorMessage != null)
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 24, vertical: 4),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.red.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.red.shade200),
                ),
                child: Row(
                  children: [
                    Icon(Icons.error_outline, color: Colors.red.shade700, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _errorMessage!,
                        style: TextStyle(color: Colors.red.shade900, fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ),

            // Filter Tabs
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _buildFilterChip('Tümü (${_allRows.length})', 'ALL'),
                    const SizedBox(width: 8),
                    _buildFilterChip('Eklenecek ($_eklenecekCount)', 'EKLENECEK'),
                    const SizedBox(width: 8),
                    _buildFilterChip('Güncellenecek ($_guncellenecekCount)', 'GÜNCELLENECEK'),
                    if (_hataliCount + _cakisanCount > 0) ...[
                      const SizedBox(width: 8),
                      _buildFilterChip('Sorunlu (${_hataliCount + _cakisanCount})', 'ERRORS'),
                    ],
                    const SizedBox(width: 8),
                    _buildFilterChip('Atlanacak ($_atlanacakCount)', 'ATLANACAK'),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 8),
            const Divider(height: 1),

            // Rows List
            Expanded(
              child: _filteredRows.isEmpty
                  ? Center(
                      child: Text(
                        'Bu filtrede ürün bulunmuyor.',
                        style: TextStyle(color: Colors.grey.shade600),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
                      itemCount: _filteredRows.length,
                      separatorBuilder: (ctx, i) => const Divider(height: 1),
                      itemBuilder: (ctx, i) {
                        final row = _filteredRows[i];
                        final status = row['status'] as String? ?? '';
                        final sku = row['sku'] as String? ?? '-';
                        final name = row['name'] as String? ?? '-';
                        final category = row['category'] as String? ?? '';
                        final brand = row['brand'] as String? ?? '';
                        final currency = row['currency'] as String? ?? 'USD';
                        final oldPrice = row['old_price'] as num?;
                        final newPrice = row['new_price'] as num?;
                        final changes = (row['changes'] as List?)?.cast<String>() ?? [];
                        final errorMsg = row['error_message'] as String?;

                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Status pill
                              Container(
                                width: 110,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: _statusBgColor(status),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: _statusColor(status).withValues(alpha: 0.3)),
                                ),
                                child: Text(
                                  status,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: _statusColor(status),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 14),

                              // Product Info
                              Expanded(
                                flex: 4,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 4,
                                      crossAxisAlignment: WrapCrossAlignment.center,
                                      children: [
                                        Text(
                                          sku,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 13,
                                          ),
                                        ),
                                        if (brand.isNotEmpty)
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 1,
                                            ),
                                            decoration: BoxDecoration(
                                              color: Colors.grey.shade200,
                                              borderRadius: BorderRadius.circular(4),
                                            ),
                                            child: Text(
                                              brand,
                                              style: TextStyle(
                                                fontSize: 11,
                                                color: Colors.grey.shade800,
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      name,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: Colors.grey.shade800,
                                      ),
                                    ),
                                    if (category.isNotEmpty) ...[
                                      const SizedBox(height: 2),
                                      Text(
                                        'Kategori: $category',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: Colors.grey.shade600,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),

                              // Price Comparison
                              Expanded(
                                flex: 3,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    if (status == 'GÜNCELLENECEK' && oldPrice != null && newPrice != null) ...[
                                      Text(
                                        '${oldPrice.toStringAsFixed(2)} $currency → ${newPrice.toStringAsFixed(2)} $currency',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold,
                                          color: Colors.orange.shade900,
                                        ),
                                      ),
                                    ] else if (newPrice != null) ...[
                                      Text(
                                        '${newPrice.toStringAsFixed(2)} $currency',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ] else ...[
                                      Text(
                                        'Fiyat Belirtilmemiş',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: Colors.grey.shade600,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),

                              // Changes or Error Message
                              Expanded(
                                flex: 4,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    if (errorMsg != null)
                                      Text(
                                        errorMsg,
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: Colors.red.shade800,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      )
                                    else if (changes.isNotEmpty)
                                      ...changes.map(
                                        (c) => Text(
                                          '• $c',
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: Colors.grey.shade800,
                                          ),
                                        ),
                                      )
                                    else
                                      Text(
                                        'Değişiklik yok',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: Colors.grey.shade500,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),

            const Divider(height: 1),

            // Footer actions
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 10,
                children: [
                  Text(
                    'İşlenecek: $applicableCount ürün (Yeni + Güncellenen)',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Colors.grey.shade800,
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      OutlinedButton(
                        onPressed: _isApplying ? null : () => Navigator.of(context).pop(false),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                        ),
                        child: const Text('İptal'),
                      ),
                      const SizedBox(width: 12),
                      FilledButton.icon(
                        onPressed: (_isApplying || applicableCount == 0)
                            ? null
                            : _applyImport,
                        icon: _isApplying
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.check_circle_rounded, size: 18),
                        label: Text(
                          _isApplying
                              ? 'Aktarılıyor...'
                              : 'Onayla ve Kataloğa Aktar ($applicableCount)',
                        ),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppTheme.primary,
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryBadge({
    required String label,
    required int count,
    required Color color,
    required Color bgColor,
    required IconData icon,
    required String filterKey,
  }) {
    final isSelected = _filterState == filterKey;

    return InkWell(
      onTap: () {
        setState(() {
          _filterState = isSelected ? 'ALL' : filterKey;
        });
      },
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSelected ? color : color.withValues(alpha: 0.2),
            width: isSelected ? 1.8 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(width: 6),
            Text(
              '$label: $count',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterChip(String label, String key) {
    final isSelected = _filterState == key;
    return ChoiceChip(
      label: Text(label),
      selected: isSelected,
      onSelected: (selected) {
        setState(() {
          _filterState = selected ? key : 'ALL';
        });
      },
      labelStyle: TextStyle(
        fontSize: 12,
        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
        color: isSelected ? AppTheme.primary : Colors.grey.shade800,
      ),
    );
  }
}
