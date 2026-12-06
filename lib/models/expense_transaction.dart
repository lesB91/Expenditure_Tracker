enum ExpenseCategory {
  sendMoney('Send Money'),
  paybill('Paybill'),
  buyGoods('Buy Goods (Till)'),
  airtime('Airtime/Bundles'),
  agentWithdrawal('Agent Withdrawal');

  const ExpenseCategory(this.label);
  final String label;

  static ExpenseCategory? fromStorage(String value) {
    for (final category in values) {
      if (category.name == value) return category;
    }
    return null;
  }
}

class ExpenseTransaction {
  const ExpenseTransaction({
    required this.code,
    required this.amount,
    required this.category,
    required this.merchant,
    required this.occurredAt,
    required this.rawMessage,
    this.source = 'sms',
  });

  final String code;
  final double amount;
  final ExpenseCategory category;
  final String merchant;
  final DateTime occurredAt;
  final String rawMessage;
  final String source;

  Map<String, Object?> toMap() => {
    'code': code,
    'amount': amount,
    'category': category.name,
    'merchant': merchant,
    'occurred_at': occurredAt.millisecondsSinceEpoch,
    'raw_message': rawMessage,
    'source': source,
  };

  factory ExpenseTransaction.fromMap(Map<String, Object?> row) =>
      ExpenseTransaction(
        code: row['code']! as String,
        amount: (row['amount']! as num).toDouble(),
        category: ExpenseCategory.fromStorage(row['category']! as String)!,
        merchant: row['merchant']! as String,
        occurredAt: DateTime.fromMillisecondsSinceEpoch(
          row['occurred_at']! as int,
        ),
        rawMessage: row['raw_message']! as String,
        source: row['source']! as String,
      );
}
