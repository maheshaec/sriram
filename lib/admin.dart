import 'ui.dart';
import 'market.dart';
import 'history.dart';
import 'people.dart';
import 'inventory.dart';
import 'reports.dart';

class AdminHome extends StatefulWidget {
  const AdminHome({super.key});
  @override
  State<AdminHome> createState() => _AdminHomeState();
}

class _AdminHomeState extends State<AdminHome> {
  int index = 0;
  final cart = <String, int>{};
  @override
  Widget build(BuildContext context) => Scaffold(
    body: switch (index) {
      0 => Dashboard(bill: () => setState(() => index = 1)),
      1 => Market(admin: true, cart: cart),
      2 => const Orders(),
      3 => const Stock(),
      _ => feed([
        for (final (icon, title, screen) in <(IconData, String, Widget)>[
          (
            Icons.people_outline,
            t('Customers & approvals', 'வாடிக்கையாளர்கள்'),
            const People(),
          ),
          (
            Icons.receipt_long,
            t('Bills & refunds', 'பில்கள் மற்றும் ரத்து'),
            page(t('Invoices', 'பில்கள்'), [const InvoiceList(admin: true)]),
          ),
          (
            Icons.payments_outlined,
            t('Expenses', 'செலவுகள்'),
            const Expenses(),
          ),
          (
            Icons.bar_chart,
            t('Reports & export', 'அறிக்கைகள்'),
            const Reports(),
          ),
          (
            Icons.tune,
            t('Shop & rewards', 'கடை அமைப்பு'),
            Scaffold(
              appBar: AppBar(title: Text(t('Shop settings', 'கடை அமைப்பு'))),
              body: docView(
                shop.ref('business_settings', 'shop'),
                (s) => SettingsForm({...defaults, ...s}),
              ),
            ),
          ),
          (
            Icons.history,
            t('Audit history', 'நடவடிக்கைகள்'),
            page(t('Audit history', 'நடவடிக்கைகள்'), [
              History(
                shop.recent('audit_logs'),
                (r) => ListTile(
                  title: Text(r.s('action')),
                  subtitle: Text(
                    '${localDate(r)} • ${r.s("target")} ${r.s("reason")}',
                  ),
                ),
              ),
            ]),
          ),
        ])
          Card(
            color: Colors.white,
            elevation: 0,
            child: ListTile(
              contentPadding: const EdgeInsets.all(12),
              leading: Icon(icon, color: green),
              title: Text(title),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => open(context, screen),
            ),
          ),
      ]),
    },
    bottomNavigationBar: NavigationBar(
      selectedIndex: index,
      onDestinationSelected: (i) => setState(() => index = i),
      destinations: [
        NavigationDestination(
          icon: const Icon(Icons.dashboard_outlined),
          label: t('Home', 'முகப்பு'),
        ),
        NavigationDestination(
          icon: const Icon(Icons.point_of_sale),
          label: t('Bill', 'பில்'),
        ),
        NavigationDestination(
          icon: const Icon(Icons.shopping_bag_outlined),
          label: t('Orders', 'ஆர்டர்'),
        ),
        NavigationDestination(
          icon: const Icon(Icons.inventory_2_outlined),
          label: t('Stock', 'சரக்கு'),
        ),
        NavigationDestination(
          icon: const Icon(Icons.menu),
          label: t('More', 'மேலும்'),
        ),
      ],
    ),
  );
}

