import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/api_client.dart';

/// Called once after a saved form has been found, never from build or preview.
Future<void> recordFormOpen(String kind, int id) async {
  try {
    await ApiClient.instance.post<void>('/form-activity/$kind/$id');
  } catch (_) {
    // A telemetry failure must not interrupt the actual form or retry a POST.
  }
}

class FrequentForms extends StatelessWidget {
  const FrequentForms(this.kind, {super.key});
  final String kind;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Sık düzenlenenler',
    icon: const Icon(Icons.history),
    onPressed: () async {
      final id = await showModalBottomSheet<int>(
        context: context,
        useSafeArea: true,
        isScrollControlled: true,
        builder: (_) =>
            FractionallySizedBox(heightFactor: .72, child: _Ranking(kind)),
      );
      if (id != null && context.mounted) context.go('/$kind/$id/edit');
    },
  );
}

class _Ranking extends StatefulWidget {
  const _Ranking(this.kind);
  final String kind;
  @override
  State<_Ranking> createState() => _RankingState();
}

class _RankingState extends State<_Ranking> {
  late Future<List> rows = load();

  Future<List> load() async {
    final result = await ApiClient.instance.get<List>(
      '/form-activity/${widget.kind}',
    );
    return result.data ?? const [];
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                widget.kind == 'quotes'
                    ? 'Sık düzenlenen 10 teklif'
                    : 'Sık düzenlenen 10 servis formu',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            IconButton(
              tooltip: 'Yenile',
              onPressed: () => setState(() => rows = load()),
              icon: const Icon(Icons.refresh),
            ),
            IconButton(
              tooltip: 'Kapat',
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.close),
            ),
          ],
        ),
        const Text('Düzenlemek için açılma sayısına göre sıralanır.'),
        FutureBuilder<List>(
          future: rows,
          builder: (_, snapshot) {
            if (snapshot.hasError) {
              return const Text('Liste alınamadı. Yeniden deneyin.');
            }
            if (snapshot.connectionState != ConnectionState.done) {
              return const LinearProgressIndicator();
            }
            if (snapshot.data!.isEmpty) {
              return const Text('Henüz düzenleme için açılan kayıt yok.');
            }
            return Column(
              children: [
                for (final row in snapshot.data!)
                  InkWell(
                    onTap: () => Navigator.pop(context, row['id']),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  row['title'] ?? row['code'],
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                Text(
                                  [
                                    row['code'],
                                    if (widget.kind == 'quotes')
                                      row['customer'],
                                  ].whereType<String>().join(' · '),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            fit: FlexFit.loose,
                            child: Text(
                              "${row['count']} kez",
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    ),
  );
}
