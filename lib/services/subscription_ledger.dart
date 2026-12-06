import '../models/member.dart';
import '../models/subscription_payment.dart';
import 'subscription_calculator.dart';

/// Year and month represented as YYYYMM, preserving chronological order.
int periodKey(int year, int month) => year * 100 + month;

DateTime calendarDay(DateTime date) =>
    DateTime(date.year, date.month, date.day);

/// Cash reporting uses the actual payment date when available. Old import
/// rows may only specify a year/month: use the end of that period so the
/// payment is not shown in a historical report before it can be dated.
DateTime paymentReportDate(SubscriptionPayment payment) {
  final date = DateTime.tryParse(payment.paymentDate ?? '');
  if (date != null) return calendarDay(date);
  final month = payment.paymentMonth;
  if (month != null && month >= 1 && month <= 12) {
    return DateTime(payment.paymentYear, month + 1, 0);
  }
  return DateTime(payment.paymentYear, 12, 31);
}

class SubscriptionMonth {
  final int year;
  final int month;
  final int amount;
  final int allocated;

  const SubscriptionMonth({
    required this.year,
    required this.month,
    required this.amount,
    required this.allocated,
  });

  int get remaining => amount > allocated ? amount - allocated : 0;
}

class SubscriptionLedger {
  final List<SubscriptionMonth> months;
  final int received;
  final int unallocated;

  const SubscriptionLedger({
    required this.months,
    required this.received,
    required this.unallocated,
  });

  int get due => months.fold(0, (sum, row) => sum + row.amount);
  int get settled => months.fold(0, (sum, row) => sum + row.allocated);
  int get remaining => months.fold(0, (sum, row) => sum + row.remaining);

  /// The report is a snapshot, never a writer. A stored member-specific due
  /// wins over the period rate; the configured fallback applies only where
  /// neither exists. Unallocated receipts are visible separately and are
  /// never silently deemed to cover a month.
  static SubscriptionLedger calculate({
    required Member member,
    required DateTime asOf,
    required Map<int, int> rates,
    required Map<int, int> bookedDues,
    required Map<int, int> allocations,
    required int fallbackMonthlyRate,
    required int received,
    required int allocatedAcrossAllPeriods,
  }) {
    final start = DateTime(2026);
    final ref = calendarDay(asOf);
    final statusDate = DateTime.tryParse(member.statusDate ?? '');
    final cutoff = member.membershipStatus != 'active' && statusDate != null
        ? calendarDay(statusDate)
        : ref;
    // Original policy includes the month of suspension. Later status dates
    // must not pull earlier historical snapshots forward.
    final end = cutoff.isBefore(ref) ? cutoff : ref;
    final months = <SubscriptionMonth>[];
    var month = start;
    while (!month.isAfter(end)) {
      final key = periodKey(month.year, month.month);
      final amount = bookedDues[key] ?? rates[key] ?? fallbackMonthlyRate;
      // Never let an over-allocation or credit on one month offset a
      // different month in this view.
      final due = amount < 0 ? 0 : amount;
      final paid = (allocations[key] ?? 0).clamp(0, due).toInt();
      months.add(
        SubscriptionMonth(
          year: month.year,
          month: month.month,
          amount: due,
          allocated: paid,
        ),
      );
      month = DateTime(month.year, month.month + 1);
    }
    return SubscriptionLedger(
      months: List.unmodifiable(months),
      received: received,
      unallocated: received - allocatedAcrossAllPeriods,
    );
  }
}

int ledgerUnits(Object? value) =>
    value is num ? MoneyUtils.toMinorUnits(value) : 0;
