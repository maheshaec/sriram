typedef RowData = Map<String, dynamic>;

const defaults = <String, dynamic>{
  'shop': 'Green Star Vegetables',
  'open': false,
  'phone': '',
  'upi': '',
  'offer': '',
  'enabled': true,
  'welcome': 100000,
  'percent': 25,
  'expiryDays': 0,
};
const pictures = [
  'tomato',
  'onion',
  'potato',
  'carrot',
  'brinjal',
  'chilli',
  'cabbage',
  'lemon',
  'basket',
];
const expenseTypes = [
  'Stock purchase',
  'Transport',
  'Packaging',
  'Labour',
  'Wastage',
  'Other',
];

class ShopError implements Exception {
  final String message;
  const ShopError(this.message);
  @override
  String toString() => message;
}

void check(bool ok, String message) {
  if (!ok) throw ShopError(message);
}

extension Fields on RowData {
  int n(String key) => this[key] as int? ?? 0;
  String s(String key) => this[key] as String? ?? '';
  String get id => s('id');
  bool get active => this['active'] == true;
  List<RowData> get items => (this['items'] as List? ?? [])
      .map((v) => Map<String, dynamic>.from(v as Map))
      .toList();
}

int whole(String raw, {int max = 10000000, int min = 0}) {
  final value = int.tryParse(raw.trim(), radix: 10);
  check(
    value != null && value >= min && value <= max,
    'Enter a whole number from $min to $max.',
  );
  return value!;
}

int paise(String raw) {
  check(
    RegExp(r'^\d{1,7}(\.\d{1,2})?$').hasMatch(raw.trim()),
    'Enter rupees with up to two decimal places.',
  );
  final split = raw.trim().split('.');
  return int.parse(split.first) * 100 +
      (split.length == 1 ? 0 : int.parse(split.last.padRight(2, '0')));
}

String decimal(int value) {
  final part = value.abs() % 100;
  return '${value < 0 ? '-' : ''}${value.abs() ~/ 100}${part == 0 ? '' : '.${part.toString().padLeft(2, '0')}'}';
}

String money(int value) => '₹${decimal(value)}';
String mobile(String raw) {
  final number = raw
      .replaceAll(RegExp(r'[\s()-]'), '')
      .replaceFirst(RegExp(r'^(?:\+?91|0)(?=\d{10}$)'), '');
  check(
    RegExp(r'^[6-9]\d{9}$').hasMatch(number),
    'Enter a valid 10-digit Indian mobile number.',
  );
  return number;
}

String clean(String value, {int limit = 80}) {
  final result = value.trim();
  check(
    result.isNotEmpty && result.length <= limit,
    'Enter 1 to $limit characters.',
  );
  return result;
}

DateTime indiaNow() =>
    DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30));
String day(DateTime d) => d.toIso8601String().split('T').first;
String startDay(int range, DateTime date) => day(switch (range) {
  1 => date.subtract(Duration(days: date.weekday - 1)),
  2 => DateTime.utc(date.year, date.month),
  3 => DateTime.utc(date.year),
  _ => date,
});
int divisor(String unit) => switch (unit) {
  'kg' => 1000,
  '100g' => 100,
  'pc' => 1,
  _ => throw const ShopError('Unsupported unit.'),
};
String quantity(int count, String unit) => unit == 'pc'
    ? '$count pc'
    : count % 1000 == 0
    ? '${count ~/ 1000} kg'
    : '$count g';
int linePrice(int price, int count, String unit) {
  final base = divisor(unit);
  check(
    price >= 0 && price < 1000000000 && count > 0 && count <= 10000000,
    'Invalid price or quantity.',
  );
  return (price * count + base ~/ 2) ~/ base;
}

int weightedCost(int oldQty, int oldCost, int added, int price) =>
    (oldQty * oldCost + added * price + (oldQty + added) ~/ 2) ~/
    (oldQty + added);

Map<String, int> cartFrom(RowData order) {
  final result = <String, int>{};
  for (final line in order.items) {
    check(
      RegExp(r'^[a-zA-Z0-9_-]{1,64}$').hasMatch(line.id) &&
          !result.containsKey(line.id),
      'Invalid or duplicate product.',
    );
    result[line.id] = line.n('qty');
  }
  return result;
}

bool expired(RowData wallet, String today) =>
    wallet.s('expires').isNotEmpty && wallet.s('expires').compareTo(today) < 0;
int available(RowData wallet, String today) =>
    expired(wallet, today) ? 0 : wallet.n('balance');

class Quote {
  final List<RowData> items;
  final int gross, cost, reward, manual, welcome, before;
  int get paid => gross - reward - manual;
  int get after => before - reward + welcome;
  int get profit => paid - cost;
  const Quote(
    this.items,
    this.gross,
    this.cost,
    this.reward,
    this.manual,
    this.welcome,
    this.before,
  );
  RowData get receipt => {
    'items': items,
    'gross': gross,
    'reward': reward,
    'manual': manual,
    'paid': paid,
    'welcome': welcome,
    'balance': after,
  };
}

