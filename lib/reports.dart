import 'dart:convert';
import 'dart:typed_data';

import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import 'ui.dart';

String rangeName(int i) => [
  t('Today', 'இன்று'),
  t('Week', 'வாரம்'),
  t('Month', 'மாதம்'),
  t('Year', 'ஆண்டு'),
][i];
Rows periodQuery(String col, int range) => shop
    .list(col)
    .where('day', isGreaterThanOrEqualTo: startDay(range, indiaNow()))
    .where('day', isLessThanOrEqualTo: today)
    .orderBy('day', descending: true);

class Report {
  final String dates;
  final List<List<String>> rows = [];
  Report(this.dates);
  void add(String group, String item, String units, String value) =>
      rows.add([group, item, units, value]);
  static Future<Report> build(int range) async {
    final report = Report('${startDay(range, indiaNow())} to $today');
    final days = await shop.pages(periodQuery('daily_reports', range));
    final total = sumRows(days);
    for (final entry in {
      'Net revenue': 'sales',
      'Cash': 'cash',
      'UPI': 'upi',
      'Cost of sales': 'cost',
      'Expenses': 'expenses',
      'Waste': 'waste',
      'Reward discount': 'reward',
      'Extra discount': 'manual',
      'Welcome credit': 'issued',
      'Stock acquired': 'purchases',
      'Purchase receipts': 'purchaseReceipts',
    }.entries) {
      report.add('Summary', entry.key, '', decimal(total.n(entry.value)));
    }
    report.add(
      'Summary',
      'Net profit',
      '${total.n("bills")} bills',
      decimal(profit(total)),
    );
    for (final d in days) {
      report.add(
        'Daily sales',
        d.id,
        '${d.n("bills")} bills',
        decimal(d.n('sales')),
      );
      report.add('Daily profit', d.id, '', decimal(profit(d)));
    }
    final clients = <String, RowData>{}, lines = <String, RowData>{};
    for (final b in await shop.pages(periodQuery('invoices', range))) {
      if (b.s('status') != 'paid') {
        report.add('Reversed', b.id, b.s('status'), decimal(b.n('paid')));
        continue;
      }
      final phone = b.s('customer');
      final person = clients.putIfAbsent(phone, () => {});
      person['paid'] = person.n('paid') + b.n('paid');
      person['count'] = person.n('count') + 1;
      for (final i in b.items) {
        final line = lines.putIfAbsent(
          i.id,
          () => {'name': i.s('name'), 'unit': i.s('unit')},
        );
        line['qty'] = line.n('qty') + i.n('qty');
        line['gross'] = line.n('gross') + i.n('total');
      }
    }
    final ranked = lines.values.toList()
      ..sort((a, b) => b.n('gross').compareTo(a.n('gross')));
    for (final i in ranked) {
      report.add(
        'Top gross',
        i.s('name'),
        quantity(i.n('qty'), i.s('unit')),
        decimal(i.n('gross')),
      );
    }
    for (final e in clients.entries) {
      report.add(
        e.key != '' && e.value.n('count') > 1 ? 'Repeat' : 'Customer',
        e.key == '' ? 'Guest' : e.key,
        '${e.value.n("count")} bills',
        decimal(e.value.n('paid')),
      );
    }
    for (final e in await shop.pages(periodQuery('expenses', range))) {
      report.add(
        e.s('category'),
        e.s('description'),
        e.s('day'),
        decimal(e.n('amount')),
      );
    }
    for (final r in await shop.pages(
      periodQuery('reward_transactions', range),
    )) {
      report.add(
        'Points',
        r.s('customer'),
        r.s('reason'),
        decimal(r.n('delta')),
      );
    }
    for (final type in ['Expired', 'Damaged', 'Waste']) {
      for (final r in await shop.pages(
        periodQuery('stock_transactions', range).where('type', isEqualTo: type),
      )) {
        report.add(
          type,
          r.s('name'),
          quantity(-r.n('delta'), r.s('unit')),
          decimal(r.n('value')),
        );
      }
    }
    final costs = {
      for (final i in await shop.pages(shop.list('inventory')))
        i.id: i.n('cost'),
    };
    int stock = 0;
    for (final p in await shop.pages(shop.list('products'))) {
      if (p['deleted'] == true) continue;
      final value = p.n('stock') == 0
          ? 0
          : linePrice(costs[p.id]!, p.n('stock'), p.s('unit'));
      stock += value;
      report.add(
        'Stock now',
        p.s('name'),
        quantity(p.n('stock'), p.s('unit')),
        decimal(value),
      );
    }
    report.add('Stock now', 'Total cost', '', decimal(stock));
    return report;
  }

