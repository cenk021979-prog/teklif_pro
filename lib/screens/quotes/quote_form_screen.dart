import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/app_theme.dart';
import '../../core/quote_calculation.dart';
import '../../models/customer.dart';
import '../../models/exchange_rate_snapshot.dart';
import '../../models/product.dart';
import '../../models/quote.dart';
import '../../models/quick_quote.dart';
import '../../providers/customer_provider.dart';
import '../../providers/product_provider.dart';
import '../../providers/quote_provider.dart';
import '../../services/exchange_rate_service.dart';
import '../../services/quick_quote_service.dart';
import '../../services/quote_document_service.dart';
import '../../widgets/products/product_image.dart';
import '../../widgets/products/quick_product_create_dialog.dart';
import '../widgets/app_bar.dart';
import '../widgets/app_shell.dart';
import '../widgets/destructive_confirm_dialog.dart';
import 'quote_ui_actions.dart';
import 'widgets/customer_picker.dart';
import 'widgets/product_search_field.dart';
import 'widgets/quick_quote_dialog.dart';
import 'widgets/saved_quote_templates_dialog.dart';

class QuoteFormScreen extends StatefulWidget {
  final int? quoteId;
  final QuickQuoteService? quickQuoteService;

  const QuoteFormScreen({super.key, this.quoteId, this.quickQuoteService});

  @override
  State<QuoteFormScreen> createState() => _QuoteFormScreenState();
}