Quote quote({
  required Map<String, int> cart,
  required Map<String, RowData> products,
  required RowData settings,
  required String today,
  RowData? wallet,
  Map<String, int>? costs,
  int manual = 0,
}) {
  check(
    cart.isNotEmpty && cart.length <= 12,
    'Select 1 to 12 different products.',
  );
  int gross = 0, cost = 0;
  final lines = <RowData>[];
  for (final entry in cart.entries) {
    final id = entry.key, q = entry.value, p = products[id];
    check(p != null && p.active, 'Product unavailable. Refresh your basket.');
    final unit = p!.s('unit'), price = p.n('price');
    check(
      q > 0 && q <= p.n('stock'),
      'Check available stock for ${p.s("name")}.',
    );
    final total = linePrice(price, q, unit);
    check(total > 0, 'Increase quantity for ${p.s("name")}.');
    gross += total;
    if (costs != null) {
      check(costs.containsKey(id), 'Missing purchase cost.');
      cost += linePrice(costs[id]!, q, unit);
    }
    lines.add({
      'id': id,
      'qty': q,
      'name': p.s('name'),
      'ta': p.s('ta'),
      'unit': unit,
      'price': price,
      'total': total,
    });
  }
  final enabled = wallet != null && settings['enabled'] == true;
  final balance = wallet == null ? 0 : available(wallet, today);
  final percent = settings.n('percent');
  check(
    percent >= 0 && percent <= 25 && balance >= 0 && gross <= 999999999,
    'Invalid bill or reward configuration.',
  );
  final first = wallet != null && wallet.n('purchases') == 0;
  final cap = enabled && !first ? gross * percent ~/ 100 : 0;
  final discount = cap < balance ? cap : balance;
  check(
    manual >= 0 && manual < gross - discount,
    'Discount must leave a positive payment.',
  );
  final welcome = enabled && first && wallet['claimed'] != true
      ? settings.n('welcome')
      : 0;
  return Quote(lines, gross, cost, discount, manual, welcome, balance);
}

RowData settleWallet(
  RowData current,
  Quote bill,
  RowData settings,
  String today,
) {
  final days = settings.n('expiryDays');
  return {
    ...current,
    'balance': bill.after,
    'earned': current.n('earned') + bill.welcome,
    'redeemed': current.n('redeemed') + bill.reward,
    'purchases': current.n('purchases') + 1,
    'claimed': current['claimed'] == true || bill.welcome > 0,
    if (bill.welcome > 0)
      'expires': days == 0
          ? ''
          : day(DateTime.parse(today).add(Duration(days: days))),
  };
}

RowData refundWallet(RowData current, RowData invoice, String today) {
  final credit = invoice.n('welcome'), debit = invoice.n('reward');
  final expiredNow = expired(current, today);
  final remaining = current.n('balance') + debit - credit;
  check(
    remaining >= 0 || (expiredNow && current.n('redeemed') == 0),
    'Reverse later redemptions first. Insufficient wallet balance.',
  );
  check(
    current.n('purchases') > 0 &&
        current.n('redeemed') >= debit &&
        current.n('earned') >= credit,
    'Wallet totals conflict. Review the ledger.',
  );
  return {
    ...current,
    'balance': expiredNow ? 0 : remaining,
    'earned': current.n('earned') - credit,
    'redeemed': current.n('redeemed') - debit,
    'purchases': current.n('purchases') - 1,
    if (credit > 0) 'claimed': false,
    if (credit > 0) 'expires': '',
  };
}

RowData saleTotals(Quote q, String method) => {
  'sales': q.paid,
  'cost': q.cost,
  'bills': 1,
  'reward': q.reward,
  'manual': q.manual,
  'issued': q.welcome,
  method: q.paid,
};
int profit(RowData totals) =>
    totals.n('sales') - totals.n('cost') - totals.n('expenses');
RowData sumRows(Iterable<RowData> rows) {
  final result = <String, dynamic>{};
  for (final row in rows) {
    for (final e in row.entries) {
      if (e.value is int) result[e.key] = result.n(e.key) + (e.value as int);
    }
  }
  return result;
}

String invoiceText(RowData row, String shop) => [
  '*$shop* • ${row.id}',
  '${row.s("day")} • ${row.s("status")} • ${row.s("method")}',
  for (final i in row.items)
    '${i.s("name")}  ${quantity(i.n("qty"), i.s("unit"))}  ${money(i.n("total"))}',
  'Bill amount ${money(row.n("gross"))}',
  'Reward discount ${money(row.n("reward"))}',
  'Extra discount ${money(row.n("manual"))}',
  'Amount paid ${money(row.n("paid"))}',
  if (row.s('status') != 'paid') 'Reversed ${money(row.n("paid"))}',
  if (row.s('customer').isNotEmpty)
    'Points after purchase ${decimal(row.n("balance"))}',
  'Thank you! நன்றி!',
].join('\n');
