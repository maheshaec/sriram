import 'ui.dart';
import 'history.dart';
import 'people.dart';

class Market extends StatefulWidget {
  final bool admin, browseOnly;
  final String phone;
  final RowData? wallet, order;
  final Map<String, int>? cart;
  const Market({
    super.key,
    this.phone = '',
    this.admin = false,
    this.browseOnly = false,
    this.wallet,
    this.cart,
    this.order,
  });
  @override
  State<Market> createState() => _MarketState();
}

class _MarketState extends State<Market> {
  late final cart =
      widget.cart ??
      (widget.order == null ? <String, int>{} : cartFrom(widget.order!));
  late String phone = widget.phone,
      method = widget.order?.s('method') ?? 'cash';
  String filter = '', category = '', source = 'POS';
  late String keyId = widget.order?.id ?? shop.next();
  final scroll = ScrollController();
  final manual = TextEditingController(text: '0');
  late final catalog = shop
      .list('products')
      .where('active', isEqualTo: true)
      .orderBy('name');
  bool get locked => widget.order != null;
  String get pending => 'pending-${shop.uid}';
  @override
  void dispose() {
    scroll.dispose();
    manual.dispose();
    super.dispose();
  }

  void setQty(RowData p, int qty) {
    if (locked) return;
    if (qty > p.n('stock')) {
      notice(t('Insufficient stock', 'கையிருப்பு போதவில்லை'));
      return;
    }
    if (qty > 0 && !cart.containsKey(p.id) && cart.length == 12) {
      notice(t('Maximum 12 items per bill', 'ஒரு பில்லில் 12 வகைகள் மட்டும்'));
      return;
    }
    setState(() {
      if (qty <= 0) {
        cart.remove(p.id);
      } else {
        cart[p.id] = qty;
      }
    });
  }

