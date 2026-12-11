import '../models/expense_models.dart';

class SettlementEngine {
  /// Computes net balances per member in integer paise across all [expenses]
  /// and optional [settlements].
  /// Net balance = total paid − total owed + settlements paid − settlements received.
  static Map<String, int> computeNetBalancesPaise(
    List<Member> members,
    List<Expense> expenses, {
    List<RecordedSettlement> settlements = const [],
  }) {
    final Map<String, int> balances = {for (final m in members) m.id: 0};

    for (final expense in expenses) {
      // Payer gets credit for the full amount
      if (balances.containsKey(expense.payerId)) {
        balances[expense.payerId] =
            balances[expense.payerId]! + expense.totalAmountPaise;
      }
      // Each participant owes their share
      for (final entry in expense.sharesPaise.entries) {
        if (balances.containsKey(entry.key)) {
          balances[entry.key] = balances[entry.key]! - entry.value;
        }
      }
    }

    // Apply recorded settlements: debtor paid (debt decreases -> balance +),
    // creditor received (credit decreases -> balance -).
    for (final settlement in settlements) {
      if (balances.containsKey(settlement.debtorId)) {
        balances[settlement.debtorId] =
            balances[settlement.debtorId]! + settlement.amountPaise;
      }
      if (balances.containsKey(settlement.creditorId)) {
        balances[settlement.creditorId] =
            balances[settlement.creditorId]! - settlement.amountPaise;
      }
    }

    return balances;
  }

  /// High-precision Minimum Cash Flow greedy algorithm operating on integer paise.
  /// Produces at most N-1 transactions for N participants with zero floating-point drift.
  static List<SettlementTransaction> calculateOptimalSettlementsPaise(
    Map<String, int> netBalancesPaise,
  ) {
    // Split into debtors (owe money) and creditors (are owed money).
    // Ignore 1-paisa or zero balances? Keep exact > 0 so paise sums stay exact.
    final List<_Entry> debtors = netBalancesPaise.entries
        .where((e) => e.value < 0)
        .map((e) => _Entry(e.key, -e.value)) // store as positive debt in paise
        .toList()
      ..sort((a, b) => b.amountPaise.compareTo(a.amountPaise)); // largest first

    final List<_Entry> creditors = netBalancesPaise.entries
        .where((e) => e.value > 0)
        .map((e) => _Entry(e.key, e.value))
        .toList()
      ..sort((a, b) => b.amountPaise.compareTo(a.amountPaise)); // largest first

    final List<SettlementTransaction> transactions = [];

    int i = 0; // debtor pointer
    int j = 0; // creditor pointer

    while (i < debtors.length && j < creditors.length) {
      final debtor = debtors[i];
      final creditor = creditors[j];

      final settledPaise = debtor.amountPaise < creditor.amountPaise
          ? debtor.amountPaise
          : creditor.amountPaise;

      if (settledPaise > 0) {
        transactions.add(SettlementTransaction(
          debtorId: debtor.id,
          creditorId: creditor.id,
          amountPaise: settledPaise,
        ));
      }

      debtors[i] = _Entry(debtor.id, debtor.amountPaise - settledPaise);
      creditors[j] = _Entry(creditor.id, creditor.amountPaise - settledPaise);

      if (debtors[i].amountPaise <= 0) i++;
      if (creditors[j].amountPaise <= 0) j++;
    }

    return transactions;
  }

  /// Computes net balances per member in rupees (compatibility wrapper around
  /// [computeNetBalancesPaise]).
  static Map<String, double> computeNetBalances(
    List<Member> members,
    List<Expense> expenses, {
    List<RecordedSettlement> settlements = const [],
  }) {
    final paiseBalances = computeNetBalancesPaise(
      members,
      expenses,
      settlements: settlements,
    );
    return paiseBalances.map(
      (id, balPaise) => MapEntry(id, paiseToRupees(balPaise)),
    );
  }

  /// Compatibility wrapper around [calculateOptimalSettlementsPaise] accepting
  /// rupee balances.
  static List<SettlementTransaction> calculateOptimalSettlements(
    Map<String, double> netBalances,
  ) {
    final paiseBalances = netBalances.map(
      (id, bal) => MapEntry(id, rupeesToPaise(bal)),
    );
    return calculateOptimalSettlementsPaise(paiseBalances);
  }
}

/// Internal helper — entry for two-pointer iteration in integer paise.
class _Entry {
  final String id;
  final int amountPaise;
  const _Entry(this.id, this.amountPaise);
}