class _QuoteFormScreenState extends State<QuoteFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _customerFieldKey = GlobalKey();
  final _customerFormFieldKey = GlobalKey<FormFieldState<int>>();
  final _customerFocus = SearchFocusRequest();

  /// Kaydedilmemiş değişiklik kontrolü: son yüklenen/kaydedilen form durumu.
  String? _savedSignature;
  bool _leaveApproved = false;
  final _titleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _deliveryCtrl = TextEditingController();
  final _paymentCtrl = TextEditingController();
  final _termsCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  final List<_ItemRow> _items = [];
  final _exchangeRateService = ExchangeRateService();

  int? _customerId;
  String _status = 'draft';
  DateTime _issuedAt = DateTime.now();
  DateTime? _validUntil = DateTime.now().add(const Duration(days: 7));

  /// Tek KDV anahtarı. Açık: KDV hesaplanır ve toplama bir kez eklenir.
  /// Kapalı (varsayılan): fiyatlar KDV hariçtir.
  bool _vatOn = false;
  bool _saving = false;
  bool _rateLoading = false;
  String? _rateError;
  Quote? _loadedQuote;
  ExchangeRateSnapshot? _exchangeRate;
  ExchangeRateSnapshot? _eurExchangeRate;

  bool get _isEdit => widget.quoteId != null;
  final _fmt = NumberFormat('#,##0.00', 'tr_TR');
  double get _activeRate => _exchangeRate?.rate ?? 0;

  bool get _needsEur => _items.any((row) => row.currency == 'EUR');
  double _rowRate(_ItemRow row) => switch (row.currency) {
    'EUR' => _eurExchangeRate?.rate ?? 0,
    'TRY' => 1,
    _ => _activeRate,
  };
  QuoteCalculation get _calculation => QuoteCalculation.calculate(
    _items
        .map(
          (row) => QuoteItem(
            productCode: row.productCode.isEmpty ? null : row.productCode,
            description: row.description,
            quantity: row.quantity,
            unit: row.unit.isEmpty ? 'Adet' : row.unit,
            priceCurrency: row.currency,
            sourceListPrice: row.listPrice,
            sourceUnitPrice: row.netPrice,
            discountRate: row.discountRate,
            vatRate: row.vatRate,
            unitPriceUsd: 0,
            unitPrice: 0,
            totalPriceUsd: 0,
            totalPrice: 0,
          ),
        )
        .toList(),
    usdTry: _activeRate,
    eurTry: _eurExchangeRate?.rate ?? 0,
  );
  double get _subtotalUsd => _calculation.subtotalUsd;
  double get _vatTotalUsd => _calculation.vatUsd;
  double get _grandTotalUsd => _calculation.totalUsd;
  double get _subtotalTry => _calculation.subtotalTry;
  double get _vatTotalTry => _calculation.vatTry;
  double get _grandTotalTry => _calculation.totalTry;

  @override
  void initState() {
    super.initState();
    if (!_isEdit) {
      _items.add(_ItemRow.empty());
      _savedSignature = _signature();
    }

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final customerProvider = context.read<CustomerProvider>();
      final productProvider = context.read<ProductProvider>();
      if (customerProvider.items.isEmpty) {
        await customerProvider.load();
      }
      if (productProvider.items.isEmpty) {
        await productProvider.load();
      }
      if (!mounted) return;

      if (_isEdit) {
        final quoteProvider = context.read<QuoteProvider>();
        if (quoteProvider.items.isEmpty) {
          await quoteProvider.load();
        }
        await quoteProvider.loadRevisions(widget.quoteId!);
        if (!mounted) return;

        final quote = quoteProvider.items
            .where((item) => item.id == widget.quoteId)
            .firstOrNull;
        if (quote != null) {
          _bindQuote(quote, productProvider.items);
          if (!quote.hasExchangeRate) {
            await _loadExchangeRate();
          }
        } else {
          await _loadExchangeRate();
        }
      } else {
        await _loadExchangeRate();
      }
    });
  }

  void _bindQuote(Quote quote, List<Product> products) {
    setState(() {
      _loadedQuote = quote;
      _titleCtrl.text = quote.title;
      _descCtrl.text = quote.description ?? '';
      _deliveryCtrl.text = quote.deliveryTime ?? '';
      _paymentCtrl.text = quote.paymentTerms ?? '';
      _termsCtrl.text = quote.termsAndConditions ?? '';
      _notesCtrl.text = quote.notes ?? '';
      _customerId = quote.customerId;
      _status = quote.status;
      _issuedAt = quote.issuedAt ?? quote.createdAt;
      _validUntil = quote.validUntil;
      _vatOn = quote.vatIncluded;
      if (quote.hasExchangeRate) {
        _exchangeRate = ExchangeRateSnapshot(
          baseCurrency: quote.baseCurrency,
          quoteCurrency: quote.displayCurrency,
          rate: quote.exchangeRate!,
          rateDate: quote.exchangeRateDate ?? quote.createdAt,
          source: quote.exchangeRateSource ?? 'TCMB',
        );
      }
      if (quote.eurExchangeRate != null && quote.eurExchangeRate! > 0) {
        _eurExchangeRate = ExchangeRateSnapshot(
          baseCurrency: 'EUR',
          quoteCurrency: 'TRY',
          rate: quote.eurExchangeRate!,
          rateDate: quote.eurExchangeRateDate ?? quote.createdAt,
          source: quote.eurExchangeRateSource ?? 'Kayıtlı kur',
        );
      }
      _items
        ..clear()
        ..addAll(
          quote.items.map((item) {
            final matchedProduct = products
                .where(
                  (product) =>
                      product.sku == item.productCode ||
                      product.presentationCode == item.productCode,
                )
                .firstOrNull;
            final formattedCode = QuoteDocumentService.formatProductCode(
              item.productCode,
              item.description,
            );
            final displayCode = formattedCode == '-' ? '' : formattedCode;
            return _ItemRow(
              currency: item.priceCurrency,
              codeCtrl: TextEditingController(text: displayCode),
              descCtrl: TextEditingController(
                text: Product.deduplicateLines([item.description]),
              ),
              qtyCtrl: TextEditingController(text: item.quantity.toString()),
              unitCtrl: TextEditingController(text: item.unit),
              priceCtrl: TextEditingController(
                text: item.nativeListPrice.toString(),
              ),
              discountCtrl: TextEditingController(
                text: item.discountRate.toString(),
              ),
              vatCtrl: TextEditingController(text: item.vatRate.toString()),
              selectedProductId: matchedProduct?.id,
            );
          }),
        );
      if (_items.isEmpty) {
        _items.add(_ItemRow.empty());
      }
    });
    _savedSignature = _signature();
  }

  /// Kullanıcının değiştirebildiği her şeyin özeti (kur hariç).
  String _signature() => [
    _customerId,
    _titleCtrl.text,
    _descCtrl.text,
    _deliveryCtrl.text,
    _paymentCtrl.text,
    _termsCtrl.text,
    _notesCtrl.text,
    _issuedAt.toIso8601String().substring(0, 10),
    _validUntil?.toIso8601String().substring(0, 10),
    _status,
    _vatOn,
    for (final row in _items) ...[
      row.selectedProductId,
      row.codeCtrl.text,
      row.descCtrl.text,
      row.qtyCtrl.text,
      row.unitCtrl.text,
      row.priceCtrl.text,
      row.discountCtrl.text,
      row.vatCtrl.text,
      row.currency,
    ],
  ].join('\u0001');

  bool get _hasUnsavedChanges =>
      !_leaveApproved &&
      _savedSignature != null &&
      _signature() != _savedSignature;

  /// Yalnız gerçekten kaydedilmemiş değişiklik varsa sorar.
  Future<bool> _confirmLeave() async {
    if (!_hasUnsavedChanges) return true;
    final leave = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Kaydedilmemiş değişiklikler'),
        content: const Text(
          'Teklifte kaydetmediğiniz değişiklikler var. Çıkarsanız bu değişiklikler kaybolur.',
        ),
        actions: [
          TextButton(
            key: const ValueKey('quote_leave_stay'),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Formda Kal'),
          ),
          FilledButton(
            key: const ValueKey('quote_leave_discard'),
            style: FilledButton.styleFrom(backgroundColor: AppTheme.danger),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Kaydetmeden Çık'),
          ),
        ],
      ),
    );
    if (leave == true && mounted) {
      setState(() => _leaveApproved = true);
      return true;
    }
    return false;
  }

  Future<void> _loadExchangeRate() async {
    setState(() {
      _rateLoading = true;
      _rateError = null;
    });

    try {
      final rate = await _exchangeRateService.getUsdTry();
      ExchangeRateSnapshot? eurRate;
      try {
        eurRate = await _exchangeRateService.getEurTry();
      } catch (_) {
        // USD quotes can continue while the EUR endpoint is unavailable.
      }
      if (!mounted) return;
      setState(() {
        _exchangeRate = rate;
        if (eurRate != null) _eurExchangeRate = eurRate;
        if (eurRate == null) {
          _rateError =
              'EUR kuru yenilenemedi. Varsa kayıtlı EUR kuru korunuyor.';
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _rateError =
            'TCMB kuru alınamadı. Bağlantıyı kontrol edip tekrar deneyin.';
      });
    } finally {
      if (mounted) {
        setState(() => _rateLoading = false);
      }
    }
  }

  @override
  void dispose() {
    _customerFocus.dispose();
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _deliveryCtrl.dispose();
    _paymentCtrl.dispose();
    _termsCtrl.dispose();
    _notesCtrl.dispose();
    for (final row in _items) {
      row.dispose();
    }
    super.dispose();
  }

  Future<void> _pickIssueDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _issuedAt,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      setState(() => _issuedAt = picked);
    }
  }

  Future<void> _pickValidUntilDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _validUntil ?? _issuedAt,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      setState(() => _validUntil = picked);
    }
  }

  void _addItem() {
    final row = _ItemRow.empty();
    setState(() => _items.add(row));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) row.searchFocus.request();
    });
  }

  bool _openingQuickQuote = false;
  Future<void> _openQuickQuote() async {
    if (_openingQuickQuote) return;
    _openingQuickQuote = true;
    try {
      final draft = await showQuickQuoteDialog(
        context,
        service: widget.quickQuoteService,
      );
      _appendDraft(draft);
    } finally {
      _openingQuickQuote = false;
    }
  }

  Future<void> _openTemplates() async {
    final draft = await showSavedQuoteTemplatesDialog(context);
    _appendDraft(draft);
  }

  Future<void> _saveTemplate() async {
    if (_items.isEmpty ||
        _items.any(
          (row) =>
              row.description.isEmpty ||
              _validateAmount(
                    row.qtyCtrl.text,
                    positive: true,
                    decimalPlaces: 4,
                  ) !=
                  null ||
              _validateAmount(row.priceCtrl.text, decimalPlaces: 4) != null ||
              _validateAmount(
                    row.vatCtrl.text,
                    decimalPlaces: 2,
                    maximum: 100,
                  ) !=
                  null ||
              _validateDiscount(row.discountCtrl.text) != null,
        )) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Şablon için kalem açıklaması, miktar, fiyat ve iskontoyu kontrol edin.',
          ),
        ),
      );
      return;
    }
    final saved = await showSaveQuoteTemplateDialog(
      context,
      items: _buildDraftQuote(null).items,
      title: _titleCtrl.text.trim(),
    );
    if (saved && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Teklif şablonu kaydedildi.')),
      );
    }
  }

  void _appendDraft(QuickQuoteDraft? draft) {
    if (draft == null || !mounted) return;
    final products = context.read<ProductProvider>().items;
    setState(() {
      if (_titleCtrl.text.trim().isEmpty) _titleCtrl.text = draft.title;
      if ((draft.customerNote ?? '').trim().isNotEmpty) {
        final existing = _notesCtrl.text.trim();
        _notesCtrl.text = [
          if (existing.isNotEmpty) existing,
          draft.customerNote!.trim(),
        ].join('\n\n');
      }
      if (_items.length == 1 &&
          _items.first.description.isEmpty &&
          _items.first.productCode.isEmpty &&
          _items.first.priceCtrl.text.isEmpty) {
        _items.removeLast().dispose();
      }
      for (final item in draft.items) {
        final rawCode =
            item.product?.presentationCode ?? item.productCode ?? '';
        final cleanCode = QuoteDocumentService.formatProductCode(
          rawCode,
          item.description,
        );
        _items.add(
          _ItemRow(
            currency: item.priceCurrency,
            codeCtrl: TextEditingController(
              text: cleanCode == '-' ? '' : cleanCode,
            ),
            descCtrl: TextEditingController(
              text: Product.deduplicateLines([item.description]),
            ),
            qtyCtrl: TextEditingController(
              text: _formatProductNumber(item.quantity),
            ),
            unitCtrl: TextEditingController(text: item.unit),
            priceCtrl: TextEditingController(
              text: _formatProductNumber(
                item.sourceListPrice ??
                    item.listPriceUsd ??
                    item.sourceUnitPrice ??
                    item.unitPriceUsd,
              ),
            ),
            discountCtrl: TextEditingController(
              text: _formatProductNumber(item.discountRate),
            ),
            vatCtrl: TextEditingController(
              text: _formatProductNumber(item.vatRate),
            ),
            selectedProductId: products.any((p) => p.id == item.product?.id)
                ? item.product?.id
                : null,
          ),
        );
      }
    });
  }

  void _moveItem(int index, int delta) {
    final target = index + delta;
    if (target < 0 || target >= _items.length) return;
    setState(() => _items.insert(target, _items.removeAt(index)));
  }

  Future<void> _bulkDiscount() async {
    final rate = await showDialog<double>(
      context: context,
      builder: (_) => const _BulkDiscountDialog(),
    );
    if (rate == null || !mounted) return;
    setState(() {
      for (final item in _items) {
        if (item.listPrice > 0) {
          item.discountCtrl.text = _formatProductNumber(rate);
        }
      }
    });
  }

  Future<void> _removeItem(int index) async {
    final confirmed = await showDestructiveConfirmDialog(
      context,
      title: 'Teklif Kalemini Sil',
      message:
          'Bu teklif kalemini formdan kaldırmak istediğinizden emin misiniz?',
    );
    if (!confirmed || !mounted) {
      return;
    }
    final row = _items.removeAt(index);
    row.dispose();
    setState(() {});
  }

  Customer? _selectedCustomer(List<Customer> customers) {
    if (_customerId == null) return null;
    return customers.where((item) => item.id == _customerId).firstOrNull;
  }

  void _selectCustomer(Customer customer) {
    setState(() => _customerId = customer.id);
    if (_customerFormFieldKey.currentState?.hasError ?? false) {
      _customerFormFieldKey.currentState!.validate();
    }
  }

  /// Formdan çıkmadan yeni firma: satırlar ve girilen her şey yerinde kalır.
  Future<void> _createCustomer() async {
    final customer = await showQuickCustomerDialog(context);
    if (customer == null || !mounted) return;
    _selectCustomer(customer);
  }

  String _formatProductNumber(double value) {
    if (value == value.roundToDouble()) {
      return value.toStringAsFixed(0);
    }
    return value
        .toStringAsFixed(4)
        .replaceFirst(RegExp(r'0+$'), '')
        .replaceFirst(RegExp(r'\.$'), '');
  }

  void _applyProductToRow(_ItemRow row, Product? product) {
    setState(() {
      row.selectedProductId = product?.id;
      if (product == null) return;
      row.codeCtrl.text = product.presentationCode;
      row.descCtrl.text = product.quoteDescription;
      row.unitCtrl.text = product.unit;
      row.currency =
          ['USD', 'EUR', 'TRY'].contains(product.priceCurrency.toUpperCase())
          ? product.priceCurrency.toUpperCase()
          : 'USD';
      row.priceCtrl.text =
          ['USD', 'EUR', 'TRY'].contains(product.priceCurrency.toUpperCase())
          ? _formatProductNumber(product.listPrice ?? product.servicePriceUsd)
          : '';
      row.vatCtrl.text = _formatProductNumber(product.vatRate);
    });
    if (product != null) {
      // Klavye akışı: ürün seçildi → miktar.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        row.qtyFocus.requestFocus();
        row.qtyCtrl.selection = TextSelection(
          baseOffset: 0,
          extentOffset: row.qtyCtrl.text.length,
        );
      });
    }
  }

  Future<void> _openQuickProductDialog({_ItemRow? targetRow}) async {
    final double? initialPrice = targetRow != null
        ? double.tryParse(targetRow.priceCtrl.text.replaceAll(',', '.'))
        : null;
    final double? initialVatRate = targetRow != null
        ? double.tryParse(targetRow.vatCtrl.text.replaceAll(',', '.'))
        : null;

    final createdOrSelected = await showQuickProductCreateDialog(
      context,
      initialName: targetRow?.descCtrl.text,
      initialPrice: targetRow?.currency == 'USD' ? initialPrice : null,
      initialUnit: targetRow?.unitCtrl.text,
      initialVatRate: initialVatRate,
    );

    if (createdOrSelected == null || !mounted) return;

    setState(() {
      _ItemRow rowToApply;
      if (targetRow != null) {
        rowToApply = targetRow;
      } else {
        if (_items.length == 1 &&
            _items.first.description.isEmpty &&
            _items.first.productCode.isEmpty &&
            _items.first.selectedProductId == null &&
            _items.first.priceCtrl.text.trim().isEmpty) {
          rowToApply = _items.first;
        } else {
          rowToApply = _ItemRow.empty();
          _items.add(rowToApply);
        }
      }
      _applyProductToRow(rowToApply, createdOrSelected);
    });
  }

  bool get _isSameCustomerAsLoaded =>
      _loadedQuote != null && _customerId == _loadedQuote!.customerId;

  Quote _buildDraftQuote(Customer? customer) {
    final calculation = _calculation;
    final items = calculation.items
        .where((item) => item.description.isNotEmpty)
        .toList();

    return Quote(
      id: widget.quoteId ?? 0,
      customerId: _customerId ?? 0,
      serviceRequestId: _loadedQuote?.serviceRequestId,
      quoteCode: _loadedQuote?.quoteCode,
      revisionNumber: _loadedQuote?.revisionNumber ?? 0,
      rootQuoteId: _loadedQuote?.rootQuoteId,
      parentQuoteId: _loadedQuote?.parentQuoteId,
      title: _titleCtrl.text.trim(),
      description: _descCtrl.text.trim().isEmpty ? null : _descCtrl.text.trim(),
      customerCompanyName: _isSameCustomerAsLoaded
          ? (_loadedQuote!.customerCompanyName ?? customer?.companyName)
          : customer?.companyName,
      customerContactName: _isSameCustomerAsLoaded
          ? (_loadedQuote!.customerContactName ?? customer?.contactName)
          : customer?.contactName,
      customerPhone: _isSameCustomerAsLoaded
          ? (_loadedQuote!.customerPhone ?? customer?.phone)
          : customer?.phone,
      customerAddress: _isSameCustomerAsLoaded
          ? (_loadedQuote!.customerAddress ?? customer?.address)
          : customer?.address,
      customerEmail: _isSameCustomerAsLoaded
          ? (_loadedQuote!.customerEmail ?? customer?.email)
          : customer?.email,
      customerTaxNumber: _isSameCustomerAsLoaded
          ? (_loadedQuote!.customerTaxNumber ?? customer?.taxNumber)
          : customer?.taxNumber,
      customerTaxOffice: _isSameCustomerAsLoaded
          ? (_loadedQuote!.customerTaxOffice ?? customer?.taxOffice)
          : customer?.taxOffice,
      subtotalUsd: _subtotalUsd,
      subtotal: _subtotalTry,
      vatTotalUsd: _vatTotalUsd,
      vatTotal: _vatTotalTry,
      totalAmountUsd: _grandTotalUsd,
      totalAmount: _grandTotalTry,
      eurExchangeRate: _eurExchangeRate?.rate,
      eurExchangeRateDate: _eurExchangeRate?.rateDate,
      eurExchangeRateSource: _eurExchangeRate?.source,
      exchangeRate: _exchangeRate?.rate,
      exchangeRateDate: _exchangeRate?.rateDate,
      exchangeRateSource: _exchangeRate?.source,
      baseCurrency: _exchangeRate?.baseCurrency ?? 'USD',
      displayCurrency: _exchangeRate?.quoteCurrency ?? 'TRY',
      status: _status,
      issuedAt: _issuedAt,
      validUntil: _validUntil,
      deliveryTime: _deliveryCtrl.text.trim().isEmpty
          ? null
          : _deliveryCtrl.text.trim(),
      paymentTerms: _paymentCtrl.text.trim().isEmpty
          ? null
          : _paymentCtrl.text.trim(),
      termsAndConditions: _termsCtrl.text.trim().isEmpty
          ? null
          : _termsCtrl.text.trim(),
      pricesIncludeVat: _vatOn,
      showVat: _vatOn,
      notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
      createdAt: _loadedQuote?.createdAt ?? DateTime.now(),
      items: items,
    );
  }

  void _focusAndScrollToCustomerField() {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(buildErrorSnackBar('Firma seçmeniz gerekiyor.'));
    final ctx = _customerFieldKey.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOutCubic,
        alignment: 0.2,
      );
    }
    _customerFocus.request();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _customerFocus.request();
    });
  }

  Future<void> _printDraftQuote(List<Customer> customers) async {
    final isFormValid = _formKey.currentState!.validate();
    if (_customerId == null) {
      _focusAndScrollToCustomerField();
      return;
    }
    if (!isFormValid) return;
    if (_exchangeRate == null || (_needsEur && _eurExchangeRate == null)) {
      ScaffoldMessenger.of(context).showSnackBar(
        buildErrorSnackBar('Yazdırmadan önce TCMB kurunu yükleyin'),
      );
      return;
    }
    final quote = _buildDraftQuote(_selectedCustomer(customers));
    if (quote.items.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(buildErrorSnackBar('Teklifte en az bir kalem olmalıdır'));
      return;
    }

    try {
      await QuoteUiActions.printQuote(
        context,
        quote: quote,
        customer: _selectedCustomer(customers),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(buildErrorSnackBar('Teklif çıktısı oluşturulamadı'));
    }
  }

  Future<void> _submit() async {
    final isFormValid = _formKey.currentState!.validate();
    if (_customerId == null) {
      _focusAndScrollToCustomerField();
      return;
    }
    if (!isFormValid) return;
    if (_exchangeRate == null || (_needsEur && _eurExchangeRate == null)) {
      ScaffoldMessenger.of(context).showSnackBar(
        buildErrorSnackBar(
          'USD/TRY ve EUR satırları varsa EUR/TRY kurunu yükleyin',
        ),
      );
      return;
    }

    final customers = context.read<CustomerProvider>().items;
    final selectedCust = _selectedCustomer(customers);

    setState(() => _saving = true);
    final data = {
      'customer_id': _customerId,
      'customer_company_name': _isSameCustomerAsLoaded
          ? (_loadedQuote!.customerCompanyName ?? selectedCust?.companyName)
          : selectedCust?.companyName,
      'customer_contact_name': _isSameCustomerAsLoaded
          ? (_loadedQuote!.customerContactName ?? selectedCust?.contactName)
          : selectedCust?.contactName,
      'customer_phone': _isSameCustomerAsLoaded
          ? (_loadedQuote!.customerPhone ?? selectedCust?.phone)
          : selectedCust?.phone,
      'customer_address': _isSameCustomerAsLoaded
          ? (_loadedQuote!.customerAddress ?? selectedCust?.address)
          : selectedCust?.address,
      'customer_email': _isSameCustomerAsLoaded
          ? (_loadedQuote!.customerEmail ?? selectedCust?.email)
          : selectedCust?.email,
      'customer_tax_number': _isSameCustomerAsLoaded
          ? (_loadedQuote!.customerTaxNumber ?? selectedCust?.taxNumber)
          : selectedCust?.taxNumber,
      'customer_tax_office': _isSameCustomerAsLoaded
          ? (_loadedQuote!.customerTaxOffice ?? selectedCust?.taxOffice)
          : selectedCust?.taxOffice,
      'title': _titleCtrl.text.trim(),
      'description': _descCtrl.text.trim().isEmpty
          ? null
          : _descCtrl.text.trim(),
      'issued_at': _issuedAt.toIso8601String(),
      if (_validUntil != null) 'valid_until': _validUntil!.toIso8601String(),
      'delivery_time': _deliveryCtrl.text.trim().isEmpty
          ? null
          : _deliveryCtrl.text.trim(),
      'payment_terms': _paymentCtrl.text.trim().isEmpty
          ? null
          : _paymentCtrl.text.trim(),
      'terms_and_conditions': _termsCtrl.text.trim().isEmpty
          ? null
          : _termsCtrl.text.trim(),
      // Kullanıcı tek KDV anahtarı görür; iki kayıt alanı aynı tutulur.
      'prices_include_vat': _vatOn,
      'show_vat': _vatOn,
      'notes': _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
      'status': _status,
      if (_eurExchangeRate != null) ...{
        'eur_exchange_rate': _eurExchangeRate!.rate,
        'eur_exchange_rate_date': _eurExchangeRate!.rateDate.toIso8601String(),
        'eur_exchange_rate_source': _eurExchangeRate!.source,
      },
      'exchange_rate': _exchangeRate!.rate,
      'exchange_rate_date': _exchangeRate!.rateDate.toIso8601String(),
      'exchange_rate_source': _exchangeRate!.source,
      'items': _items
          .map(
            (row) => {
              if (row.productCode.isNotEmpty) 'product_code': row.productCode,
              'description': Product.deduplicateLines([row.description]),
              'quantity': row.quantity,
              'unit': row.unit.isEmpty ? 'Adet' : row.unit,
              'price_currency': row.currency,
              'source_list_price': row.listPrice,
              'source_unit_price': row.netPrice,
              'discount_rate': row.discountRate,
              'vat_rate': row.vatRate,
            },
          )
          .toList(),
    };

    try {
      final provider = context.read<QuoteProvider>();
      if (_isEdit) {
        await provider.update(widget.quoteId!, data);
      } else {
        await provider.create(data);
      }

      if (mounted) {
        _leaveApproved = true;
        context.go('/quotes');
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(buildErrorSnackBar('Teklif kaydedilemedi'));
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // Geri tuşu / sistem geri: kaydedilmemiş değişiklik varsa önce sor.
    return PopScope(
      canPop: !_hasUnsavedChanges,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || !await _confirmLeave() || !context.mounted) return;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          context.canPop() ? context.pop() : context.go('/quotes');
        });
      },
      child: _buildContent(context),
    );
  }

  Widget _buildContent(BuildContext context) {
    final customerProvider = context.watch<CustomerProvider>();
    final productProvider = context.watch<ProductProvider>();
    final quoteProvider = context.watch<QuoteProvider>();
    final customers = customerProvider.items;
    final products = productProvider.items
        .where((item) => item.isActive)
        .toList();
    final selectedCustomer = _selectedCustomer(customers);
    final isHistoricalRevision =
        _loadedQuote != null &&
        quoteProvider.isHistoricalRevision(_loadedQuote!);
    final nextRevisionNumber = _loadedQuote != null
        ? quoteProvider.nextRevisionNumberFor(_loadedQuote!)
        : 1;

    if (customerProvider.loading && customers.isEmpty) {
      return Scaffold(
        appBar: AppOperationAppBar(
          title: _isEdit ? 'Teklifi Düzenle' : 'Yeni Teklif',
          parentTitle: 'Teklifler',
          parentRoute: '/quotes',
        ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      appBar: AppOperationAppBar(
        title: _isEdit ? 'Teklifi Düzenle' : 'Yeni Teklif',
        parentTitle: 'Teklifler',
        parentRoute: '/quotes',
        confirmLeave: _confirmLeave,
      ),
      body: Form(
        key: _formKey,
        child: Column(
          children: [
            Expanded(
              child: AppScrollableBody(
                maxWidth: 1720,
                children: [
                  AppPageIntro(
                    badge: _loadedQuote != null
                        ? '${_loadedQuote!.quoteCode ?? 'Teklif'} • ${_loadedQuote!.revisionLabel}'
                        : 'Teklif Belgesi',
                    icon: Icons.request_quote_outlined,
                    title: _isEdit
                        ? 'Teklif belgesini güncelleyin'
                        : 'Yeni fiyat teklifi hazırlayın',
                    subtitle:
                        'USD, EUR ve TL kalemlerini aynı teklifte kullanabilirsiniz. Özgün fiyatlar ve kullanılan kurlar teklif kaydında korunur.',
                    trailing: Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        FilledButton.tonalIcon(
                          onPressed: () => _openQuickProductDialog(),
                          icon: const Icon(Icons.inventory_2_outlined),
                          label: const Text('Yeni Ürün'),
                        ),
                        FilledButton.icon(
                          onPressed: () => _printDraftQuote(customers),
                          icon: const Icon(Icons.print_outlined),
                          label: const Text('Teklif Çıktısı'),
                        ),
                      ],
                    ),
                  ),
                  if (_isEdit && _loadedQuote != null) ...[
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: isHistoricalRevision
                            ? const Color(0xFFFFFBEB)
                            : const Color(0xFFF0F9FF),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: isHistoricalRevision
                              ? const Color(0xFFF59E0B)
                              : const Color(0xFF38BDF8),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            isHistoricalRevision
                                ? Icons.history_edu_outlined
                                : Icons.verified_outlined,
                            color: isHistoricalRevision
                                ? const Color(0xFFD97706)
                                : const Color(0xFF0284C7),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              isHistoricalRevision
                                  ? 'Geçmiş revizyon (${_loadedQuote!.revisionLabel}) düzenleniyor. Mevcut kayıt yerinde değiştirilmez; gerçek bir değişiklik kaydettiğinizde R$nextRevisionNumber oluşturulur.'
                                  : 'Mevcut kayıt (${_loadedQuote!.revisionLabel}) korunur. Gerçek bir değişiklik kaydettiğinizde R$nextRevisionNumber oluşturulur; değişiklik yoksa yeni revizyon açılmaz.',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.textDark,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  AppSectionCard(
                    icon: Icons.currency_exchange_outlined,
                    title: 'TCMB Kur Bilgisi',
                    description:
                        'TL karşılıklar satırın para birimine ait kayıtlı kurla hesaplanır. USD toplamı tüm satırların USD karşılığıdır.',
                    trailing: FilledButton.tonalIcon(
                      onPressed: _rateLoading ? null : _loadExchangeRate,
                      icon: _rateLoading
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.refresh_outlined),
                      label: const Text('Kuru Yenile'),
                    ),
                    children: [
                      if (_rateError != null)
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFF4E5),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: const Color(0xFFF4C26B)),
                          ),
                          child: Text(
                            _rateError!,
                            style: const TextStyle(
                              color: Color(0xFF8A5A00),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      if (_exchangeRate != null &&
                          (_exchangeRate!.stale ||
                              (_eurExchangeRate?.stale ?? false)))
                        Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFF8E1),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFFFFB300)),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.cloud_off_rounded,
                                color: Color(0xFFF57F17),
                                size: 20,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'TCMB çevrimiçi bağlantısı kurulamadı. Son doğrulanmış önbellek kuru kullanılıyor '
                                  '(${DateFormat('dd.MM.yyyy').format(_exchangeRate!.rateDate)}).',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFFE65100),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (_exchangeRate != null)
                        AdaptiveFieldRow(
                          maxColumns: 3,
                          minItemWidth: 220,
                          children: [
                            _RateInfoPanel(
                              label: 'USD/TRY Kuru',
                              value: _fmt.format(_exchangeRate!.rate),
                            ),
                            if (_eurExchangeRate != null)
                              _RateInfoPanel(
                                label: 'EUR/TRY Kuru',
                                value:
                                    '${_fmt.format(_eurExchangeRate!.rate)} • ${DateFormat('dd.MM.yyyy').format(_eurExchangeRate!.rateDate)} • ${_eurExchangeRate!.source}',
                              ),
                            _RateInfoPanel(
                              label: 'Bülten Tarihi',
                              value: DateFormat(
                                'dd.MM.yyyy',
                                'tr_TR',
                              ).format(_exchangeRate!.rateDate),
                            ),
                            _RateInfoPanel(
                              label: 'Kaynak',
                              value: _exchangeRate!.source,
                            ),
                          ],
                        )
                      else
                        const SizedBox.shrink(),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFF7E8),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: const Color(0xFFF5D18C)),
                        ),
                        child: const Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.info_outline_rounded,
                              color: Color(0xFF9A6A00),
                            ),
                            SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                'Kaydetmeden önce kur değişirse teklifte görünen TL fiyatlar da değişir. Teklif kaydedildiğinde kullanılan TCMB kuru bu belgeye sabit snapshot olarak yazılır.',
                                style: TextStyle(
                                  color: Color(0xFF6F4B00),
                                  fontSize: 13,
                                  height: 1.45,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  AppSectionCard(
                    icon: Icons.description_outlined,
                    title: 'Belge Bilgileri',
                    description:
                        'Firma seçimi, belge tarihi ve geçerlilik bilgileri teklif üst bilgisini oluşturur.',
                    children: [
                      AdaptiveFieldRow(
                        maxColumns: 3,
                        minItemWidth: 220,
                        children: [
                          KeyedSubtree(
                            key: _customerFieldKey,
                            child: FormField<int>(
                              key: _customerFormFieldKey,
                              validator: (_) => _customerId == null
                                  ? 'Firma seçmeniz gerekiyor.'
                                  : null,
                              builder: (field) => CustomerSearchField(
                                customers: customers,
                                selected: selectedCustomer,
                                focusRequest: _customerFocus,
                                errorText: field.errorText,
                                onSelected: _selectCustomer,
                                onCreateNew: _createCustomer,
                              ),
                            ),
                          ),
                          AppDatePickerField(
                            label: 'Teklif Tarihi',
                            icon: Icons.calendar_today_outlined,
                            value: DateFormat('dd.MM.yyyy').format(_issuedAt),
                            onTap: _pickIssueDate,
                          ),
                          AppDatePickerField(
                            label: 'Geçerlilik',
                            icon: Icons.event_available_outlined,
                            value: _validUntil == null
                                ? null
                                : DateFormat('dd.MM.yyyy').format(_validUntil!),
                            onTap: _pickValidUntilDate,
                            placeholder: 'Tarih seçin',
                          ),
                        ],
                      ),
                      AdaptiveFieldRow(
                        maxColumns: 2,
                        minItemWidth: 260,
                        children: [
                          TextFormField(
                            key: const ValueKey('quote_title_field'),
                            controller: _titleCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Teklif Basligi',
                              prefixIcon: Icon(Icons.title_outlined),
                            ),
                            validator: (value) =>
                                value == null || value.trim().isEmpty
                                ? 'Zorunlu alan'
                                : null,
                          ),
                          DropdownButtonFormField<String>(
                            key: ValueKey(_status),
                            initialValue: _status,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Durum',
                              prefixIcon: Icon(Icons.flag_outlined),
                            ),
                            items: const [
                              DropdownMenuItem(
                                value: 'draft',
                                child: Text('Taslak'),
                              ),
                              DropdownMenuItem(
                                value: 'sent',
                                child: Text('Gönderildi'),
                              ),
                              DropdownMenuItem(
                                value: 'accepted',
                                child: Text('Kabul Edildi'),
                              ),
                              DropdownMenuItem(
                                value: 'rejected',
                                child: Text('Reddedildi'),
                              ),
                              DropdownMenuItem(
                                value: 'expired',
                                child: Text('Süresi Doldu'),
                              ),
                            ],
                            onChanged: (value) =>
                                setState(() => _status = value!),
                          ),
                        ],
                      ),
                      if (selectedCustomer != null)
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF5F8FB),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: const Color(0xFFD8E3EE)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                selectedCustomer.companyName,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                [
                                  if ((selectedCustomer.contactName ?? '')
                                      .isNotEmpty)
                                    selectedCustomer.contactName!,
                                  if ((selectedCustomer.phone ?? '').isNotEmpty)
                                    selectedCustomer.phone!,
                                  if ((selectedCustomer.address ?? '')
                                      .isNotEmpty)
                                    selectedCustomer.address!,
                                ].join('  •  '),
                                style: const TextStyle(
                                  color: Color(0xFF607085),
                                  height: 1.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  AppSectionCard(
                    icon: Icons.assignment_outlined,
                    title: 'Kapsam ve Ticari Kosullar',
                    description:
                        'Teklif açıklaması, teslimat süresi ve ödeme koşulları belgeyle birlikte kur snapshot notuna da eklenir.',
                    children: [
                      TextFormField(
                        controller: _descCtrl,
                        maxLines: 3,
                        decoration: const InputDecoration(
                          labelText: 'Teklif Açıklaması',
                          alignLabelWithHint: true,
                          prefixIcon: Icon(Icons.notes_outlined),
                        ),
                      ),
                      AdaptiveFieldRow(
                        maxColumns: 2,
                        minItemWidth: 260,
                        children: [
                          TextFormField(
                            controller: _deliveryCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Teslimat Süresi',
                              prefixIcon: Icon(Icons.local_shipping_outlined),
                            ),
                          ),
                          TextFormField(
                            controller: _paymentCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Ödeme Koşulları',
                              prefixIcon: Icon(Icons.payments_outlined),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  AppSectionCard(
                    icon: Icons.view_list_outlined,
                    title: 'Teklif Kalemleri',
                    description:
                        'Fiyatları kendi para biriminde ve KDV hariç girin. KDV açıksa genel toplama eklenir.',
                    trailing: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilledButton.tonalIcon(
                          onPressed: _openQuickQuote,
                          icon: const Icon(Icons.auto_fix_high, size: 18),
                          label: const Text('Hızlı Teklif'),
                        ),
                        TextButton.icon(
                          onPressed: _openTemplates,
                          icon: const Icon(Icons.folder_open),
                          label: const Text('Şablondan Ekle'),
                        ),
                        TextButton.icon(
                          onPressed: _saveTemplate,
                          icon: const Icon(Icons.bookmark_add_outlined),
                          label: const Text('Şablon Kaydet'),
                        ),
                        TextButton.icon(
                          onPressed: _bulkDiscount,
                          icon: const Icon(Icons.percent, size: 18),
                          label: const Text('Toplu İskonto'),
                        ),
                        TextButton.icon(
                          onPressed: () => _openQuickProductDialog(),
                          icon: const Icon(
                            Icons.inventory_2_outlined,
                            size: 18,
                          ),
                          label: const Text('Yeni Ürün'),
                        ),
                        TextButton.icon(
                          onPressed: _addItem,
                          icon: const Icon(Icons.add, size: 18),
                          label: const Text('Kalem Ekle'),
                        ),
                      ],
                    ),
                    children: [
                      for (final entry in _items.asMap().entries)
                        _QuoteItemCard(
                          key: ObjectKey(entry.value),
                          row: entry.value,
                          products: products,
                          canDelete: _items.length > 1,
                          fmt: _fmt,
                          exchangeRate: _rowRate(entry.value),
                          vatOn: _vatOn,
                          onDelete: () => _removeItem(entry.key),
                          onMoveUp: entry.key > 0
                              ? () => _moveItem(entry.key, -1)
                              : null,
                          onMoveDown: entry.key < _items.length - 1
                              ? () => _moveItem(entry.key, 1)
                              : null,
                          onChanged: () => setState(() {}),
                          onQuickCreate: () =>
                              _openQuickProductDialog(targetRow: entry.value),
                          onProductSelected: (productId) => _applyProductToRow(
                            entry.value,
                            products
                                .where((item) => item.id == productId)
                                .firstOrNull,
                          ),
                        ),
                      _VatSwitch(
                        value: _vatOn,
                        onChanged: (value) => setState(() => _vatOn = value),
                      ),
                      _SummaryPanel(
                        fmt: _fmt,
                        nativeTotals: _buildDraftQuote(
                          null,
                        ).nativeTotalsFor(withVat: _vatOn),
                        subtotalUsd: _subtotalUsd,
                        subtotalTry: _subtotalTry,
                        vatTotalUsd: _vatTotalUsd,
                        vatTotalTry: _vatTotalTry,
                        grandTotalUsd: _grandTotalUsd,
                        grandTotalTry: _grandTotalTry,
                        showVat: _vatOn,
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  AppSectionCard(
                    icon: Icons.gavel_outlined,
                    title: 'Ek Kosullar ve Notlar',
                    description:
                        'Belgenin alt bölümünde yer alan açıklama ve koşul maddeleri burada tutulur.',
                    children: [
                      TextFormField(
                        controller: _termsCtrl,
                        maxLines: 5,
                        decoration: const InputDecoration(
                          labelText: 'Açıklamalar ve Koşullar',
                          alignLabelWithHint: true,
                          prefixIcon: Icon(Icons.rule_folder_outlined),
                        ),
                      ),
                      TextFormField(
                        controller: _notesCtrl,
                        maxLines: 4,
                        decoration: const InputDecoration(
                          labelText: 'Ek Notlar',
                          alignLabelWithHint: true,
                          prefixIcon: Icon(Icons.sticky_note_2_outlined),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                ],
              ),
            ),
            Container(
              key: const ValueKey('quote_sticky_action_bar'),
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.white,
                border: const Border(top: BorderSide(color: Color(0xFFD8E3EE))),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.04),
                    blurRadius: 12,
                    offset: const Offset(0, -4),
                  ),
                ],
              ),
              child: SafeArea(
                top: false,
                child: Align(
                  alignment: Alignment.center,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1720),
                    child: Row(
                      children: [
                        Expanded(
                          child: Wrap(
                            spacing: 16,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                '${_vatOn ? 'KDV dahil' : 'KDV hariç'}: ${_fmt.format(_vatOn ? _grandTotalUsd : _subtotalUsd)} USD',
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.textMedium,
                                ),
                              ),
                              Text(
                                '${_fmt.format(_vatOn ? _grandTotalTry : _subtotalTry)} ₺',
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.primary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 16),
                        FilledButton.icon(
                          key: const ValueKey('quote_submit_button'),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(200, 48),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 24,
                              vertical: 14,
                            ),
                          ),
                          onPressed: _saving ? null : _submit,
                          icon: _saving
                              ? const SizedBox(
                                  height: 18,
                                  width: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : Icon(
                                  _isEdit
                                      ? Icons.save_outlined
                                      : Icons.request_quote_outlined,
                                ),
                          label: Text(
                            _isEdit ? 'Teklifi Güncelle' : 'Teklifi Kaydet',
                          ),
                        ),
                      ],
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

class _QuoteItemCard extends StatelessWidget {
  final _ItemRow row;
  final List<Product> products;
  final bool canDelete;
  final NumberFormat fmt;
  final double exchangeRate;
  final bool vatOn;
  final VoidCallback onDelete;
  final VoidCallback? onMoveUp;
  final VoidCallback? onMoveDown;
  final VoidCallback onChanged;
  final VoidCallback onQuickCreate;
  final ValueChanged<int?> onProductSelected;

  const _QuoteItemCard({
    super.key,
    required this.row,
    required this.products,
    required this.canDelete,
    required this.fmt,
    required this.exchangeRate,
    required this.vatOn,
    required this.onDelete,
    this.onMoveUp,
    this.onMoveDown,
    required this.onChanged,
    required this.onQuickCreate,
    required this.onProductSelected,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FBFD),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFD8E3EE)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final desktop = constraints.maxWidth >= 860;
          final compact = constraints.maxWidth < 620;

          final codeField = TextFormField(
            controller: row.codeCtrl,
            decoration: const InputDecoration(
              labelText: 'Kod',
              prefixIcon: Icon(Icons.qr_code_2_outlined),
            ),
          );

          final descField = TextFormField(
            controller: row.descCtrl,
            minLines: 1,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Ürün / Hizmet Adı',
              alignLabelWithHint: true,
              prefixIcon: Icon(Icons.inventory_2_outlined),
            ),
            validator: (value) =>
                value == null || value.trim().isEmpty ? 'Zorunlu alan' : null,
            onChanged: (_) => onChanged(),
          );

          final currencyField = DropdownButtonFormField<String>(
            key: ValueKey('currency-${row.currency}'),
            initialValue: row.currency,
            decoration: const InputDecoration(labelText: 'Para Birimi'),
            items: [
              'USD',
              'EUR',
              'TRY',
            ].map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
            onChanged: (value) {
              if (value != null) {
                row.currency = value;
                onChanged();
              }
            },
          );

          final discountField = TextFormField(
            controller: row.discountCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'Satır iskontosu (%)',
              helperText:
                  'Net birim: ${fmt.format(row.netPrice)} ${row.currency}',
              prefixIcon: const Icon(Icons.percent),
            ),
            validator: _validateDiscount,
            onChanged: (_) => onChanged(),
          );

          final totalBadge = Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFFE8F0FA),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              exchangeRate > 0
                  ? 'Toplam: ${fmt.format(row.lineTotal(vatOn))} ${row.currency}  •  ${fmt.format(row.lineTotalTry(vatOn, exchangeRate))} ₺'
                  : 'Toplam: ${fmt.format(row.lineTotal(vatOn))} ${row.currency}',
              style: const TextStyle(
                color: Color(0xFF1F5EA8),
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          );

          final actionButtons = Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: 'Kalemi yukarı taşı',
                onPressed: onMoveUp,
                icon: const Icon(Icons.arrow_upward, size: 18),
              ),
              IconButton(
                tooltip: 'Kalemi aşağı taşı',
                onPressed: onMoveDown,
                icon: const Icon(Icons.arrow_downward, size: 18),
              ),
              IconButton.filledTonal(
                tooltip: 'Bu kalemden hızlı ürün oluştur',
                onPressed: onQuickCreate,
                icon: const Icon(Icons.add_box_outlined),
              ),
              if (canDelete) ...[
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  onPressed: onDelete,
                  icon: const Icon(Icons.delete_outline),
                ),
              ],
            ],
          );

          if (desktop) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(flex: 5, child: _buildProductSelector()),
                    const SizedBox(width: 12),
                    Expanded(flex: 2, child: codeField),
                    const SizedBox(width: 12),
                    SizedBox(width: 136, child: currencyField),
                    const SizedBox(width: 8),
                    actionButtons,
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 4, child: descField),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 5,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ..._wideValueFields(row, onChanged),
                          const SizedBox(width: 12),
                          Expanded(child: discountField),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Align(alignment: Alignment.centerRight, child: totalBadge),
              ],
            );
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [actionButtons],
              ),
              const SizedBox(height: 8),
              _buildProductSelector(),
              const SizedBox(height: 12),
              codeField,
              const SizedBox(height: 12),
              descField,
              const SizedBox(height: 12),
              currencyField,
              const SizedBox(height: 12),
              if (compact)
                Column(children: _compactValueFields(row, onChanged))
              else
                Row(children: _wideValueFields(row, onChanged)),
              const SizedBox(height: 12),
              discountField,
              const SizedBox(height: 14),
              Align(alignment: Alignment.centerRight, child: totalBadge),
            ],
          );
        },
      ),
    );
  }

  Widget _buildProductSelector() {
    if (products.isEmpty) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: const Color(0xFFF4F8FC),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFD8E3EE)),
        ),
        child: Row(
          children: [
            const Icon(Icons.inventory_2_outlined, color: AppTheme.textMedium),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                'Kayıtlı ürün yok. Kalemi manuel girebilir veya önce ürün ekleyebilirsiniz.',
                style: TextStyle(
                  fontSize: 12,
                  color: AppTheme.textMedium,
                  height: 1.4,
                ),
              ),
            ),
            TextButton(
              onPressed: onQuickCreate,
              child: const Text('Ürün Ekle'),
            ),
          ],
        ),
      );
    }

    final selectedProduct = row.selectedProductId == null
        ? null
        : products
              .where((product) => product.id == row.selectedProductId)
              .firstOrNull;
    final dropdown = ProductSearchField(
      products: products,
      selected: selectedProduct,
      focusRequest: row.searchFocus,
      onSelected: (product) => onProductSelected(product.id),
      onClear: () => onProductSelected(null),
    );

    // Ağaç şekli sabit: görsel gelip gidince odaktaki arama alanı yeniden
    // yaratılmaz (yalnız yanına görsel eklenir).
    final showImage = selectedProduct != null && selectedProduct.hasValidImage;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (showImage) ...[
          ProductImage(
            key: ValueKey('quote_item_image_${selectedProduct.id}'),
            product: selectedProduct,
            size: 44,
            showPlaceholder: false,
          ),
          const SizedBox(width: 10),
        ],
        Expanded(key: const ValueKey('product_search_slot'), child: dropdown),
      ],
    );
  }

  List<Widget> _compactValueFields(_ItemRow row, VoidCallback onChanged) => [
    TextFormField(
      controller: row.qtyCtrl,
      focusNode: row.qtyFocus,
      validator: (value) =>
          _validateAmount(value, positive: true, decimalPlaces: 4),
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: const InputDecoration(
        labelText: 'Miktar',
        prefixIcon: Icon(Icons.tag_outlined),
      ),
      onChanged: (_) => onChanged(),
    ),
    const SizedBox(height: 12),
    TextFormField(
      controller: row.unitCtrl,
      decoration: const InputDecoration(
        labelText: 'Birim',
        prefixIcon: Icon(Icons.straighten_outlined),
      ),
      onChanged: (_) => onChanged(),
    ),
    const SizedBox(height: 12),
    TextFormField(
      controller: row.priceCtrl,
      validator: (value) => _validateAmount(value, decimalPlaces: 4),
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(
        labelText: 'Liste Fiyatı (${row.currency})',
        prefixIcon: Icon(Icons.payments_outlined),
      ),
      onChanged: (_) => onChanged(),
    ),
    if (vatOn) const SizedBox(height: 12),
    if (vatOn)
      TextFormField(
        controller: row.vatCtrl,
        validator: (value) =>
            _validateAmount(value, maximum: 100, decimalPlaces: 2),
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: const InputDecoration(
          labelText: 'KDV %',
          prefixIcon: Icon(Icons.percent_outlined),
        ),
        onChanged: (_) => onChanged(),
      ),
  ];

  List<Widget> _wideValueFields(_ItemRow row, VoidCallback onChanged) {
    final children = <Widget>[
      Expanded(
        child: TextFormField(
          controller: row.qtyCtrl,
          focusNode: row.qtyFocus,
          validator: (value) =>
              _validateAmount(value, positive: true, decimalPlaces: 4),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'Miktar',
            prefixIcon: Icon(Icons.tag_outlined),
          ),
          onChanged: (_) => onChanged(),
        ),
      ),
      const SizedBox(width: 12, height: 12),
      Expanded(
        child: TextFormField(
          controller: row.unitCtrl,
          decoration: const InputDecoration(
            labelText: 'Birim',
            prefixIcon: Icon(Icons.straighten_outlined),
          ),
          onChanged: (_) => onChanged(),
        ),
      ),
      const SizedBox(width: 12, height: 12),
      Expanded(
        child: TextFormField(
          controller: row.priceCtrl,
          validator: (value) => _validateAmount(value, decimalPlaces: 4),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: 'Liste Fiyatı (${row.currency})',
            prefixIcon: Icon(Icons.payments_outlined),
          ),
          onChanged: (_) => onChanged(),
        ),
      ),
      if (vatOn) const SizedBox(width: 12, height: 12),
      if (vatOn)
        Expanded(
          child: TextFormField(
            controller: row.vatCtrl,
            validator: (value) =>
                _validateAmount(value, maximum: 100, decimalPlaces: 2),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'KDV %',
              prefixIcon: Icon(Icons.percent_outlined),
            ),
            onChanged: (_) => onChanged(),
          ),
        ),
    ];

    return children;
  }
}

