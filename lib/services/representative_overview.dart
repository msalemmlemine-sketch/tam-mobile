import 'institution_rep_service.dart';
import 'subscription_ledger.dart';

/// Export projection of an authorized, already-calculated Android snapshot.
/// Scope IDs are used only for matching a selection and never printed.
class RepresentativeOverview {
  final String name;
  final String scope;
  final DateTime asOf;
  final int monthlyRate;
  final List<RepresentativeMember> members;
  final String? collectionPhone;
  const RepresentativeOverview(this.name, this.scope, this.asOf, this.monthlyRate,
    this.members, {this.collectionPhone});

  factory RepresentativeOverview.fromInstitution(InstitutionRepSnapshot s) =>
    RepresentativeOverview(s.institution, s.scope, s.asOf, s.monthlyRate,
      List.unmodifiable(s.members.map((m) => RepresentativeMember(
        m.name, m.institutionName, m.ledger.due, m.ledger.received,
        m.ledger.remaining, List.unmodifiable(m.payments.map((p) =>
          RepresentativePayment(p.paymentYear, p.paymentDate, ledgerUnits(p.subscriptionAmount)))),
        scopeMemberId: m.scopeMemberId,
      ))), collectionPhone: s.collectionPhone);

  RepresentativeMember? byScopedIdentity(String id) {
    final found = members.where((m) => m.scopeMemberId == id);
    return found.length == 1 ? found.single : null;
  }
}

class RepresentativeMember {
  final String name, institution;
  final int due, paid, remaining;
  final List<RepresentativePayment> payments;
  final String? scopeMemberId;
  const RepresentativeMember(this.name, this.institution, this.due, this.paid,
    this.remaining, this.payments, {this.scopeMemberId});
}

class RepresentativePayment {
  final int year;
  final String? date;
  final int amount;
  const RepresentativePayment(this.year, this.date, this.amount);
}
