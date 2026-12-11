import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:tam_mobile/services/export_service.dart';
import 'package:tam_mobile/services/representative_analysis.dart';
import 'package:tam_mobile/services/representative_overview.dart';
import 'package:tam_mobile/services/representative_pdf.dart';
import 'package:tam_mobile/services/representative_summary_pdf.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('representative PDFs and staff reports use a validated transfer header', () async {
    final day = DateTime(2026, 12, 8);
    final payments = List.generate(105, (_) => const RepresentativePayment(2026, '2026-03-15', 100));
    final person = RepresentativeMember('FixtureMemberSecret', 'Example School 0',
        1200, 100, 1100, payments, scopeMemberId: 'rep-test-0');
    final members = [
      person,
      for (var i = 1; i < 80; i++)
        RepresentativeMember('FixtureMemberSecret-$i', 'Example School $i',
            1200, 100, 1100, const [], scopeMemberId: 'rep-test-$i'),
    ];
    final district = RepresentativeOverview('TestDistrict', 'district', day, 100,
        members, collectionPhone: '22222222');
    final institution = RepresentativeOverview('Example School 0', 'institution',
        day, 100, [person], collectionPhone: '22222222');

    expect(district.byScopedIdentity('rep-test-0'), same(person));
    expect(district.byScopedIdentity('not-in-scope'), isNull);
    await expectLater(
      RepresentativePdf.build(institution, member: members.last),
      throwsArgumentError,
    );
    await expectLater(
      RepresentativePdf.build(RepresentativeOverview(
        'Example School 0', 'institution', day, 100, [person])),
      throwsStateError,
    );

    final files = {
      'indiv.pdf': await RepresentativePdf.build(institution, member: person),
      'group.pdf': await RepresentativePdf.build(district),
      'aggregate.pdf': await RepresentativeSummaryPdf.build(
        analysis: RepresentativeAnalysis.fromSnapshot(district),
        asOf: day, scopeLabel: district.name, collectionPhone: district.collectionPhone,
      ),
      'staff.pdf': await ExportService().buildPdfTable(
        title: 'كشف الدفعات', headers: ['الاسم', 'المبلغ'],
        rows: List.generate(110, (n) => ['Fixture $n', '100']),
        includeCollectionHeader: true,
        loadCollectionPhone: () async => '22222222',
      ),
    };
    final output = Platform.environment['TAM_HEADER_QA'];
    for (final entry in files.entries) {
      expect(String.fromCharCodes(entry.value.take(5)), '%PDF-');
      if (output != null) {
        await Directory(output).create(recursive: true);
        await File('$output/${entry.key}').writeAsBytes(entry.value);
      }
    }
  });
}