/// Kullanıcının gördüğü tek KDV kontrolü.
class _VatSwitch extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;

  const _VatSwitch({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return SwitchListTile.adaptive(
      key: const ValueKey('quote_show_vat_switch'),
      value: value,
      onChanged: onChanged,
      contentPadding: EdgeInsets.zero,
      title: Text(
        value ? 'KDV: Açık' : 'KDV: Kapalı',
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
      subtitle: Text(
        value
            ? 'KDV hesaplanır ve genel toplama eklenir. Çıktıda "Fiyatlara KDV dahildir" yazar.'
            : 'Fiyatlar KDV hariç verilir, toplama KDV eklenmez. Çıktıda "Fiyatlar KDV hariçtir" yazar.',
      ),
    );
  }
}

class _SummaryPanel extends StatelessWidget {
  final NumberFormat fmt;
  final Map<String, double> nativeTotals;
  final double subtotalUsd;
  final double subtotalTry;
  final double vatTotalUsd;
  final double vatTotalTry;
  final double grandTotalUsd;
  final double grandTotalTry;
  final bool showVat;

  const _SummaryPanel({
    required this.fmt,
    required this.nativeTotals,
    required this.subtotalUsd,
    required this.subtotalTry,
    required this.vatTotalUsd,
    required this.vatTotalTry,
    required this.grandTotalUsd,
    required this.grandTotalTry,
    this.showVat = true,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFFEEF5FB),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        children: [
          for (final entry in nativeTotals.entries) ...[
            _summaryRow(
              showVat
                  ? '${entry.key} kalemleri (KDV dahil)'
                  : '${entry.key} kalemleri',
              entry.value,
              currency: entry.key,
            ),
            const SizedBox(height: 8),
          ],
          if (showVat) ...[
            _summaryRow(
              'Ara Toplam (USD karşılığı)',
              subtotalUsd,
              currency: 'USD',
            ),
            const SizedBox(height: 8),
            _summaryRow('Ara Toplam (TL)', subtotalTry),
            const SizedBox(height: 8),
            _summaryRow('KDV (USD karşılığı)', vatTotalUsd, currency: 'USD'),
            const SizedBox(height: 8),
            _summaryRow('Toplam KDV (TL)', vatTotalTry),
            const Divider(height: 24),
          ],
          _summaryRow(
            'Genel Toplam (USD karşılığı)',
            showVat ? grandTotalUsd : subtotalUsd,
            currency: 'USD',
          ),
          const Divider(height: 24),
          _summaryRow(
            showVat ? 'Genel Toplam (TL)' : 'Genel Toplam (TL, KDV hariç)',
            showVat ? grandTotalTry : subtotalTry,
            highlighted: true,
          ),
        ],
      ),
    );
  }

  Widget _summaryRow(
    String label,
    double value, {
    bool highlighted = false,
    String currency = 'TRY',
  }) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontWeight: highlighted ? FontWeight.w800 : FontWeight.w600,
              color: highlighted
                  ? const Color(0xFF17304C)
                  : const Color(0xFF5A6B7F),
            ),
          ),
        ),
        Text(
          '${fmt.format(value)} ${currency == 'TRY' ? '₺' : currency}',
          style: TextStyle(
            fontSize: highlighted ? 18 : 14,
            fontWeight: highlighted ? FontWeight.w800 : FontWeight.w700,
            color: highlighted
                ? const Color(0xFF1F5EA8)
                : const Color(0xFF17304C),
          ),
        ),
      ],
    );
  }
}