  Future<void> share(bool pdf) async {
    final data = [
      ['Group', 'Item', 'Detail', 'INR / points'],
      ...rows,
    ];
    Uint8List bytes;
    if (pdf) {
      final document = pw.Document();
      document.addPage(
        pw.MultiPage(
          maxPages: 500,
          build: (_) => [
            pw.Header(text: 'Green Star   $dates'),
            pw.TableHelper.fromTextArray(
              data: [
                for (final row in data)
                  [
                    for (final cell in row)
                      cell.replaceAll(RegExp(r'[^\x20-\x7E]'), '?'),
                  ],
              ],
              cellStyle: const pw.TextStyle(fontSize: 9),
            ),
          ],
        ),
      );
      bytes = await document.save();
    } else {
      String escape(String s) {
        if (RegExp(r'^\s*[=+@\-\t\r]').hasMatch(s) &&
            !RegExp(r'^-?\d+(\.\d+)?$').hasMatch(s))
          s = "'$s";
        return '"${s.replaceAll('"', '""')}"';
      }

      bytes = Uint8List.fromList(
        utf8.encode(
          '\uFEFF${data.map((r) => r.map(escape).join(",")).join("\r\n")}',
        ),
      );
    }
    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile.fromData(bytes, mimeType: pdf ? 'application/pdf' : 'text/csv'),
        ],
        fileNameOverrides: ['Green-Star-$dates.${pdf ? "pdf" : "csv"}'],
      ),
    );
  }
}

class Reports extends StatefulWidget {
  const Reports({super.key});
  @override
  State<Reports> createState() => _ReportsState();
}

class _ReportsState extends State<Reports> {
  int range = 0;
  Report? data;
  @override
  Widget build(BuildContext context) => page(t('Reports', 'அறிக்கைகள்'), [
    choices(
      [0, 1, 2, 3],
      range,
      (v) => setState(() {
        data = null;
        range = v;
      }),
      label: rangeName,
    ),
    note(
      t(
        'Current period to today. Detailed reports read each matching record. Stock is current.',
        'இன்றுவரை அறிக்கை. தற்போதைய சரக்கு இருப்பு.',
      ),
    ),
    ActionButton(t('Generate report', 'அறிக்கை உருவாக்கு'), () async {
      final selected = range, r = await Report.build(selected);
      if (mounted && selected == range) setState(() => data = r);
    }),
    if (data != null) ...[
      heading(data!.dates),
      Row(
        children: [
          Expanded(
            child: ActionButton(
              'CSV',
              () async => data!.share(false),
              icon: Icons.share,
              muted: true,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: ActionButton(
              'PDF',
              () async => data!.share(true),
              icon: Icons.share,
              muted: true,
            ),
          ),
        ],
      ),
      note(
        t(
          'Use CSV for Tamil descriptions. PDF uses English text. Values in INR or points.',
          'தமிழ் விவரங்களுக்கு CSV பயன்படுத்தவும். PDF ஆங்கிலத்தில்.',
        ),
      ),
      for (final row in data!.rows)
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(row[1]),
          subtitle: Text('${row[0]} • ${row[2]}'),
          trailing: Text(row.last),
        ),
    ],
  ]);
}
