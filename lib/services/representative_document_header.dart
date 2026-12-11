import 'package:pdf/widgets.dart' as pw;

import 'export_service.dart';
import 'receipt_payment_details.dart';

/// Uses only the union transfer number from the fresh, scoped response.
/// Does not query member data or reuse a number cached from a prior account.
class RepresentativeDocumentHeader {
  final ReceiptPaymentDetails _details;
  final pw.ImageProvider? _logo;
  RepresentativeDocumentHeader._(this._details, this._logo);

  static Future<RepresentativeDocumentHeader> load(
      String? collectionPhone) async {
    final number = ReceiptPaymentDetails.approvedNumber(collectionPhone ?? '');
    if (number == null) throw StateError('رقم التحويل غير متاح');
    final logo = await ExportService().loadOrganizationLogo();
    return RepresentativeDocumentHeader._(
      await ReceiptPaymentDetails.load(collectionPhone: number),
      logo,
    );
  }

  pw.Widget build({
    required String title,
    required String subtitle,
    required pw.Font bold,
    required pw.Font regular,
  }) =>
      _details.documentHeader(
        organization: 'نقابة تحالف أساتذة موريتانيا',
        title: title,
        subtitle: subtitle,
        logo: _logo,
        bold: bold,
        regular: regular,
      );
}