class _ItemRow {
  final TextEditingController codeCtrl;
  final TextEditingController descCtrl;
  final TextEditingController qtyCtrl;
  final TextEditingController unitCtrl;
  final TextEditingController priceCtrl;
  final TextEditingController discountCtrl;
  final TextEditingController vatCtrl;
  int? selectedProductId;
  String currency;
  final SearchFocusRequest searchFocus = SearchFocusRequest();
  final FocusNode qtyFocus = FocusNode();

  _ItemRow({
    required this.codeCtrl,
    required this.descCtrl,
    required this.qtyCtrl,
    required this.unitCtrl,
    required this.priceCtrl,
    TextEditingController? discountCtrl,
    required this.vatCtrl,
    this.selectedProductId,
    this.currency = 'USD',
  }) : discountCtrl = discountCtrl ?? TextEditingController(text: '0');

  factory _ItemRow.empty() => _ItemRow(
    codeCtrl: TextEditingController(),
    descCtrl: TextEditingController(),
    qtyCtrl: TextEditingController(text: '1'),
    unitCtrl: TextEditingController(text: 'Adet'),
    priceCtrl: TextEditingController(),
    vatCtrl: TextEditingController(text: '20'),
  );

  String get productCode => codeCtrl.text.trim();
  String get description => descCtrl.text.trim();
  double get quantity => _finiteNumber(qtyCtrl.text, fallback: 1);
  String get unit => unitCtrl.text.trim();
  double get listPrice => _finiteNumber(priceCtrl.text);
  double get discountRate => _finiteNumber(discountCtrl.text);
  double get netPrice =>
      QuoteCalculation.money(listPrice * (1 - discountRate / 100));
  double get vatRate => _finiteNumber(vatCtrl.text, fallback: 20);
  double get totalPrice {
    final sub = QuoteCalculation.money(quantity * netPrice);
    return sub + QuoteCalculation.money(sub * vatRate / 100);
  }