  Future<void> pick(RowData p) async {
    final piece = p.s('unit') == 'pc';
    final count = TextEditingController(
      text: '${cart[p.id] ?? (piece ? 1 : 500)}',
    );
    final result = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          MediaQuery.viewInsetsOf(ctx).bottom + 32,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                art(p.s('image')),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      heading(nameOf(p)),
                      Text(
                        '${money(p.n("price"))}/${p.s("unit")} • ${quantity(p.n("stock"), p.s("unit"))}',
                      ),
                    ],
                  ),
                ),
              ],
            ),
            Wrap(
              spacing: 6,
              children: [
                for (final q
                    in piece ? [1, 2, 4, 6, 12] : [100, 250, 500, 1000])
                  ActionChip(
                    label: Text(quantity(q, p.s('unit'))),
                    onPressed: () => count.text = '$q',
                  ),
              ],
            ),
            field(
              piece
                  ? t('Pieces', 'எண்ணிக்கை')
                  : t('Weight in grams', 'எடை கிராமில்'),
              count,
              number: true,
            ),
            ValueListenableBuilder(
              valueListenable: count,
              builder: (_, v, child) {
                final qty = int.tryParse(v.text) ?? 0,
                    ok = qty > 0 && qty <= p.n('stock');
                return ActionButton(
                  ok
                      ? '${t("Add", "சேர்")} • ${money(linePrice(p.n("price"), qty, p.s("unit")))}'
                      : t('Check amount', 'அளவைச் சரிபார்'),
                  ok ? () async => Navigator.pop(ctx, qty) : null,
                );
              },
            ),
            ActionButton(
              t('Share product', 'விவரம் பகிர்'),
              () async => shareText(priceLine(p)),
              muted: true,
              icon: Icons.share_outlined,
            ),
          ],
        ),
      ),
    );
    if (result != null && mounted) setQty(p, result);
  }

  Future<void> checkout(RowData settings, Quote estimate) async {
    final frozen = Map<String, int>.from(cart);
    final buyer = phone, mode = method, orderKey = keyId;
    if (!widget.admin || source != 'POS') {
      if (!await confirm(
        context,
        t('Place order?', 'ஆர்டர் செய்யவா?'),
        t(
          'Estimated ${money(estimate.paid)}. Pay only after the shop confirms your final bill.',
          'மதிப்பீடு ${money(estimate.paid)}. கடை உறுதிசெய்த பின் செலுத்தவும்.',
        ),
      ))
        return;
      await shop.place(
        orderKey,
        frozen,
        buyer,
        widget.admin ? source : 'app',
        mode,
      );
      if (!mounted) return;
      setState(() {
        keyId = shop.next();
        cart.clear();
      });
      notice('${t("Order saved", "ஆர்டர் பதிவு")} • $orderKey');
      return;
    }
    final previous = prefs.getString(pending);
    if (previous != null) {
      final existing = await shop.reconcile(
        previous.substring(1),
        previous.startsWith('o'),
      );
      await prefs.remove(pending);
      if (!mounted) return;
      if (existing != null) {
        setState(() {
          cart.clear();
          keyId = shop.next();
        });
        await open(context, Receipt(existing, admin: true));
        if (locked && mounted) Navigator.pop(context);
        return;
      }
      if (!locked) setState(() => keyId = shop.next());
      notice(
        t(
          'Previous attempt had no payment record. Verify the collection before trying again.',
          'முந்தைய பில் பதிவாகவில்லை. பணத்தைச் சரிபார்க்கவும்.',
        ),
      );
      return;
    }
    final q = await shop.preview(frozen, buyer, paise(manual.text));
    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t('Confirm collection', 'வசூலை உறுதி செய்')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(buyer == '' ? t('Guest', 'விருந்தினர்') : buyer),
              ...billLines(q),
              if (q.profit < 0)
                note(
                  '${t("Loss after discounts", "தள்ளுபடியால் நஷ்டம்")} ${money(-q.profit)}',
                  warning: true,
                ),
              if (mode == 'upi') upi(settings, q.paid),
              note(
                mode == 'upi'
                    ? t(
                        'Check your bank for the credit. A QR scan alone is insufficient.',
                        'வங்கிக் கணக்கில் வரவைச் சரிபார்க்கவும்.',
                      )
                    : t(
                        'Count the cash received.',
                        'பெற்ற பணத்தைச் சரிபார்க்கவும்.',
                      ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(t('Back', 'பின்')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('${mode.toUpperCase()} • ${t("Received", "பெற்றேன்")}'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    check(
      await prefs.setString(pending, '${locked ? "o" : "p"}$orderKey'),
      'Could not save the checkout reference.',
    );
    final invoice = await shop.checkout(
      key: orderKey,
      phone: buyer,
      cart: frozen,
      method: mode,
      approved: q,
      confirmed: true,
      ordered: locked,
    );
    await prefs.remove(pending);
    if (!mounted) return;
    setState(() {
      cart.clear();
      keyId = shop.next();
      phone = '';
      manual.text = '0';
    });
    await open(context, Receipt(invoice, admin: true));
    if (locked && mounted) Navigator.pop(context);
  }

  List<Widget> basket(
    Map<String, RowData> products,
    RowData settings,
    RowData? wallet,
  ) {
    Quote? q;
    String warning = '';
    try {
      q = quote(
        cart: cart,
        products: products,
        settings: settings,
        today: today,
        wallet: wallet,
        manual: widget.admin && source == 'POS' ? paise(manual.text) : 0,
      );
    } catch (e) {
      warning = errorText(e);
    }
    final bill = q, canOrder = widget.admin || settings['open'] == true;
    final merchant = settings.s('phone');
    final orderText = [
      '${settings.s("shop")} • $today',
      for (final e in cart.entries)
        '${products[e.key]?.s("name") ?? e.key} • ${quantity(e.value, products[e.key]?.s("unit") ?? "kg")}',
      if (q != null) 'Estimate ${money(q.paid)}',
    ].join('\n');
    return [
      heading(t('Basket', 'கூடை')),
      panel([
        for (final e in cart.entries) cartLine(e, products[e.key]),
        if (widget.admin && !locked) ...[
          choices(
            ['POS', 'WhatsApp', 'Phone'],
            source,
            (v) => setState(() => source = v),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.person_outline),
            title: Text(phone.isEmpty ? t('Guest sale', 'விருந்தினர்') : phone),
            subtitle: Text(
              t('Choose or register a customer', 'வாடிக்கையாளரைத் தேர்வு செய்'),
            ),
            trailing: phone.isEmpty
                ? null
                : IconButton(
                    onPressed: () => setState(() => phone = ''),
                    icon: const Icon(Icons.close),
                  ),
            onTap: () async {
              final p = await open<String>(context, const People(select: true));
              if (mounted && p != null) setState(() => phone = p);
            },
          ),
        ],
        if (widget.admin && source == 'POS')
          field(
            t('Extra discount ₹', 'கூடுதல் தள்ளுபடி ₹'),
            manual,
            number: true,
            change: (_) => setState(() {}),
          ),
        if (warning != '') note(warning, warning: true),
        if (q != null) ...billLines(q),
        choices(
          ['cash', if (settings.s('upi') != '') 'upi'],
          method,
          (v) => setState(() => method = v),
          label: (m) => m == 'cash' ? t('Cash', 'ரொக்கம்') : 'UPI',
        ),
        if (!widget.admin && q != null && method == 'upi')
          upi(settings, q.paid),
        if (!widget.admin)
          note(
            t(
              'Estimate only. Collect your order and pay at the cart.',
              'மதிப்பீடு மட்டும். கடையில் பெற்றுப் பணம் செலுத்தவும்.',
            ),
          ),
        ActionButton(
          !canOrder
              ? t('Shop closed', 'கடை மூடப்பட்டது')
              : widget.admin && source == 'POS'
              ? t('Review & collect', 'பில் மற்றும் வசூல்')
              : t('Confirm order', 'ஆர்டர் உறுதி'),
          bill == null ||
                  !canOrder ||
                  (method == 'upi' && settings.s('upi') == '')
              ? null
              : () async => checkout(settings, bill),
          icon: Icons.check,
        ),
        if (!widget.admin && merchant != '')
          ActionButton(
            'WhatsApp',
            () async => whatsapp(merchant, orderText),
            muted: true,
            icon: Icons.chat_outlined,
          ),
      ]),
    ];
  }

  Widget cartLine(MapEntry<String, int> entry, RowData? p) {
    final count = entry.value, step = p?.s('unit') == 'pc' ? 1 : 100;
    return Column(
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(p == null ? entry.key : nameOf(p)),
          subtitle: Text(
            p == null
                ? t('Unavailable', 'கிடைக்கவில்லை')
                : quantity(count, p.s('unit')),
          ),
          trailing: p == null
              ? null
              : Text(money(linePrice(p.n('price'), count, p.s('unit')))),
          onTap: p == null || locked ? null : () => pick(p),
        ),
        if (!locked)
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (p != null) ...[
                IconButton(
                  onPressed: () => setQty(p, count - step),
                  icon: const Icon(Icons.remove_circle_outline),
                ),
                Text('±$step'),
                IconButton(
                  onPressed: () => setQty(p, count + step),
                  icon: const Icon(Icons.add_circle_outline),
                ),
              ],
              IconButton(
                icon: const Icon(Icons.delete_outline),
                onPressed: () => setState(() => cart.remove(entry.key)),
              ),
            ],
          ),
      ],
    );
  }

  @override
  Widget build(
    BuildContext context,
  ) => docView(shop.ref('business_settings', 'shop'), (config) {
    final settings = {...defaults, ...config};
    return rowsView(catalog, (items) {
      final products = {for (final p in items) p.id: p};
      final visible = items
          .where(
            (p) =>
                (category.isEmpty || category == p.s('category')) &&
                '${p.s("name")} ${p.s("ta")}'.toLowerCase().contains(filter),
          )
          .toList();
      final children = <Widget>[
        if (!locked) ...[
          if (!widget.admin)
            panel([
              Text(
                settings.s('shop'),
                style: const TextStyle(
                  fontSize: 23,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              Text(
                settings['open'] == true
                    ? t('Open today', 'கடை திறந்துள்ளது')
                    : t('Closed', 'கடை மூடியுள்ளது'),
                style: const TextStyle(color: Colors.white),
              ),
              if (widget.wallet != null) ...[
                space(),
                Text(
                  '${decimal(available(widget.wallet!, today))} ${t("points", "புள்ளிகள்")}',
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: Color(0xffceffa6),
                  ),
                ),
              ],
              if (settings.s('offer') != '')
                Text(
                  settings.s('offer'),
                  style: const TextStyle(color: Colors.white),
                ),
              if (settings.s('phone') != '')
                TextButton(
                  onPressed: () => guard(
                    () => whatsapp(
                      settings.s('phone'),
                      'Hello, I’d like to order vegetables.',
                    ),
                  ),
                  child: const Text(
                    'WhatsApp ↗',
                    style: TextStyle(color: Colors.white),
                  ),
                ),
            ], color: green),
          search((v) => setState(() => filter = v.trim().toLowerCase())),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: choices(
              {'', ...items.map((p) => p.s('category'))},
              category,
              (v) => setState(() => category = v),
              label: (v) => v.isEmpty ? t('All', 'அனைத்தும்') : v,
            ),
          ),
          if (visible.isEmpty)
            empty(t('No vegetables available', 'காய்கறிகள் கிடைக்கவில்லை')),
          space(6),
          LayoutBuilder(
            builder: (ctx, box) {
              final n = box.maxWidth < 320 ? 1 : box.maxWidth ~/ 160;
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final p in visible)
                    SizedBox(
                      width: (box.maxWidth - 10 * (n - 1)) / n,
                      child: Material(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(18),
                          onTap: widget.browseOnly || p.n('stock') == 0
                              ? null
                              : () => pick(p),
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Center(child: art(p.s('image'), 76)),
                                Text(
                                  nameOf(p),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                Text('${money(p.n("price"))}/${p.s("unit")}'),
                                space(5),
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        p.n('stock') == 0
                                            ? t('Sold out', 'தீர்ந்தது')
                                            : quantity(
                                                cart[p.id] ?? p.n('stock'),
                                                p.s('unit'),
                                              ),
                                        style: TextStyle(
                                          color: p.n('stock') == 0
                                              ? orange
                                              : green,
                                        ),
                                      ),
                                    ),
                                    if (p.n('stock') > 0 && !widget.browseOnly)
                                      Icon(
                                        cart.containsKey(p.id)
                                            ? Icons.check_circle
                                            : Icons.add_circle,
                                        color: green,
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
        if (cart.isNotEmpty)
          if (widget.admin && phone != '')
            docView(
              shop.ref('reward_wallets', phone),
              (w) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: basket(products, settings, w),
              ),
            )
          else
            ...basket(products, settings, widget.wallet),
      ];
      if (widget.browseOnly)
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        );
      return Column(
        children: [
          Expanded(
            child: ListView(
              controller: scroll,
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: children,
            ),
          ),
          if (cart.isNotEmpty && !locked)
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () => scroll.animateTo(
                      scroll.position.maxScrollExtent,
                      duration: const Duration(milliseconds: 350),
                      curve: Curves.easeOut,
                    ),
                    icon: const Icon(Icons.shopping_basket_outlined),
                    label: Text(
                      '${t("View basket", "கூடை விவரம்")} • ${cart.length}',
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    });
  });
}

List<Widget> billLines(Quote q) => [
  pair(t('Subtotal', 'மொத்தம்'), money(q.gross)),
  pair(t('Rewards', 'புள்ளிகள்'), '-${money(q.reward)}'),
  if (q.manual > 0)
    pair(t('Extra discount', 'கூடுதல் தள்ளுபடி'), '-${money(q.manual)}'),
  pair(t('Payable', 'செலுத்த வேண்டியது'), money(q.paid), bold: true),
  if (q.welcome > 0)
    note(
      '${t("Welcome points after purchase", "வாங்கியபின் வரவேற்பு புள்ளிகள்")} +${decimal(q.welcome)}',
    ),
];
