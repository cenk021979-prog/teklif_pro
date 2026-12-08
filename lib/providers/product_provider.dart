import 'package:flutter/material.dart';

import '../core/api_exception.dart';
import '../core/product_search.dart';
import '../models/product.dart';
import '../services/product_service.dart';

class ProductProvider extends ChangeNotifier {
  final ProductService _service;
  List<Product> _items = [];
  bool _loading = false;
  String? _error;
  List<Product>? _searchItems;
  String _searchQuery = '';
  bool _searching = false;
  String? _searchError;
  int _loadRevision = 0;
  int _searchRevision = 0;
  bool _disposed = false;

  ProductProvider({ProductService? service})
    : _service = service ?? ProductService();

  // A catalog manager may open an inactive row that is absent from the
  // active inventory used by quote selection. Retain only that selected row.
  Product? _selectedInactiveProduct;

  void selectInactiveProduct(Product product) {
    _selectedInactiveProduct = product.isActive ? null : product;
  }

  Product? managedProduct(int? id) {
    final selected = _selectedInactiveProduct;
    return _items.where((item) => item.id == id).firstOrNull ??
        (selected != null && selected.id == id ? selected : null);
  }

  List<Product> get items => _items;
  bool get loading => _loading;
  String? get error => _error;
  List<Product>? get searchItems => _searchItems;
  String get searchQuery => _searchQuery;
  bool get searching => _searching;
  String? get searchError => _searchError;

  Future<void> load() async {
    final revision = ++_loadRevision;
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      final items = await _service.list();
      if (_disposed || revision != _loadRevision) return;
      _items = items;
    } catch (e) {
      if (_disposed || revision != _loadRevision) return;
      _error = parseApiError(e);
    } finally {
      if (!_disposed && revision == _loadRevision) {
        _loading = false;
        notifyListeners();
      }
    }
  }

  /// Search never replaces the full catalog used by quote and edit screens.
  Future<void> search(String query) async {
    final revision = ++_searchRevision;
    _searchQuery = query.trim();
    _searchItems = null;
    _searchError = null;
    _searching = _searchQuery.isNotEmpty;
    notifyListeners();
    if (!_searching) return;
    try {
      final results = await _service.list(search: _searchQuery);
      if (_disposed || revision != _searchRevision) return;
      _searchItems = results;
    } catch (e) {
      if (_disposed || revision != _searchRevision) return;
      _searchError = parseApiError(e);
    } finally {
      if (!_disposed && revision == _searchRevision) {
        _searching = false;
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  Future<Product> create(Map<String, dynamic> data) async {
    final product = await _service.create(data);
    _items.insert(0, product);
    if (_searchItems != null && matchesProductSearch(product, _searchQuery)) {
      _searchItems!.insert(0, product);
    }
    notifyListeners();
    return product;
  }

  Future<void> update(int id, Map<String, dynamic> data) async {
    final product = await _service.update(id, data);
    if (_selectedInactiveProduct?.id == id) selectInactiveProduct(product);
    final index = _items.indexWhere((item) => item.id == id);
    if (index != -1) {
      _items[index] = product;
    }
    if (_searchItems != null) {
      _searchItems!.removeWhere((item) => item.id == id);
      if ((product.isActive || _service.includeInactive) && matchesProductSearch(product, _searchQuery)) {
        _searchItems!.insert(0, product);
      }
    }
    notifyListeners();
  }

  Future<void> delete(int id) async {
    await _service.delete(id);
    _items.removeWhere((item) => item.id == id);
    _searchItems?.removeWhere((item) => item.id == id);
    notifyListeners();
  }
}
