import '../models/expense_transaction.dart';

class MpesaParser {
  static final _code = RegExp(r'\b([A-Z]{3}[A-Z0-9]{7})\b');
  static final _amount = RegExp(
    r'\b(?:KSHS?|KES)\s*([0-9][0-9,]*(?:\.\d{1,2})?)',
    caseSensitive: false,
  );
  static final _incoming = RegExp(
    r'\b(?:received|deposit(?:ed)?|reversal|reversed|refund(?:ed)?|credited|cashback)\b',
    caseSensitive: false,
  );
  static final _mShwari = RegExp(r'\bm[\s-]?shwari\b', caseSensitive: false);
  static final _mShwariMovement = RegExp(
    r'\b(?:from|withdraw(?:n|al)?|transferred|received|credit(?:ed)?|deposit(?:ed)?)\b',
    caseSensitive: false,
  );
  static final _increasedBalance = RegExp(
    r'\bbalance\b.{0,30}\b(?:increased|higher|increases)\b',
    caseSensitive: false,
  );

  bool isMpesaMessage(String address, String body) {
    final sender = address.toLowerCase();
    final content = body.toLowerCase();
    return sender.contains('mpesa') ||
        sender.contains('m-pesa') ||
        content.contains('mpesa') ||
        content.contains('m-pesa');
  }

  ExpenseTransaction? parse({
    required String address,
    required String body,
    required DateTime occurredAt,
  }) {
    if (_mShwari.hasMatch(body) &&
        (_mShwariMovement.hasMatch(body) || _increasedBalance.hasMatch(body))) {
      return null;
    }
    if (!isMpesaMessage(address, body) || _incoming.hasMatch(body)) return null;
    final code = _code.firstMatch(body)?.group(1);
    final amountText = _amount.firstMatch(body)?.group(1);
    if (code == null || amountText == null) return null;
    final amount = double.tryParse(amountText.replaceAll(',', ''));
    if (amount == null || amount <= 0) return null;
    final category = _category(body);
    if (category == null) return null;
    return ExpenseTransaction(
      code: code,
      amount: amount,
      category: category,
      merchant: _merchant(body, category),
      occurredAt: occurredAt,
      rawMessage: body,
    );
  }

  ExpenseCategory? _category(String body) {
    if (RegExp(
      r'airtime|bundle|data\s+purchase',
      caseSensitive: false,
    ).hasMatch(body)) {
      return ExpenseCategory.airtime;
    }
    if (RegExp(
      r'withdraw|cash\s*out|agent',
      caseSensitive: false,
    ).hasMatch(body)) {
      return ExpenseCategory.agentWithdrawal;
    }
    if (RegExp(r'buy\s+goods|till', caseSensitive: false).hasMatch(body)) {
      return ExpenseCategory.buyGoods;
    }
    if (RegExp(
      r'\b(?:sent to|paid to)\s+.+?\s+for account\b',
      caseSensitive: false,
    ).hasMatch(body)) {
      return ExpenseCategory.paybill;
    }
    if (RegExp(r'\bpaid to\b', caseSensitive: false).hasMatch(body)) {
      return ExpenseCategory.buyGoods;
    }
    if (RegExp(
      r'sent\s+to|send\s+money|you\s+sent|transferred\s+to',
      caseSensitive: false,
    ).hasMatch(body)) {
      return ExpenseCategory.sendMoney;
    }
    return null;
  }

  String _merchant(String body, ExpenseCategory category) {
    if (category == ExpenseCategory.airtime) {
      return RegExp(r'bundle|data', caseSensitive: false).hasMatch(body)
          ? 'Internet Bundle'
          : 'Safaricom Airtime';
    }
    final match = RegExp(
      r'(?:sent to|paid to|transferred to|agent(?:\s+number)?\s+)(.+?)(?=\s+(?:for account|account of|account number|on\s+\d|at\s+\d)|[!?\n]|$)',
      caseSensitive: false,
    ).firstMatch(body);
    final value = match?.group(1)?.trim();
    if (value == null || value.isEmpty) return category.label;
    return value
        .replaceFirst(RegExp(r'^\d{5,}\s*[-–:]\s*'), '')
        .replaceFirst(RegExp(r'\s+\d{9,}$'), '')
        .replaceFirst(RegExp(r'[.!?]+$'), '')
        .trim();
  }
}