class Dashboard extends StatefulWidget {
  final VoidCallback bill;
  const Dashboard({super.key, required this.bill});
  @override
  State<Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<Dashboard> {
  int range = 0;
  late Future<RowData> counts = loadCounts();
  Future<RowData> loadCounts() async {
    Future<int> count(Rows q) async => (await q.count().get()).count ?? 0;
    final orders = shop.list('orders');
    final results = await Future.wait([
      count(orders),
      count(orders.where('status', isEqualTo: 'pending')),
      count(orders.where('status', isEqualTo: 'completed')),
      count(shop.list('customers')),
    ]);
    final wallets = await shop.pages(
      shop.list('reward_wallets').where('balance', isGreaterThan: 0),
    );
    return {
      'orders': results[0],
      'pending': results[1],
      'completed': results[2],
      'people': results[3],
      'balance': wallets.fold<int>(0, (sum, w) => sum + available(w, today)),
    };
  }

  @override
  Widget build(BuildContext context) => RefreshIndicator(
    onRefresh: () async {
      setState(() => counts = loadCounts());
      await counts;
    },
    child: feed([
      docView(
        shop.ref('business_settings', 'shop'),
        (s) => s.isEmpty
            ? panel([
                heading(t('Set up your cart', 'கடையை அமைக்கவும்')),
                ActionButton(t('Save shop details', 'கடை விவரங்கள்'), () async {
                  await open(
                    context,
                    Scaffold(
                      appBar: AppBar(),
                      body: const SettingsForm(defaults),
                    ),
                  );
                }),
              ])
            : pair(
                s.s('shop'),
                s['open'] == true
                    ? t('Open', 'திறந்துள்ளது')
                    : t('Closed', 'மூடியுள்ளது'),
              ),
      ),
      choices(
        [0, 1, 2, 3],
        range,
        (v) => setState(() => range = v),
        label: rangeName,
      ),
      space(8),
      rowsView(periodQuery('daily_reports', range), (rows) {
        final total = sumRows(rows);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                color: ink,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${t("Net sales", "விற்பனை")} • ${rangeName(range)}',
                    style: const TextStyle(color: Colors.white70),
                  ),
                  Text(
                    money(total.n('sales')),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 35,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  space(),
                  Text(
                    '${t("Profit", "லாபம்")}  ${money(profit(total))}    •    ${total.n("bills")} ${t("bills", "பில்கள்")}',
                    style: const TextStyle(
                      color: Color(0xffcdf39c),
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  space(14),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.tonalIcon(
                      onPressed: widget.bill,
                      icon: const Icon(Icons.add),
                      label: Text(t('New bill', 'புதிய பில்')),
                    ),
                  ),
                ],
              ),
            ),
            space(),
            panel([
              pair(t('Expenses', 'செலவுகள்'), money(total.n('expenses'))),
              pair(
                t('Goods sold at cost', 'அடக்க விலை'),
                money(total.n('cost')),
              ),
              pair(t('Cash', 'ரொக்கம்'), money(total.n('cash'))),
              pair('UPI', money(total.n('upi'))),
              pair(
                t('Discounts', 'தள்ளுபடிகள்'),
                money(total.n('manual') + total.n('reward')),
              ),
            ]),
          ],
        );
      }),
      FutureBuilder(
        future: counts,
        builder: (c, s) {
          if (s.hasError) return empty(errorText(s.error!));
          if (!s.hasData) return loading();
          final data = s.data!;
          return panel([
            heading(t('Shop totals', 'கடை மொத்தம்')),
            pair(t('All orders', 'ஆர்டர்கள்'), '${data.n("orders")}'),
            pair(t('Pending', 'நிலுவை'), '${data.n("pending")}'),
            pair(t('Completed', 'முடிந்தது'), '${data.n("completed")}'),
            pair(t('Customers', 'வாடிக்கையாளர்கள்'), '${data.n("people")}'),
            pair(
              t('Outstanding points', 'மீதமுள்ள புள்ளிகள்'),
              decimal(data.n('balance')),
            ),
            note(
              t(
                'Pull down to refresh shop totals.',
                'புதுப்பிக்க கீழே இழுக்கவும்.',
              ),
            ),
          ]);
        },
      ),
      rowsView(
        shop.list('products'),
        (items) => panel([
          heading(t('Available stock', 'கையிருப்பு')),
          for (final p in items.where((p) => p['deleted'] != true))
            pair(
              '${p.n("stock") <= p.n("low") ? "⚠ " : ""}${nameOf(p)}',
              quantity(p.n('stock'), p.s('unit')),
            ),
        ]),
      ),
    ]),
  );
}

class SettingsForm extends StatefulWidget {
  final RowData data;
  const SettingsForm(this.data, {super.key});
  @override
  State<SettingsForm> createState() => _SettingsFormState();
}

