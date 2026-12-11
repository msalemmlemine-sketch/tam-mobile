import 'dart:async';

import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../../services/institution_rep_service.dart';
import '../../services/representative_analysis.dart';
import '../../services/representative_overview.dart';
import '../../services/representative_pdf.dart';
import '../../services/representative_summary_pdf.dart';
import '../../services/supabase_service.dart';

class InstitutionRepScreen extends StatefulWidget {
  const InstitutionRepScreen({super.key});
  @override
  State<InstitutionRepScreen> createState() => _InstitutionRepScreenState();
}

class _InstitutionRepScreenState extends State<InstitutionRepScreen>
    with WidgetsBindingObserver {
  final _service = InstitutionRepService();
  late Future<InstitutionRepSnapshot?> _future;
  Timer? _timer;
  bool _exporting = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _future = _service.snapshot();
    _timer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) _refresh();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) _refresh();
  }

  Future<void> _refresh() async {
    final next = _service.snapshot();
    setState(() => _future = next);
    try {
      await next;
    } catch (_) {}
  }


  Future<void> _export(
    InstitutionRepSnapshot shown, {
    InstitutionRepMember? member,
    bool aggregate = false,
  }) async {
    if (_exporting) return;
    final actor = SupabaseService.user?.id;
    if (actor == null || !InstitutionRepService.canUseSnapshot(actor)) return;
    setState(() => _exporting = true);
    try {
      final kind = aggregate ? 'كشف إجمالي' : member != null ? 'كشف فردي' : 'كشف جماعي';
      final allowed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(kind),
          content: Text(aggregate
            ? 'يتضمن إجماليات المؤسسات فقط، دون أسماء أو تفاصيل دفعات فردية.'
            : 'يتضمن بيانات اشتراكات ضمن نطاقك فقط. شاركه مع الجهة المخوّلة.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('مشاركة PDF')),
          ],
        ),
      );
      if (!mounted || allowed != true || !InstitutionRepService.canUseSnapshot(actor)) return;
      final fresh = await _service.snapshot();
      if (!mounted || !InstitutionRepService.canUseSnapshot(actor)) return;
      if (fresh == null || fresh.scope != shown.scope ||
          fresh.institution != shown.institution || fresh.members.isEmpty) {
        _notice('لم يعد الكشف متاحًا. حدّث القائمة وأعد المحاولة.');
        return;
      }
      final data = RepresentativeOverview.fromInstitution(fresh);
      final memberId = member?.scopeMemberId;
      final selected = memberId == null || memberId.isEmpty ? null : data.byScopedIdentity(memberId);
      if (member != null && (selected == null || selected.name != member.name ||
          selected.institution != member.institutionName)) {
        _notice('تعذّر تحديد المنتسب بعد التحديث. حدّث القائمة وأعد الاختيار.');
        return;
      }
      final bytes = aggregate
        ? await RepresentativeSummaryPdf.build(
            analysis: RepresentativeAnalysis.fromSnapshot(data),
            asOf: data.asOf, scopeLabel: data.name,
            collectionPhone: data.collectionPhone,
          )
        : await RepresentativePdf.build(data, member: selected);
      if (!mounted || !InstitutionRepService.canUseSnapshot(actor)) return;
      await Printing.sharePdf(
        bytes: bytes,
        filename: aggregate ? 'tam-institution-totals.pdf'
          : member == null ? 'tam-group-subscriptions.pdf' : 'tam-member-subscription.pdf',
      );
    } catch (_) {
      if (mounted) _notice('تعذّر إعداد ملف PDF. تحقّق من الاتصال ثم أعد المحاولة.');
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  void _notice(String message) => ScaffoldMessenger.of(context)
    .showSnackBar(SnackBar(content: Text(message)));

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('وضعية المؤسسة أو المقاطعة'),
      actions: [
        IconButton(
          onPressed: _refresh,
          icon: const Icon(Icons.refresh),
          tooltip: 'تحديث',
        ),
      ],
    ),
    body: FutureBuilder<InstitutionRepSnapshot?>(
      future: _future,
      builder: (context, snapshot) {
        // Never display old data while permission is being checked again.
        if (snapshot.connectionState != ConnectionState.done)
          return const Center(child: CircularProgressIndicator());
        if (snapshot.hasError)
          return Center(
            child: TextButton(
              onPressed: _refresh,
              child: const Text(
                'تعذر التحقق من الصلاحية أو تحميل البيانات. أعد المحاولة.',
              ),
            ),
          );
        final data = snapshot.data;
        if (data == null)
          return const Center(
            child: Text('لا توجد صلاحية ممثل مؤسسة أو مقاطعة لهذا الحساب.'),
          );
        final totalDue = data.members.fold<int>(0, (n, m) => n + m.ledger.due);
        final totalPaid = data.members.fold<int>(
          0,
          (n, m) => n + m.ledger.received,
        );
        final totalRemaining = data.members.fold<int>(
          0,
          (n, m) => n + m.ledger.remaining,
        );
        return RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(14),
            children: [
              Text(
                '${data.scope == 'district' ? 'المقاطعة' : 'المؤسسة'}: ${data.institution}',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const Text('للاطلاع فقط • بيانات النطاق المحدد'),
              Text(
                'حتى ${data.asOf.toIso8601String().substring(0, 10)} • الاشتراك الشهري ${data.monthlyRate} أوقية',
              ),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('عدد المنتسبين: ${data.members.length}'),
                      Text('المستحق: $totalDue أوقية'),
                      Text('اشتراكات مستلمة: $totalPaid أوقية'),
                      Text('المتبقي: $totalRemaining أوقية'),
                    ],
                  ),
                ),
              ),
              if (data.members.isNotEmpty)
                Wrap(spacing: 8, runSpacing: 4, children: [
                  OutlinedButton.icon(
                    onPressed: _exporting ? null : () => _export(data),
                    icon: const Icon(Icons.picture_as_pdf_outlined),
                    label: const Text('كشف جماعي PDF'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _exporting ? null : () => _export(data, aggregate: true),
                    icon: const Icon(Icons.summarize_outlined),
                    label: const Text('كشف إجمالي PDF'),
                  ),
                ]),
              for (final m in data.members)
                Card(
                  child: ExpansionTile(
                    title: Text(m.name),
                    subtitle: Text(
                      '${data.scope == 'district' ? m.institutionName + '\n' : ''}المستحق ${m.ledger.due} | المدفوع ${m.ledger.received} | الدين ${m.ledger.remaining}',
                    ),
                    children: [
                      OutlinedButton.icon(
                        onPressed: _exporting ? null : () => _export(data, member: m),
                        icon: const Icon(Icons.picture_as_pdf_outlined),
                        label: const Text('كشف فردي PDF'),
                      ),
                      if (m.payments.isEmpty)
                        const ListTile(title: Text('لا توجد دفعات')),
                      for (final p in m.payments)
                        ListTile(
                          title: Text(
                            '${p.totalAmount} أوقية • سنة ${p.paymentYear}',
                          ),
                          subtitle: Text(
                            '${p.paymentDate ?? "تاريخ غير محدد"} | اشتراك ${p.subscriptionAmount} | بطاقة ${p.cardFee}${p.directToExecutive ? " | مباشر للتنفيذي" : ""}',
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
  );
}
