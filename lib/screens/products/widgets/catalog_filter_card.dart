part of '../products_screen.dart';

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
  final bool open;
  final VoidCallback onToggle;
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
    required this.open,
    required this.onToggle,
    required this.onTypeChanged,
    required this.onStatusChanged,
    required this.onCategoryChanged,
    required this.onSubCategoryChanged,
    required this.onDeviceTypeChanged,
    required this.onSortChanged,
    required this.onClear,
  });

  static const _types = {
    'all': 'Tümü',
    'inventory': 'Stoklu Ürün',
    'service': 'Hizmet',
    'consumable': 'Sarf Malzeme',
    'spare_part': 'Yedek Parça',
  };
  static const _statuses = {
    'all': 'Tüm durumlar',
    'active': 'Sadece aktif',
    'inactive': 'Sadece pasif',
    'low_stock': 'Kritik stok',
    'tracked': 'Stok takibi açık',
  };
  static const _sorts = {
    _ProductSort.newest: 'Yeni eklenen',
    _ProductSort.name: 'Ada göre',
    _ProductSort.servicePrice: 'Servis fiyatı',
    _ProductSort.sitePrice: 'Site fiyatı',
    _ProductSort.stock: 'Stok miktarı',
  };

  Widget _choice<T>(
    String name,
    T current,
    Map<T, String> options,
    ValueChanged<T> changed,
  ) {
    return DropdownButtonFormField<T>(
      initialValue: current,
      isExpanded: true,
      decoration: InputDecoration(labelText: name),
      items: [
        for (final entry in options.entries)
          DropdownMenuItem<T>(
            value: entry.key,
            child: Text(
              entry.value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: (value) {
        if (value != null) changed(value);
      },
    );
  }

  Map<String, String> _taxonomy(List<String> values, String current) => {
    'all': 'Tümü',
    for (final value in {...values, current})
      if (value != 'all') value: value,
  };

  Widget _active(String name, String value, VoidCallback clear) =>
      OutlinedButton.icon(
        onPressed: clear,
        icon: const Icon(Icons.close_rounded),
        label: Text(
          '$name: $value',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final chips = [
      if (selectedType != 'all')
        _active(
          'Ürün türü',
          _types[selectedType] ?? selectedType,
          () => onTypeChanged('all'),
        ),
      if (selectedCategory != 'all')
        _active('Kategori', selectedCategory, () => onCategoryChanged('all')),
      if (selectedSubCategory != 'all')
        _active(
          'Alt kategori',
          selectedSubCategory,
          () => onSubCategoryChanged('all'),
        ),
      if (selectedDeviceType != 'all')
        _active(
          'Cihaz tipi',
          selectedDeviceType,
          () => onDeviceTypeChanged('all'),
        ),
      if (selectedStatus != 'all')
        _active(
          'Durum',
          _statuses[selectedStatus] ?? selectedStatus,
          () => onStatusChanged('all'),
        ),
      if (sort != _ProductSort.newest)
        _active(
          'Sıralama',
          _sorts[sort]!,
          () => onSortChanged(_ProductSort.newest),
        ),
    ];
    final count = chips.length;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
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
                        onPressed: searchController.clear,
                        icon: const Icon(Icons.close_rounded),
                        tooltip: 'Aramayı temizle',
                      ),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                OutlinedButton.icon(
                  onPressed: onToggle,
                  icon: const Icon(Icons.filter_alt_outlined),
                  label: Text(
                    chips.isEmpty ? 'Filtreler' : 'Filtreler ($count)',
                  ),
                ),
                Text(
                  '$filteredCount / $totalCount ürün',
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppTheme.textMedium,
                  ),
                ),
              ],
            ),
            if (chips.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  ...chips,
                  TextButton.icon(
                    onPressed: onClear,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('Filtreleri Temizle'),
                  ),
                ],
              ),
            ],
            if (open) ...[
              const SizedBox(height: 12),
              LayoutBuilder(
                builder: (context, constraints) {
                  const gap = 12.0;
                  final columns = constraints.maxWidth >= 780
                      ? 3
                      : constraints.maxWidth >= 520
                      ? 2
                      : 1;
                  final width =
                      (constraints.maxWidth - gap * (columns - 1)) / columns;
                  final controls = [
                    _choice('Ürün türü', selectedType, _types, onTypeChanged),
                    if (categories.isNotEmpty || selectedCategory != 'all')
                      _choice(
                        'Kategori',
                        selectedCategory,
                        _taxonomy(categories, selectedCategory),
                        onCategoryChanged,
                      ),
                    if (subCategories.isNotEmpty ||
                        selectedSubCategory != 'all')
                      _choice(
                        'Alt kategori',
                        selectedSubCategory,
                        _taxonomy(subCategories, selectedSubCategory),
                        onSubCategoryChanged,
                      ),
                    if (deviceTypes.isNotEmpty || selectedDeviceType != 'all')
                      _choice(
                        'Cihaz tipi',
                        selectedDeviceType,
                        _taxonomy(deviceTypes, selectedDeviceType),
                        onDeviceTypeChanged,
                      ),
                    _choice(
                      'Durum',
                      selectedStatus,
                      _statuses,
                      onStatusChanged,
                    ),
                    _choice('Sıralama', sort, _sorts, onSortChanged),
                  ];
                  return Wrap(
                    spacing: gap,
                    runSpacing: gap,
                    children: [
                      for (final control in controls)
                        SizedBox(width: width, child: control),
                    ],
                  );
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}