class _SettingsFormState extends State<SettingsForm> {
  late bool enabled = widget.data['enabled'] == true,
      isOpen = widget.data['open'] == true;
  late final fields = {
    for (final key in [
      'shop',
      'phone',
      'upi',
      'offer',
      'percent',
      'expiryDays',
      'welcome',
    ])
      key: TextEditingController(
        text: key == 'welcome'
            ? decimal(widget.data.n(key))
            : widget.data[key].toString(),
      ),
  };
  @override
  void dispose() {
    for (final c in fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => feed([
    SwitchListTile(
      title: Text(t('Open for orders', 'கடை திறப்பு')),
      value: isOpen,
      onChanged: (v) => setState(() => isOpen = v),
    ),
    field(t('Shop name', 'கடை பெயர்'), fields['shop']!),
    field(
      t('WhatsApp number', 'வாட்ஸ்அப் எண்'),
      fields['phone']!,
      keyboard: TextInputType.phone,
    ),
    field(t('Merchant UPI ID', 'வணிகர் UPI முகவரி'), fields['upi']!),
    field(t('Today’s offer', 'இன்றைய சலுகை'), fields['offer']!),
    SwitchListTile(
      title: Text(t('Rewards enabled', 'புள்ளிகள் வழங்கு')),
      value: enabled,
      onChanged: (v) => setState(() => enabled = v),
    ),
    field(
      t('Welcome points', 'வரவேற்பு புள்ளிகள்'),
      fields['welcome']!,
      number: true,
    ),
    field(
      t('Discount % (0–25)', 'தள்ளுபடி % (0–25)'),
      fields['percent']!,
      number: true,
    ),
    field(
      t('Days to expiry (0 = never)', 'காலாவதி நாட்கள் (0 இல்லை)'),
      fields['expiryDays']!,
      number: true,
    ),
    note(
      t(
        'Expiry applies to new welcome wallets. Verify the payment address before opening.',
        'புதிய வரவேற்பு இருப்புகளுக்கு மட்டும். UPI முகவரியை சரிபார்க்கவும்.',
      ),
    ),
    ActionButton(t('Save', 'சேமி'), () async {
      String get(String k) => fields[k]!.text.trim();
      await shop.configure({
        'enabled': enabled,
        'open': isOpen,
        'shop': clean(get('shop')),
        'phone': get('phone').isEmpty ? '' : mobile(get('phone')),
        'upi': get('upi'),
        'offer': get('offer'),
        'welcome': paise(get('welcome')),
        'percent': whole(get('percent'), max: 25),
        'expiryDays': whole(get('expiryDays'), max: 3650),
      });
      if (context.mounted) Navigator.pop(context);
    }),
    if (fields['offer']!.text != '')
      ActionButton(
        t('Share offer', 'சலுகையை பகிர்'),
        () async => shareText(fields['offer']!.text),
        muted: true,
      ),
  ]);
}

class Expenses extends StatefulWidget {
  const Expenses({super.key});
  @override
  State<Expenses> createState() => _ExpensesState();
}

class _ExpensesState extends State<Expenses> {
  String category = 'Transport', keyId = shop.next();
  DateTime date = indiaNow();
  final amount = TextEditingController(), description = TextEditingController();
  @override
  void dispose() {
    amount.dispose();
    description.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => page(t('Expenses', 'செலவுகள்'), [
    choices(expenseTypes, category, (v) => setState(() => category = v)),
    if (category == 'Stock purchase' || category == 'Wastage')
      note(
        t(
          'Avoid entering a cost already recorded in Stock. Purchase receipts do not reduce profit again.',
          'கையிருப்பில் பதிவான செலவை மீண்டும் சேர்க்க வேண்டாம்.',
        ),
        warning: true,
      ),
    ListTile(
      title: Text(day(date)),
      leading: const Icon(Icons.calendar_month),
      onTap: () async {
        final d = await showDatePicker(
          context: context,
          initialDate: date,
          firstDate: DateTime(2020),
          lastDate: indiaNow(),
        );
        if (d != null) setState(() => date = d);
      },
    ),
    field(t('Amount ₹', 'தொகை ₹'), amount, number: true),
    field(t('Description', 'விவரம்'), description),
    ActionButton(t('Record expense', 'செலவை பதிவு செய்'), () async {
      await shop.expense(
        keyId,
        category,
        day(date),
        paise(amount.text),
        description.text,
      );
      keyId = shop.next();
      amount.clear();
      description.clear();
    }),
    heading(t('Expense history', 'செலவு விவரம்')),
    History(
      shop.recent('expenses'),
      (e) => ListTile(
        title: Text(e.s('category')),
        subtitle: Text('${e.s("day")} • ${e.s("description")}'),
        trailing: Text(money(e.n('amount'))),
      ),
    ),
  ]);
}
