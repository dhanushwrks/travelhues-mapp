import 'package:flutter_test/flutter_test.dart';
import 'package:travelhues_mapp/core/format.dart';
import 'package:travelhues_mapp/features/trips/split_preview.dart';
import 'package:travelhues_mapp/features/trips/trip_models.dart';

int total(Map<String, int> parts) => parts.values.fold(0, (a, b) => a + b);

void main() {
  group('previewSplit', () {
    test('equal split keeps the total exact', () {
      final parts = previewSplit(
        totalPaise: 10000,
        mode: SplitMode.equal,
        weights: {'a': 1, 'b': 1, 'c': 1},
      );
      expect(parts.values.toList()..sort(), [3333, 3333, 3334]);
      expect(total(parts), 10000);
    });

    test('quantity weights the shares', () {
      final parts = previewSplit(
        totalPaise: 90000,
        mode: SplitMode.quantity,
        weights: {'a': 2, 'b': 1},
      );
      expect(parts, {'a': 60000, 'b': 30000});
    });

    test('percent keeps odd paise', () {
      final parts = previewSplit(
        totalPaise: 100001,
        mode: SplitMode.percent,
        weights: {'a': 33.33, 'b': 33.33, 'c': 33.34},
      );
      expect(total(parts), 100001);
    });

    test('amount mode echoes rupees as paise', () {
      final parts = previewSplit(
        totalPaise: 150050,
        mode: SplitMode.amount,
        weights: {'a': 1000.5, 'b': 500},
      );
      expect(parts, {'a': 100050, 'b': 50000});
    });

    test('a person with zero weight owes nothing', () {
      final parts = previewSplit(
        totalPaise: 1000,
        mode: SplitMode.quantity,
        weights: {'a': 0, 'b': 3},
      );
      expect(parts, {'a': 0, 'b': 1000});
    });
  });

  test('evenParts hands the extra to the first people and sums exactly', () {
    expect(evenParts(100, 3, decimals: 2), [33.34, 33.33, 33.33]);
    expect(evenParts(100, 3, decimals: 2).fold<double>(0, (a, b) => a + b), closeTo(100, 1e-9));
    expect(evenParts(10, 4, decimals: 0), [3, 3, 2, 2]);
  });

  test('formatInrExact keeps paise and signs', () {
    expect(formatInrExact(1250), '₹1,250');
    expect(formatInrExact(1250.5), '₹1,250.50');
    expect(formatInrExact(-300), '-₹300');
    expect(formatInrExact(-0.5), '-₹0.50');
    expect(formatInrExact(1234567.05), '₹12,34,567.05');
  });

  test('Ledger parses the API response', () {
    final ledger = Ledger.fromJson({
      'totalInr': 900,
      'expenses': [
        {
          'id': 'e1',
          'title': 'Dinner',
          'amountInr': 900,
          'paidBy': 'u1',
          'splitMode': 'quantity',
          'shares': [
            {'userId': 'u1', 'value': 1, 'amountInr': 300},
            {'userId': 'u2', 'value': 2, 'amountInr': 600},
          ],
          'category': 'food',
          'spentOn': '2026-12-20',
          'canEdit': true,
        },
      ],
      'balances': [
        {'userId': 'u1', 'paidInr': 900, 'owedInr': 300, 'netInr': 600},
        {'userId': 'u2', 'paidInr': 0, 'owedInr': 600, 'netInr': -600},
      ],
      'transfers': [
        {'fromUserId': 'u2', 'toUserId': 'u1', 'amountInr': 600},
      ],
      'settlements': [],
    });
    expect(ledger.expenses.single.splitMode, SplitMode.quantity);
    expect(ledger.expenses.single.shares.last.amountInr, 600);
    expect(ledger.balanceOf('u2')?.netInr, -600);
    expect(ledger.transfers.single.toUserId, 'u1');
  });
}
