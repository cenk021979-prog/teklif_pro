import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../widgets/frequent_forms.dart';

import '../../providers/visit_provider.dart';
import 'service_form_screen.dart';
import 'visit_form_screen.dart';

/// Düzenleme: v2 (sade mobil form) kayıtları yeni formda, eski v1 kayıtları
/// kendi formunda açılır; eski servislerin hesap kuralı değişmez (TP-021).
class VisitEditScreen extends StatefulWidget {
  final int visitId;

  const VisitEditScreen({super.key, required this.visitId});

  @override
  State<VisitEditScreen> createState() => _VisitEditScreenState();
}

class _VisitEditScreenState extends State<VisitEditScreen> {
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final visits = context.read<VisitProvider>();
      if (visits.items.isEmpty) await visits.load();
      if (!mounted) return;
      if (visits.items.any((v) => v.id == widget.visitId)) {
        recordFormOpen('visits', widget.visitId);
      }
      setState(() => _loading = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final visit = context
        .read<VisitProvider>()
        .items
        .where((v) => v.id == widget.visitId)
        .firstOrNull;
    if (visit != null && !visit.isV2) {
      return VisitFormScreen(visitId: widget.visitId);
    }
    return ServiceFormScreen(visitId: widget.visitId);
  }
}
