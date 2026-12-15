import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../models/quote.dart';

Future<Set<int>?> chooseQuoteProductImages(
  BuildContext context,
  Quote quote,
  Map<int, Uint8List> images,
  Set<int> selected,
) {
  final draft = {...selected};
  final rows = images.keys.toList();
  return showDialog<Set<int>>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, update) => AlertDialog(
        title: const Text('Ürün görselleri'),
        contentPadding: const EdgeInsets.only(top: 8),
        insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
        content: SizedBox(
          width: 460,
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: rows.length + 1,
            itemBuilder: (context, i) {
              if (i == 0) {
                return CheckboxListTile(
                  title: Text('Tümünü seç (${draft.length}/${rows.length})'),
                  value: draft.length == rows.length,
                  onChanged: (value) => update(() {
                    draft.clear();
                    if (value == true) draft.addAll(rows);
                  }),
                );
              }
              final row = rows[i - 1];
              final item = quote.items[row];
              return CheckboxListTile(
                secondary: Image.memory(images[row]!, width: 44, height: 44),
                title: Text(
                  '${row + 1}. ${item.description}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                value: draft.contains(row),
                onChanged: (value) => update(() {
                  if (value == true) {
                    draft.add(row);
                  } else {
                    draft.remove(row);
                  }
                }),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, draft),
            child: const Text('Uygula'),
          ),
        ],
      ),
    ),
  );
}