  double get netTotal => QuoteCalculation.money(quantity * netPrice);

  /// KDV anahtarına göre satır toplamı (satırın para biriminde).
  double lineTotal(bool withVat) => withVat ? totalPrice : netTotal;

  double lineTotalTry(bool withVat, double exchangeRate) =>
      QuoteCalculation.money(lineTotal(withVat) * exchangeRate);

  void dispose() {
    codeCtrl.dispose();
    descCtrl.dispose();
    qtyCtrl.dispose();
    unitCtrl.dispose();
    priceCtrl.dispose();
    discountCtrl.dispose();
    vatCtrl.dispose();
    searchFocus.dispose();
    qtyFocus.dispose();
  }
}

double _finiteNumber(String text, {double fallback = 0}) {
  final value = double.tryParse(text.replaceAll(',', '.'));
  return value != null && value.isFinite ? value : fallback;
}

String? _validateAmount(
  String? text, {
  bool positive = false,
  double? maximum,
  required int decimalPlaces,
}) {
  final input = (text ?? '').replaceAll(',', '.');
  final value = double.tryParse(input);
  if (value == null ||
      !value.isFinite ||
      value < 0 ||
      (positive && value == 0) ||
      (maximum != null && value > maximum)) {
    return 'Geçerli ${positive ? 'pozitif ' : ''}tutar girin.';
  }
  final fraction = input.split('.');
  if (fraction.length == 2 && fraction[1].length > decimalPlaces) {
    return 'En fazla $decimalPlaces ondalık basamak kullanın.';
  }
  return null;
}

