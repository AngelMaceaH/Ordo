import 'package:ordo/features/alerts/domain/system_alerts.dart';
import 'package:ordo/features/finance/domain/entities/transaction.dart';

/// Picks out the movements to review that the user has not been told about.
/// What is already on the device at start is not news.
final class NewPending {
  Set<String>? _seen;

  List<Transaction> take(List<Transaction> pending) {
    final seen = _seen;
    if (seen == null) {
      _seen = {for (final tx in pending) tx.id};
      return const [];
    }
    return [
      for (final tx in pending)
        if (seen.add(tx.id)) tx,
    ];
  }
}

/// One notice for all of [fresh] (not empty), so a sync that brings many
/// movements does not fill the screen.
Alert pendingAlert(List<Transaction> fresh, {required bool hideAmounts}) {
  if (fresh.length > 1) {
    return (
      title: '${fresh.length} movimientos nuevos por revisar',
      body: 'Haz clic para confirmarlos en Ordo.',
      movementId: null,
    );
  }
  final tx = fresh.single;
  final kind = switch (tx.direction) {
    TransactionDirection.expense => 'Gasto',
    TransactionDirection.income => 'Ingreso',
    TransactionDirection.transfer => 'Transferencia',
  };
  // A transfer cannot count without its destination.
  final needsAccount = tx.isTransfer && tx.toAccountId == null;
  final amount = hideAmounts ? '' : ' de ${tx.amount.format()}';
  final merchant = tx.merchant == null ? '' : ': ${tx.merchant}';
  return (
    title: '$kind$amount$merchant',
    body: needsAccount
        ? 'Haz clic para elegir la cuenta de destino.'
        : '¿Lo confirmas?',
    movementId: needsAccount ? null : tx.id,
  );
}
