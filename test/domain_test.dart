import 'package:flutter_test/flutter_test.dart';
import 'package:greenstar/domain.dart';

const date = '2026-12-29';
const p = {
  'name': 'Tomato',
  'ta': 'தக்காளி',
  'unit': 'kg',
  'price': 20000,
  'stock': 10000,
  'active': true,
};
Quote purchase(
  int grams, {
  RowData? w,
  RowData config = defaults,
  int manual = 0,
}) => quote(
  cart: {'t': grams},
  products: {'t': p},
  settings: config,
  today: date,
  wallet: w,
  costs: {'t': 16000},
  manual: manual,
);
void main() {
  test('integer rupees, paise, fixed weight and units', () {
    expect(paise('12.4'), 1240);
    expect(decimal(-19), '-0.19');
    expect(paise('0.05'), 5);
    for (final s in ['1.234', '-23', '1e4', 'NaN', '']) {
      expect(() => paise(s), throwsA(isA<ShopError>()));
    }
    expect(linePrice(1505, 100, 'kg'), 151);
    expect(linePrice(302, 250, '100g'), 755);
    expect(linePrice(345, 3, 'pc'), 1035);
    expect(weightedCost(1000, 2200, 2000, 2500), 2400);
    expect(mobile('+91 98765 43210'), '9876543210');
  });
  test('welcome once, example redemptions, loss and rollback', () {
    final first = purchase(1000, w: {});
    expect(first.welcome, 100000);
    expect(first.reward, 0);
    final w = settleWallet({}, first, defaults, date);
    final second = purchase(1000, w: w);
    expect(second.welcome, 0);
    expect(second.reward, 5000);
    expect(second.paid, 15000);
    expect(second.after, 95000);
    expect(second.profit, -1000);
    final w2 = settleWallet(w, second, defaults, date);
    final third = purchase(2000, w: w2);
    expect(third.reward, 10000);
    expect(third.paid, 30000);
    expect(third.after, 85000);
    expect(
      () => refundWallet(w2, first.receipt, date),
      throwsA(isA<ShopError>()),
    );
    final restored = refundWallet(w2, second.receipt, date);
    expect(restored['balance'], 100000);
    expect(restored['redeemed'], 0);
    final undone = refundWallet(restored, first.receipt, date);
    expect(undone['balance'], 0);
    expect(undone['purchases'], 0);
    expect(undone['claimed'], false);
    expect(purchase(1000, w: undone).welcome, 100000);
  });
  test('wallet cap, expiry, disabled program and guests', () {
    final w = {'purchases': 1, 'balance': 109};
    expect(purchase(1000, w: w).reward, 109);
    expect(purchase(1000).welcome, 0);
    expect(purchase(1000, w: {...w, 'expires': '2026-12-28'}).reward, 0);
    expect(
      purchase(1000, w: w, config: {...defaults, 'enabled': false}).reward,
      0,
    );
    expect(
      purchase(1000, w: {}, config: {...defaults, 'enabled': false}).welcome,
      0,
    );
    expect(
      purchase(
        1000,
        w: {...w, 'balance': 99999},
        config: {...defaults, 'percent': 10},
      ).reward,
      2000,
    );
    expect(
      settleWallet({}, purchase(500, w: {}), {
        ...defaults,
        'expiryDays': 5,
      }, date)['expires'],
      '2027-01-03',
    );
  });
  test('reject overselling, duplicate lines and invalid discounts', () {
    for (final q in [0, -1, 10001]) {
      expect(() => purchase(q), throwsA(isA<ShopError>()));
    }
    expect(() => purchase(500, manual: 10000), throwsA(isA<ShopError>()));
    expect(
      () => cartFrom({
        'items': [
          {'id': 'a', 'qty': 1},
          {'id': 'a', 'qty': 2},
        ],
      }),
      throwsA(isA<ShopError>()),
    );
  });
  test('profit uses collected amount and excludes acquisitions', () {
    final bill = purchase(1000, manual: 200);
    final totals = sumRows([
      saleTotals(bill, 'cash'),
      {'expenses': 250, 'purchases': 90000},
    ]);
    expect(profit(totals), 3550);
    expect(startDay(1, DateTime.utc(2026, 12, 29)), '2026-12-28');
  });
}