String? _validateDiscount(String? text) {
  final value = double.tryParse((text ?? '').replaceAll(',', '.'));
  if (value == null || !value.isFinite || value < 0 || value > 100) {
    return '0 ile 100 arasında bir oran girin.';
  }
  if ((value * 100 - (value * 100).round()).abs() > 0.000001) {
    return 'En fazla iki ondalık basamak kullanın.';
  }
  return null;
}

class _BulkDiscountDialog extends StatefulWidget {
  const _BulkDiscountDialog();
  @override
  State<_BulkDiscountDialog> createState() => _BulkDiscountDialogState();
}

class _BulkDiscountDialogState extends State<_BulkDiscountDialog> {
  final _form = GlobalKey<FormState>();
  final _controller = TextEditingController(text: '0');
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Toplu İskonto'),
    content: Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'Liste fiyatı bulunan bütün kalemlere uygulanır. Ardından her satırın iskontosunu ayrı değiştirebilirsiniz.',
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _controller,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'İskonto (%)'),
            validator: _validateDiscount,
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Vazgeç'),
      ),
      FilledButton(
        onPressed: () {
          if (_form.currentState!.validate()) {
            Navigator.pop(
              context,
              double.parse(_controller.text.replaceAll(',', '.')),
            );
          }
        },
        child: const Text('Uygula'),
      ),
    ],
  );
}

class _RateInfoPanel extends StatelessWidget {
  final String label;
  final String value;

  const _RateInfoPanel({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FBFD),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFD8E3EE)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              color: AppTheme.textMedium,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: const TextStyle(
              fontSize: 14,
              color: AppTheme.textDark,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
