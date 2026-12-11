import 'package:flutter_test/flutter_test.dart';
import 'package:expenditure_tracker/models/expense_transaction.dart';
import 'package:expenditure_tracker/services/mpesa_parser.dart';

void main() {
  final parser = MpesaParser();
  final date = DateTime(2026, 12, 6, 14, 22);

  test('parses outgoing send money and KSH amount', () {
    final item = parser.parse(
      address: 'MPESA',
      body: 'QAB12CD3EF Confirmed. Ksh1,250.00 sent to John Kamau 0712345678 on 6/12/26.',
      occurredAt: date,
    );
    expect(item?.code, 'QAB12CD3EF');
    expect(item?.amount, 1250);
    expect(item?.category, ExpenseCategory.sendMoney);
    expect(item?.merchant, 'John Kamau');
  });

  test('categorizes Paybill, till, airtime and agent withdrawals', () {
    final cases = <(String, ExpenseCategory)>[
      (
        'QAB12CD3EG Ksh2,200 paid to KPLC for account 98765.',
        ExpenseCategory.paybill,
      ),
      (
        'QAB12CD3EH Ksh1,450 paid to Naivas till 123456.',
        ExpenseCategory.buyGoods,
      ),
      ('QAB12CD3EJ Ksh100 bought as airtime.', ExpenseCategory.airtime),
      (
        'QAB12CD3EK Ksh500 withdrawn at agent 01234.',
        ExpenseCategory.agentWithdrawal,
      ),
    ];
    for (final (body, expected) in cases) {
      expect(
        parser.parse(address: 'M-PESA', body: body, occurredAt: date)?.category,
        expected,
      );
    }
  });

  test('parses standard Buy Goods messages without till wording', () {
    final item = parser.parse(
      address: 'MPESA',
      body: 'QAB12CD3EF Confirmed. KSHS1,250.00 paid to Naivas Supermarket 12. on 6/12/26 at 14:22. New M-PESA balance is Ksh5,000.00.',
      occurredAt: date,
    );
    expect(item?.amount, 1250);
    expect(item?.category, ExpenseCategory.buyGoods);
    expect(item?.merchant, 'Naivas Supermarket 12');
  });

  test('classifies actual Paybill payments by their for-account wording', () {
    final item = parser.parse(
      address: 'MPESA',
      body: 'QAB12CD3EF Confirmed. Ksh2,200 sent to KPLC for account 98765 on 6/12/26.',
      occurredAt: date,
    );
    expect(item?.category, ExpenseCategory.paybill);
    expect(item?.merchant, 'KPLC');
  });

  test('ignores M-Shwari withdrawals into M-Pesa', () {
    final item = parser.parse(
      address: 'MPESA',
      body: 'QAB12CD3EF Confirmed. Ksh1,250 withdrawn from M-Shwari. New M-PESA balance is Ksh5,000.00.',
      occurredAt: date,
    );
    expect(item, isNull);
  });

  test('rejects incoming transfers, deposits and reversals', () {
    final messages = [
      'QAB12CD3EF You have received Ksh1,250 from John Kamau.',
      'QAB12CD3EF Deposit of Ksh1,250 received at agent.',
      'QAB12CD3EF Ksh1,250 transaction reversal has been credited.',
    ];
    for (final body in messages) {
      expect(
        parser.parse(address: 'MPESA', body: body, occurredAt: date),
        isNull,
      );
    }
  });

  test('ignores unrelated and unclassifiable messages', () {
    expect(
      parser.parse(
        address: 'BANK',
        body: 'QAB12CD3EF Ksh1,250 sent to John.',
        occurredAt: date,
      ),
      isNull,
    );
    expect(
      parser.parse(
        address: 'MPESA',
        body: 'QAB12CD3EF Ksh1,250 new balance.',
        occurredAt: date,
      ),
      isNull,
    );
  });
}
